// Copyright (C) 2026 Yoshiaki Okuyama
// SPDX-License-Identifier: GPL-2.0-or-later
//
// Savestate control for one FM chip (jtopna: OPNA=1, jt03: OPNA=0).
//
// The chip is not saved register by register. Instead this block
//  - keeps a copy of what the CPU wrote to the chip (the shadow), in the
//    form needed to write it again,
//  - saves the position in the 24 slot cycle and the registers that do not
//    follow from the writes (the chip's word port),
//  - on restore resets the chip, writes the shadow again with its own cen,
//    runs it until the slot position matches, stops it, puts the registers
//    back and keeps it stopped until the machine resumes.
// The six FM rings are not saved or put back (see VERSION below).
//
// Words of this block on the ss bus (from SS_BASE):
//   0 version, 1 slot position / irq_n / 28h written, 2 selected register / part / written flags
//   of the registers whose reset value is not 0 (xf) / F-Num latch, 3 28h values, then the chip registers (W_DIR),
//   the rings (W_RING) and the shadow values (W_VAL, 8 registers per word).
// The shadow values are 0 after a reset (the sweep). A restore resets the chip and writes each register
// whose shadow value is not 0 (0 is its reset value, and writing it does nothing more), and each of xf
// the program wrote since the reset.

module opn_ss #(
    parameter       OPNA    = 1,
    parameter [9:0] SS_BASE = 10'd0
)(
    input               clk,
    input               rst,        // machine reset of the chip (high)
    input               cen,        // machine cen of the chip
    input               cen_off,    // it is stopped (a chip not in use): a BUSY left in the chip never goes down
    // CPU side
    input       [ 7:0]  cpu_din,
    input       [ 1:0]  cpu_addr,
    input               cpu_cs_n,
    input               cpu_wr_n,
    input               cpu_rd_n,
    output              irq_n,
    output              mute,       // silence the chip output (restore and 30 ms after)
    output              fz_ok,      // nothing pending inside the chip: the machine may freeze
    output              refuse,     // the shadow is not reliable: do not save
    // ss bus
    input               ss_hold,
    input       [ 9:0]  ss_adr,
    input       [63:0]  ss_wdata,
    input               ss_wr,
    input               ss_wdef,
    input               ss_replay,
    output      [63:0]  ss_rdata,
    output              ss_busy,
    // chip
    output              c_rst,
    output              c_cen,
    output      [ 7:0]  c_din,
    output      [ 1:0]  c_addr,
    output              c_cs_n,
    output              c_wr_n,
    output              c_rd_n,
    output              c_hold,
    output      [ 5:0]  c_adr,
    output              c_wr,
    output      [63:0]  c_wdata,
    input       [63:0]  c_rdata,
    input               c_busy,
    input       [ 2:0]  c_cur_ch,
    input       [ 1:0]  c_cur_op,
    input               c_sch,
    input               c_irq_n
);

localparam [63:0] VERSION = 64'd5;
// (the rings are not read or put back: a restore writes the shadow, runs the chip until the slot
// position is the saved one, then writes the chip words, and the notes start again (see
// jt12_top); the slot position and the timers go on as saved, so the CPU sees the same. The ring
// words keep their place in the words and in the RAM, and read and write as RAM rows)
localparam NCH   = OPNA ? 6 : 3;
localparam NPART = OPNA ? 2 : 1;
localparam [6:0] DW = OPNA ? 7'd21 : 7'd17;       // chip words (jt12_top SS_WORDS)
// rings: phase, eg level, eg state, ssg inversion, key on, eg counter LSB
function automatic [5:0] r_st(input [2:0] r);
    r_st = (r==3'd1 || r==3'd3) ? 6'(4*NCH-3) : 6'(4*NCH);
endfunction
function automatic [4:0] r_w(input [2:0] r);
    case( r ) 3'd0: r_w = 5'd20; 3'd1: r_w = 5'd10; 3'd2: r_w = 5'd3; default: r_w = 5'd1; endcase
endfunction
function automatic [6:0] r_per(input [2:0] r);   // elements per word (an element does not cross words)
    case( r ) 3'd0: r_per = 7'd3; 3'd1: r_per = 7'd6; 3'd2: r_per = 7'd21; default: r_per = 7'd64; endcase
endfunction
function automatic [4:0] r_words(input [2:0] r);
    r_words = 5'((r_st(r) + r_per(r) - 1) / r_per(r));
endfunction
function automatic [6:0] r_base(input [2:0] r);  // first ring word of ring r
    integer k; r_base = 0;
    for( k=0; k<6; k=k+1 ) if( k < r ) r_base = r_base + 7'(r_words(3'(k)));
endfunction
localparam [6:0] RW = r_base(3'd6);
localparam [9:0] W_DIR  = 10'd4,
                 W_RING = W_DIR + 10'(DW),
                 W_VAL  = W_RING + 10'(RW),
                 NW     = W_VAL + 10'(NPART*32);
// RAM rows
localparam [7:0] R_KON = 8'd72, R_DIR = 8'd80, R_RING = 8'd128;   // R_KON: the 28h values (word 3)
generate if (32'(SS_BASE) + 32'(NW) > 1024) begin : base_too_high
    opn_ss_words_must_end_below_1024 never();
end endgenerate

// ---------------------------------------------------------------- RAM
reg  [ 7:0] m_a;
reg  [63:0] m_d;
reg  [ 7:0] m_be;
reg         m_we;
wire [63:0] m_q;
// one 256 x 8 RAM per byte lane, so that each is taken as a block RAM (a 64-bit RAM written
// through a byte-enable loop was built of registers)
genvar gb;
generate for( gb=0; gb<8; gb=gb+1 ) begin : g_lane
    reg [7:0] mem[0:255];
    reg [7:0] q;
    always @(posedge clk) begin
        if( m_we && m_be[gb] ) mem[m_a] <= m_d[gb*8 +: 8];
        q <= mem[m_a];
    end
    assign m_q[gb*8 +: 8] = q;
end endgenerate

// ---------------------------------------------------------------- own state (the shadow outside the RAM)
reg  [ 7:0] sel_reg;
reg         part;
reg  [ 7:0] konw;
reg  [ 5:0] fnl;        // the F-Num latch: the last upper byte written, one for all channels and both parts
reg  [ 4:0] sv_slot;
reg         sv_irq_n;
reg         unrel;      // the chip lost an SSG write the shadow has (below), or a write came during the sweep

// ---------------------------------------------------------------- states
localparam [4:0] S_RUN=0, S_SWEEP=1, S_RST=3, S_SETTLE=4, S_PICK=5, S_RDF=6, S_RDV=7,
                 S_BUS=8, S_ALIGN=9, S_DIRRD=12, S_DIR=13, S_DONE=14;
reg  [ 4:0] st;
reg  [ 8:0] cnt;         // the sweep, the reset and settling of a restore; also bcnt and dk (other states)
reg         replaying;  // from ss_replay until the machine resumes: own bus, own cen
reg         rep_w;      // from the write of word 1 until the machine resumes: saved irq_n, mute
reg         fz_ok_r;
reg         own_cen_on; // the chip runs on the cen made here
reg         hold_r;
reg         amiss;      // S_ALIGN gave up (two rounds of the slots without the saved one): the shadow is not reliable
reg  [19:0] mute_cnt;

// own cen: the same ratio as DDS_OPN(1654,3929), OPN at half of it (cen_4m)
reg  [12:0] dds;
reg         c4;
wire [12:0] dds_sa = dds - 13'd3929;
wire        dds_en = ~dds_sa[12];
always @(posedge clk) begin
    dds <= dds_en ? dds_sa + 13'd1654 : dds + 13'd1654;
    if( dds_en ) c4 <= ~c4;
end
wire own_cen = OPNA ? dds_en : (dds_en & c4);

// ---------------------------------------------------------------- bus to the chip
reg  [ 7:0] b_din;
reg  [ 1:0] b_addr;
reg         b_wr;
// The restore ends on the clock the machine resumes (ss_hold low), not one later:
// the chip must take the machine cen on the same clock as every other part.
wire   rep_on = replaying & ss_hold;
assign c_din  = rep_on ? b_din  : cpu_din;
assign c_addr = rep_on ? b_addr : cpu_addr;
assign c_cs_n = rep_on ? ~b_wr  : cpu_cs_n;
assign c_wr_n = rep_on ? ~b_wr  : cpu_wr_n;
assign c_rd_n = rep_on ? 1'b1   : cpu_rd_n;
assign c_rst  = (st==S_RST) | (rst & ~rep_on);
wire   own_on = own_cen_on & ss_hold;
reg         cen_d;      // c_cen of the clock before
wire        align_hit;  // S_ALIGN: the slot position is the saved one right after a cen
assign c_hold = own_on ? (hold_r | align_hit) : ss_hold;
assign c_cen  = own_on ? (own_cen & ~c_hold) : (cen & ~ss_hold);
// From the clock after word 1 (it carries irq_n) is written until ss_hold goes down, the pin
// shows the saved irq_n, so that the machine sees no edge when the restore starts, and the
// chip is silenced.
assign irq_n  = ((replaying | rep_w) & ss_hold) ? sv_irq_n : c_irq_n;
assign mute   = replaying | rep_w | (mute_cnt != 20'd0);
assign fz_ok  = fz_ok_r;     // registered: the machine takes it one common beat later
assign refuse = unrel;

// ---------------------------------------------------------------- writes the chip may lose (what the CPU reads)
// The SSG write and the once-only bits wait for a clk_en without a write (jt12_mmr): a write before that can
// put an SSG write into another register, which the CPU reads back. The shadow then is not what the chip has:
// refuse until a reset or a restore. The chip's clk_en is seen as the slot position moving (it moves on every
// one); a write is taken one clock late so that the clk_en and the write of the same edge are in the chip's
// order (the clk_en sees the state before the write).
// Operator registers and key ons the chip lost to a later write are not watched: they only change
// the sound, and a restore writes them from the shadow (what the program wrote) until the program writes them
// again.
wire [4:0] cur = { c_cur_op, c_cur_ch };
reg  [4:0] cur_l;
reg        fresh;       // a data write, no clk_en without a write since
reg        wq, wq_data; // the write of the last clock (taken at its edge)
reg        lost;
always @(posedge clk) begin : lose
    reg f;
    cur_l <= cur;
    wq <= wr_edge;
    wq_data <= data_ok;
    lost <= 1'b0;
    f = fresh;
    if( cur != cur_l && !cpu_write_l ) f = 1'b0;   // a clk_en on the last edge without a write
    if( wq ) begin
        if( f ) lost <= 1'b1;
        if( wq_data ) f = 1'b1;
    end
    fresh <= f;
    if( st != S_RUN || rst ) fresh <= 1'b0;
end

// ---------------------------------------------------------------- shadow capture (CPU writes)
wire cpu_write = !cpu_cs_n && !cpu_wr_n;
reg  cpu_write_l;
wire wr_edge = cpu_write && !cpu_write_l && st==S_RUN && !ss_hold;
wire wr_part = OPNA ? cpu_addr[1] : 1'b0;
wire data_ok = cpu_addr[0] && (wr_part == part);
wire [7:0] k28 = (OPNA && !c_sch) ? (cpu_din & 8'hfb) : cpu_din;
wire [2:0] k28c = OPNA ? k28[2:0] : {1'b0, k28[1:0]};
// Registers whose reset value is not 0, or whose write does more than set the register: a restore
// writes them only if the program wrote them since the reset (xf). 29h (irq_mask resets to 1Fh),
// B4h-B6h of each part (L/R reset to 11), and of the ADPCM-B (part 1): 00h (a command), 02h/03h
// (an address set), 0Bh (level resets to FFh), 0Eh (goes through to the ADPCM-B), 10h (flag mask)
function automatic [3:0] x_idx(input p, input [7:0] r);
    if( !p && r==8'h29 )              x_idx = 4'd0;
    else if( r>=8'hb4 && r<=8'hb6 )   x_idx = p ? 4'(4 + r - 8'hb4) : 4'(1 + r - 8'hb4);
    else if( p && r==8'h00 )          x_idx = 4'd7;
    else if( p && r==8'h02 )          x_idx = 4'd8;
    else if( p && r==8'h03 )          x_idx = 4'd9;
    else if( p && r==8'h0b )          x_idx = 4'd10;
    else if( p && r==8'h0e )          x_idx = 4'd11;
    else if( p && r==8'h10 )          x_idx = 4'd12;
    else                              x_idx = 4'd15;
endfunction
reg  [12:0] xf;
wire [ 3:0] xi_cpu = x_idx(part, sel_reg);

// ---------------------------------------------------------------- replay program
// stages: 0 29h with sch=1, 1 00h-27h, 2 30h-9Fh B0h-B7h, 3 F-Num low pairs,
//         4 ADPCM-B 01h-0Fh 00h 10h, 5 28h, 6 29h, 7 end
reg  [2:0] pg;
reg        pp;          // part
reg  [7:0] pr;          // register
reg        pair2;       // F-Num: the low byte after the latch
reg [ 7:0] wval;
reg        wneed;
function automatic skip_lo(input [7:0] r);
    skip_lo = r==8'h10 || r==8'h20 || (!OPNA && r>=8'h10 && r<=8'h1f) || r>8'h27;
endfunction
function automatic is_op(input [7:0] r);
    is_op = (r>=8'h30 && r<=8'h9f) || (r>=8'hb0 && r<=8'hb7);
endfunction
function automatic is_fl(input p, input [7:0] r);
    is_fl = (r>=8'ha0 && r<=8'ha2) || (!p && r>=8'ha8 && r<=8'haa);
endfunction
// the upper bytes (A4h-A6h, ACh-AEh of either part): the chip has one latch for them (jt12_mmr latch_fnum) and
// takes it with a lower byte. So the shadow keeps the latch with the lower byte, in the place of its upper
// byte, and an upper byte alone changes only the latch
function automatic is_fh(input [7:0] r);
    is_fh = (r>=8'ha4 && r<=8'ha6) || (r>=8'hac && r<=8'hae);
endfunction
// bus write of one register: address, data, then wait for BUSY to go down
reg  [2:0] bs;
wire [7:0] bcnt = cnt[7:0];   // (counts as an 8-bit counter: only its low 8 bits are looked at)
reg  [7:0] b_reg, b_val;
reg        b_part;

// ---------------------------------------------------------------- word transfer
wire [6:0] dk = cnt[6:0];     // chip word

// ---------------------------------------------------------------- ss bus
wire [9:0] off = ss_adr - SS_BASE;
wire       hit = off < NW;   // (off wraps below SS_BASE: SS_BASE + NW <= 1024, checked above)
wire       idle_frz = ss_hold && st==S_RUN && !replaying;
assign c_adr   = (st==S_DIR || st==S_DIRRD) ? dk[5:0] : 6'(off - W_DIR);
assign c_wdata = m_q;
assign c_wr    = (st==S_DIR);
reg [63:0] rd_r;
reg        rd_ram;
reg        rd_hit;
assign ss_rdata = !rd_hit ? 64'd0 : rd_ram ? m_q : rd_r;
assign ss_busy  = (st != S_RUN) && (st != S_SWEEP);   // from the state register: seen on the second common beat after a request
wire [63:0] wd = ss_wdef ? (off==10'd1 ? 64'h20 : 64'd0) : ss_wdata;
function automatic [7:0] ram_row(input [9:0] o);
    if( o == 10'd3 )       ram_row = R_KON;
    else if( o >= W_VAL )  ram_row = 8'(o - W_VAL);
    else if( o >= W_RING ) ram_row = R_RING + 8'(o - W_RING);
    else                   ram_row = R_DIR  + 8'(o - W_DIR);
endfunction
wire in_ram = off >= W_RING || off == 10'd3;
wire        sv_irq_n_now = c_irq_n;
wire [ 4:0] sv_slot_now  = { c_cur_ch, c_cur_op };
assign align_hit = (st==S_ALIGN) && cen_d && (sv_slot_now == sv_slot);
wire [63:0] own_w1 = { 50'd0, konw, sv_irq_n_now, sv_slot_now };
wire [63:0] own_w2 = { 36'd0, fnl, xf, part, sel_reg };

always @(posedge clk) begin
    cpu_write_l <= cpu_write;
    cen_d <= c_cen;
    m_we <= 1'b0;
    if( lost && st == S_RUN ) unrel <= 1'b1;
    m_be <= 8'hff;
    if( !replaying && mute_cnt != 20'd0 ) mute_cnt <= mute_cnt - 20'd1;
    fz_ok_r  <= (~c_busy | cen_off) & (st != S_SWEEP) & ~wr_edge;
    if( !ss_hold ) rep_w <= 1'b0;
    // ss reads (registered word or RAM row)
    rd_hit <= hit && idle_frz;
    rd_ram <= in_ram;
    case( off )
        10'd0:   rd_r <= VERSION;
        10'd1:   rd_r <= own_w1;
        10'd2:   rd_r <= own_w2;
        default: rd_r <= c_rdata;
    endcase
    case( st )
    S_RUN: begin
        if( replaying && !ss_hold ) begin       // the machine resumed after a restore
            replaying <= 1'b0;
            own_cen_on <= 1'b0;
            hold_r <= 1'b0;
            mute_cnt <= 20'd644_000;            // about 30 ms of clk21m
        end
        if( rst && !ss_hold ) begin
            st <= S_SWEEP; cnt <= 9'd0; unrel <= 1'b0;
        end else if( idle_frz ) begin
            m_a <= ram_row(off);
            if( hit && (ss_wr || ss_wdef) ) begin
                case( off )
                    10'd0: ;
                    10'd1: begin
                        // (a channel the chip never takes, OPN 3-7 and OPNA 3 and 7, as 0: S_ALIGN must find it)
                        sv_slot <= (OPNA ? wd[3:2] != 2'b11 : wd[4:2] < 3'd3) ? wd[4:0] : 5'd0;
                        sv_irq_n <= wd[5]; konw <= wd[13:6];
                        rep_w <= 1'b1;
                    end
                    10'd2: begin
                        sel_reg <= wd[7:0]; part <= wd[8]; xf <= wd[21:9]; fnl <= wd[27:22];
                    end
                    default: begin m_we <= 1'b1; m_d <= wd; end
                endcase
            end
            if( ss_replay ) begin
                replaying <= 1'b1; own_cen_on <= 1'b1; hold_r <= 1'b0; amiss <= 1'b0;
                b_wr <= 1'b0;
                st <= S_RST; cnt <= 9'd0;
            end
        end else if( wr_edge ) begin
            if( !cpu_addr[0] ) begin
                sel_reg <= cpu_din;
                part    <= wr_part;
            end else if( data_ok ) begin
                if( !part && sel_reg==8'h28 ) begin
                    m_a <= R_KON; m_d <= {8{k28}}; m_be <= 8'd1 << k28c; m_we <= 1'b1;
                    konw[k28c] <= 1'b1;
                end else if( is_fh(sel_reg) ) begin
                    fnl <= cpu_din[5:0];
                end else if( !(part && sel_reg==8'h10 && cpu_din[7]) ) begin
                    m_a  <= {1'b0, part, sel_reg[7:3]};
                    m_d  <= {8{cpu_din}};
                    m_be <= 8'd1 << sel_reg[2:0];
                    if( is_fl(part, sel_reg) ) begin
                        m_d[63:32] <= {4{2'd0, fnl}};
                        m_be       <= 8'h11 << sel_reg[1:0];
                    end
                    m_we <= 1'b1;
                    if( xi_cpu != 4'd15 ) xf[xi_cpu] <= 1'b1;
                end
            end
        end
    end
    S_SWEEP: begin  // clear the shadow values, the written flags and the 28h copy after a reset
        if( cnt < 9'(NPART*32) ) begin
            m_a <= 8'(cnt); m_d <= 64'd0; m_we <= 1'b1;
            cnt <= cnt + 9'd1;
        end else begin
            konw <= 8'd0; sel_reg <= 8'd0; part <= 1'b0; xf <= 13'd0; fnl <= 6'd0;
            if( !rst ) st <= S_RUN;
        end
        if( cpu_write && !cpu_write_l ) unrel <= 1'b1;
    end
    // ------------------------------------------------ restore
    S_RST: begin    // chip reset with the cen running
        cnt <= cnt + 9'd1;
        if( cnt == 9'd63 ) begin st <= S_SETTLE; cnt <= 9'd0; end
    end
    S_SETTLE: begin
        cnt <= cnt + 9'd1;
        if( cnt == 9'd399 ) begin
            st <= S_PICK; pg <= OPNA ? 3'd0 : 3'd1; pp <= 1'b0; pr <= OPNA ? 8'h29 : 8'h00; pair2 <= 1'b0;
        end
    end
    S_PICK: begin   // next register of the program, then read its value row
        if( pg == 3'd7 ) begin
            st <= S_ALIGN; cnt <= 9'd0;
        end else begin
            m_a <= pg == 3'd5 ? R_KON : {1'b0, pp, pr[7:3]};
            st <= S_RDF;
        end
    end
    S_RDF: st <= S_RDV;     // the value row comes
    S_RDV: begin
        st <= S_BUS; bs <= 3'd0;
        wneed <= 1'b0;
    end
    S_BUS: begin
        case( bs )
        3'd0: begin     // decide what to write
            begin : decide
                reg [7:0] v, h; reg w; reg [3:0] xi;
                v = m_q[pr[2:0]*8 +: 8];
                h = {2'd0, m_q[{1'b1, pr[1:0], 3'd0} +: 6]};     // F-Num: the upper byte of the pair
                xi = x_idx(pp, pr);
                // xf: if the program wrote it since the reset; any other: if not 0 (the chip has 0 after its reset)
                w = xi != 4'd15 ? xf[xi] : pg == 3'd3 ? (v | h) != 8'd0 : (pr == 8'h27 ? (v & 8'hcf) : v) != 8'd0;
                b_part <= pp;
                case( pg )
                3'd0, 3'd6: begin b_reg <= 8'h29; b_val <= pg==3'd0 ? (v | 8'h80) : v; wneed <= w; end
                3'd1:       begin b_reg <= pr; b_val <= pr==8'h27 ? (v & 8'hcf) : v; wneed <= w && !skip_lo(pr); end
                3'd2:       begin b_reg <= pr; b_val <= v; wneed <= w && is_op(pr) && pr[1:0] != 2'b11; end   // (the chip takes no x3h)
                3'd3:       begin
                    // the upper byte first, from the shadow
                    if( !pair2 ) begin b_reg <= pr | 8'h04; b_val <= h; end
                    else         begin b_reg <= pr; b_val <= v; end
                    wneed <= w && is_fl(pp, pr);
                end
                3'd4:       begin b_reg <= pr; b_val <= (pr==8'h00 || pr==8'h10) ? (v & 8'h7f) : v; wneed <= w && pr!=8'h08 && pr!=8'h0f && pr<=8'h10; end
                default:    begin b_reg <= 8'h28; b_val <= v; wneed <= konw[pr[2:0]]; end
                endcase
            end
            bs <= 3'd1;
        end
        3'd1: begin
            if( !wneed ) bs <= 3'd7;
            else begin b_addr <= {b_part, 1'b0}; b_din <= b_reg; b_wr <= 1'b1; cnt <= 9'd0; bs <= 3'd2; end
        end
        3'd2: begin     // address strobe 4 clocks, gap 40
            cnt <= cnt + 9'd1;
            if( bcnt == 8'd3 ) b_wr <= 1'b0;
            if( bcnt == 8'd43 ) begin b_addr <= {b_part, 1'b1}; b_din <= b_val; b_wr <= 1'b1; cnt <= 9'd0; bs <= 3'd3; end
        end
        3'd3: begin     // data strobe 4 clocks, gap 40, then BUSY down
            cnt <= cnt + 9'd1;
            if( bcnt == 8'd3 ) b_wr <= 1'b0;
            if( bcnt >= 8'd43 && !c_busy ) begin cnt <= 9'd0; bs <= 3'd4; end
        end
        3'd4: begin     // gap after the write
            cnt <= cnt + 9'd1;
            if( bcnt == 8'd159 ) bs <= 3'd7;
        end
        default: begin  // next register
            st <= S_PICK;
            if( pg==3'd3 && !pair2 && wneed ) pair2 <= 1'b1;   // the low byte after its latch
            else begin
                pair2 <= 1'b0;
                case( pg )
                3'd0: begin pg <= 3'd1; pr <= 8'h00; end
                3'd1: if( pr == 8'h27 ) begin pg <= 3'd2; pp <= 1'b0; pr <= 8'h30; end else pr <= pr + 8'd1;
                3'd2: if( pr == 8'hb7 ) begin
                          if( pp || NPART==1 ) begin pg <= 3'd3; pp <= 1'b0; pr <= 8'ha0; end
                          else begin pp <= 1'b1; pr <= 8'h30; end
                      end else pr <= pr==8'h9f ? 8'hb0 : pr + 8'd1;
                3'd3: if( pr == 8'haa ) begin
                          if( pp || NPART==1 ) begin
                              if( OPNA ) begin pg <= 3'd4; pp <= 1'b1; pr <= 8'h01; end
                              else begin pg <= 3'd5; pp <= 1'b0; pr <= 8'h00; end
                          end else begin pp <= 1'b1; pr <= 8'ha0; end
                      end else pr <= pr + 8'd1;
                3'd4: if( pr == 8'h0f ) pr <= 8'h00;              // 01h-0Fh, then 00h, then 10h
                      else if( pr == 8'h00 ) pr <= 8'h10;
                      else if( pr == 8'h10 ) begin pg <= 3'd5; pp <= 1'b0; pr <= 8'h00; end
                      else pr <= pr + 8'd1;
                3'd5: if( pr == 8'h07 ) begin
                          if( OPNA ) begin pg <= 3'd6; pr <= 8'h29; end else pg <= 3'd7;
                      end else pr <= pr + 8'd1;
                default: pg <= 3'd7;
                endcase
            end
        end
        endcase
    end
    S_ALIGN: begin  // run until the slot position is the saved one right after a cen, then stop (at most two rounds)
        if( align_hit ) begin
            hold_r <= 1'b1; st <= S_DIRRD; cnt <= 9'd0; m_a <= R_DIR;
        end else if( cnt == 9'd48 ) begin
            hold_r <= 1'b1; st <= S_DIRRD; cnt <= 9'd0; m_a <= R_DIR; amiss <= 1'b1;
        end else if( cur != cur_l ) cnt <= cnt + 9'd1;
    end
    S_DIRRD: st <= S_DIR;       // wait for the word
    S_DIR: begin    // one chip word (c_wr high this clock)
        if( dk + 7'd1 == DW ) st <= S_DONE;
        else begin cnt <= cnt + 9'd1; m_a <= R_DIR + 8'(dk) + 8'd1; st <= S_DIRRD; end
    end
    S_DONE: begin   // the shadow is the saved one again
        unrel <= amiss;
        st <= S_RUN;
    end
    default: st <= S_RUN;
    endcase
    // the machine's reset in the middle of a restore (ss_ctl gave up on it): from any state, the bus strobe and
    // the restore dropped, then the sweep as after any reset
    if( rst && st != S_RUN && st != S_SWEEP ) begin
        st <= S_SWEEP; cnt <= 9'd0; unrel <= 1'b0;
        replaying <= 1'b0; own_cen_on <= 1'b0; hold_r <= 1'b0; b_wr <= 1'b0;
    end
end

initial begin
    st = S_RUN; replaying = 1'b0; own_cen_on = 1'b0; hold_r = 1'b0; mute_cnt = 20'd0;
    rep_w = 1'b0; fz_ok_r = 1'b0; amiss = 1'b0;
    unrel = 1'b0; xf = 13'd0; fresh = 1'b0; lost = 1'b0; wq = 1'b0; cur_l = 5'd0; cpu_write_l = 1'b0; dds = 13'd0; c4 = 1'b0; b_wr = 1'b0;
    sel_reg = 8'd0; part = 1'b0; konw = 8'd0; fnl = 6'd0;
end

endmodule
