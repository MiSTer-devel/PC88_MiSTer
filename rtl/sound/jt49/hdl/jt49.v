/*  This file is part of JT49.

    JT49 is free software: you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation, either version 3 of the License, or
    (at your option) any later version.

    JT49 is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
    GNU General Public License for more details.

    You should have received a copy of the GNU General Public License
    along with JT49.  If not, see <http://www.gnu.org/licenses/>.

    Author: Jose Tejada Gomez. Twitter: @topapate
    Version: 1.0
    Date: 10-Nov-2018

    Based on sqmusic, by the same author

    */

module jt49 ( // note that input ports are not multiplexed
    input            rst_n,
    input            clk,    // signal on positive edge
    input            clk_en /* synthesis direct_enable = 1 */,
    input            ss_hold,
    input  [3:0]     addr,
    input            cs_n,
    input            wr_n,  // write
    input  [7:0]     din,
    input            sel, // if sel is low, the clock is divided by 2
    output reg [7:0] dout,
    output reg [11:0] sound,  // combined channel output
    output reg [9:0] A,      // linearised channel output
    output reg [9:0] B,
    output reg [9:0] C,
    output           sample,

    input      [7:0] IOA_in,
    output     [7:0] IOA_out,
    output           IOA_oe,

    input      [7:0] IOB_in,
    output     [7:0] IOB_out,
    output           IOB_oe,
    // savestate: direct access to the registers below, 64-bit word ss_adr (see jt12_top)
    input      [ 5:0] ss_adr,
    input             ss_wr,
    input      [63:0] ss_wdata,
    output     [63:0] ss_rdata
);
// savestate: words of this block (registers in the order of ss_own, LSB first)
localparam SS_OWN = 1;
wire [SS_OWN*64-1:0] ss_new;
wire [63:0] ss_rd_u_cen;
wire        ss_hit_u_cen = ss_adr >= 6'd1 && ss_adr < 6'd2;
wire [63:0] ss_rd_u_chA;
wire        ss_hit_u_chA = ss_adr >= 6'd2 && ss_adr < 6'd3;
wire [63:0] ss_rd_u_chB;
wire        ss_hit_u_chB = ss_adr >= 6'd3 && ss_adr < 6'd4;
wire [63:0] ss_rd_u_chC;
wire        ss_hit_u_chC = ss_adr >= 6'd4 && ss_adr < 6'd5;
wire [63:0] ss_rd_u_env;
wire        ss_hit_u_env = ss_adr >= 6'd5 && ss_adr < 6'd6;
wire [63:0] ss_rd_u_envdiv;
wire        ss_hit_u_envdiv = ss_adr >= 6'd6 && ss_adr < 6'd7;
wire [63:0] ss_rd_u_ng;
wire        ss_hit_u_ng = ss_adr >= 6'd7 && ss_adr < 6'd9;


parameter [2:0] COMP=3'b000;
parameter       YM2203_LUMPED=0;
parameter       CLKDIV=3;
wire [2:0] comp = COMP;

reg  [7:0] regarray[15:0];
wire [7:0] port_A, port_B;

wire [4:0] envelope;
wire bitA, bitB, bitC;
wire noise;
reg Amix, Bmix, Cmix;

wire cen16, cen256;

assign IOA_out = regarray[14];
assign IOB_out = regarray[15];
assign port_A  = IOA_in;
assign port_B  = IOB_in;
assign IOA_oe  = regarray[7][6];
assign IOB_oe  = regarray[7][7];
assign sample  = cen16;

jt49_cen #(.CLKDIV(CLKDIV)) u_cen(
    .ss_adr( ss_adr-6'd1 ), .ss_wr( ss_wr & ss_hit_u_cen ), .ss_wdata( ss_wdata ), .ss_rdata( ss_rd_u_cen ),
    .clk    ( clk     ),
    .rst_n  ( rst_n   ),
    .cen    ( clk_en  ),
    .ss_hold( ss_hold ),
    .sel    ( sel     ),
    .cen16  ( cen16   ),
    .cen256 ( cen256  )
);

// internal modules operate at clk/16
jt49_div #(12) u_chA(
    .ss_adr( ss_adr-6'd2 ), .ss_wr( ss_wr & ss_hit_u_chA ), .ss_wdata( ss_wdata ), .ss_rdata( ss_rd_u_chA ),
    .clk        ( clk           ),
    .rst_n      ( rst_n         ),
    .cen        ( cen16         ),
    .period     ( {regarray[1][3:0], regarray[0][7:0] } ),
    .div        ( bitA          )
);

jt49_div #(12) u_chB(
    .ss_adr( ss_adr-6'd3 ), .ss_wr( ss_wr & ss_hit_u_chB ), .ss_wdata( ss_wdata ), .ss_rdata( ss_rd_u_chB ),
    .clk        ( clk           ),
    .rst_n      ( rst_n         ),
    .cen        ( cen16         ),
    .period     ( {regarray[3][3:0], regarray[2][7:0] } ),
    .div        ( bitB          )
);

jt49_div #(12) u_chC(
    .ss_adr( ss_adr-6'd4 ), .ss_wr( ss_wr & ss_hit_u_chC ), .ss_wdata( ss_wdata ), .ss_rdata( ss_rd_u_chC ),
    .clk        ( clk           ),
    .rst_n      ( rst_n         ),
    .cen        ( cen16         ),
    .period     ( {regarray[5][3:0], regarray[4][7:0] } ),
    .div        ( bitC          )
);

jt49_noise u_ng(
    .ss_adr( ss_adr-6'd7 ), .ss_wr( ss_wr & ss_hit_u_ng ), .ss_wdata( ss_wdata ), .ss_rdata( ss_rd_u_ng ),
    .clk    ( clk               ),
    .cen    ( cen16             ),
    .rst_n  ( rst_n             ),
    .period ( regarray[6][4:0]  ),
    .noise  ( noise             )
);

// envelope generator
wire eg_step;
wire [15:0] eg_period   = {regarray[4'hc],regarray[4'hb]};
wire        null_period = eg_period == 16'h0;

jt49_div #(16) u_envdiv(
    .ss_adr( ss_adr-6'd6 ), .ss_wr( ss_wr & ss_hit_u_envdiv ), .ss_wdata( ss_wdata ), .ss_rdata( ss_rd_u_envdiv ),
    .clk    ( clk               ),
    .cen    ( cen256            ),
    .rst_n  ( rst_n             ),
    .period ( eg_period         ),
    .div    ( eg_step           )
);

reg eg_restart;

jt49_eg u_env(
    .ss_adr( ss_adr-6'd5 ), .ss_wr( ss_wr & ss_hit_u_env ), .ss_wdata( ss_wdata ), .ss_rdata( ss_rd_u_env ),
    .clk        ( clk               ),
    .cen        ( cen256            ),
    .step       ( eg_step           ),
    .rst_n      ( rst_n             ),
    .restart    ( eg_restart        ),
    .null_period( null_period       ),
    .ctrl       ( regarray[4'hD][3:0] ),
    .env        ( envelope          )
);

reg  [4:0] logA, logB, logC, log;
wire [9:0] lin;

jt49_exp u_exp(
    .clk    ( clk  ),
    .comp   ( comp ),
    .din    ( log  ),
    .dout   ( lin  )
);

wire [4:0] volA = { regarray[ 8][3:0], 1'b1 };
wire [4:0] volB = { regarray[ 9][3:0], 1'b1 };
wire [4:0] volC = { regarray[10][3:0], 1'b1 };
wire use_envA = regarray[ 8][4];
wire use_envB = regarray[ 9][4];
wire use_envC = regarray[10][4];
wire use_noA  = regarray[ 7][3];
wire use_noB  = regarray[ 7][4];
wire use_noC  = regarray[ 7][5];

reg [3:0] acc_st;

always @(posedge clk) if( clk_en ) begin
    Amix <= (noise|use_noA) & (bitA|regarray[7][0]);
    Bmix <= (noise|use_noB) & (bitB|regarray[7][1]);
    Cmix <= (noise|use_noC) & (bitC|regarray[7][2]);

    logA <= !Amix ? 5'd0 : (use_envA ? envelope : volA );
    logB <= !Bmix ? 5'd0 : (use_envB ? envelope : volB );
    logC <= !Cmix ? 5'd0 : (use_envC ? envelope : volC );
end

reg  [11:0] acc;
wire [11:0] elin;

assign elin = {2'd0,lin};

always @(posedge clk, negedge rst_n) begin
    if( !rst_n ) begin
        acc_st <= 4'b1;
        acc    <= 12'd0;
        A      <= 10'd0;
        B      <= 10'd0;
        C      <= 10'd0;
        sound  <= 12'd0;
    end else if( ss_wr ) begin
        acc_st <= ss_new[0 +: 4];
    end else if(clk_en) begin
        acc_st <= { acc_st[2:0], acc_st[3] };
        // Lumping the channel outputs for YM2203 will cause only the higher
        // voltage to pass throuh, as the outputs seem to use a source follower.
        acc    <= YM2203_LUMPED==1 ? (acc>elin ? acc : elin) : acc + elin;
        case( acc_st )
            4'b0001: begin
                log   <= logA;
                acc   <= 12'd0;
                sound <= acc;
            end
            4'b0010: begin
                A   <= lin;
                log <= logB;
            end
            4'b0100: begin
                B   <= lin;
                log <= logC;
            end
            4'b1000: begin // last sum
                C   <= lin;
            end
            default:;
        endcase
    end
end

reg  [7:0] read_mask;

always @(*)
    case(addr)
        4'h0,4'h2,4'h4,4'h7,4'hb,4'hc,4'he,4'hf:
            read_mask = 8'hff;
        4'h1,4'h3,4'h5,4'hd:
            read_mask = 8'h0f;
        4'h6,4'h8,4'h9,4'ha:
            read_mask = 8'h1f;
    endcase // addr

// register array
wire write;
reg  last_write;
wire wr_edge = write & ~last_write;

assign write = !wr_n && !cs_n;

always @(posedge clk, negedge rst_n) begin
    if( !rst_n ) begin
        dout       <= 8'd0;
        last_write <= 0;
        eg_restart <= 0;
        regarray[0]<=8'd0; regarray[4]<=8'd0; regarray[ 8]<=8'd0; regarray[12]<=8'd0;
        regarray[1]<=8'd0; regarray[5]<=8'd0; regarray[ 9]<=8'd0; regarray[13]<=8'd0;
        regarray[2]<=8'd0; regarray[6]<=8'd0; regarray[10]<=8'd0; regarray[14]<=8'd0;
        regarray[3]<=8'd0; regarray[7]<=8'd0; regarray[11]<=8'd0; regarray[15]<=8'd0;
    end else begin
        last_write  <= write;
        // Data read
        case( addr )
            4'he: dout <= port_A;
            4'hf: dout <= port_B;
            default: dout <= regarray[ addr ] & read_mask;
        endcase
        // Data write
        if( write ) begin
            regarray[addr] <= din;
            if ( addr == 4'hD && wr_edge ) eg_restart <= 1;
        end else begin
            eg_restart <= 0;
        end
    end
end

wire [SS_OWN*64-1:0] ss_own = { 60'd0, acc_st };
genvar ss_i;
generate for( ss_i=0; ss_i<SS_OWN; ss_i=ss_i+1 ) begin : ss_word
    assign ss_new[ss_i*64 +: 64] = ss_adr==ss_i ? ss_wdata : ss_own[ss_i*64 +: 64];
end endgenerate
assign ss_rdata = (ss_adr < SS_OWN ? ss_own[ss_adr*64 +: 64] : 64'd0) |
                  (ss_hit_u_cen ? ss_rd_u_cen : 64'd0) |
                  (ss_hit_u_chA ? ss_rd_u_chA : 64'd0) |
                  (ss_hit_u_chB ? ss_rd_u_chB : 64'd0) |
                  (ss_hit_u_chC ? ss_rd_u_chC : 64'd0) |
                  (ss_hit_u_env ? ss_rd_u_env : 64'd0) |
                  (ss_hit_u_envdiv ? ss_rd_u_envdiv : 64'd0) |
                  (ss_hit_u_ng ? ss_rd_u_ng : 64'd0);

endmodule
