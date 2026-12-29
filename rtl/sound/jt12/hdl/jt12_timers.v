/*  This file is part of JT12.

  JT12 is free software: you can redistribute it and/or modify
  it under the terms of the GNU General Public License as published by
  the Free Software Foundation, either version 3 of the License, or
  (at your option) any later version.

  JT12 is distributed in the hope that it will be useful,
  but WITHOUT ANY WARRANTY; without even the implied warranty of
  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
  GNU General Public License for more details.

  You should have received a copy of the GNU General Public License
  along with JT12.  If not, see <http://www.gnu.org/licenses/>.

  Author: Jose Tejada Gomez. Twitter: @topapate
  Version: 1.0
  Date: 14-2-2017

  YM3438_APL.pdf
  Timer A = 144*(1024-NA)/Phi M
  Timer B = 2304*(256-NB)/Phi M
  */


module jt12_timers(
  input     clk,
  input     rst,
  input     clk_en /* synthesis direct_enable */,
  input         zero,
  input [9:0] value_A,
  input [7:0] value_B,
  input     load_A,
  input     load_B,
  input     clr_flag_A,
  input     clr_flag_B,
  input     enable_irq_A,
  input     enable_irq_B,
  output    flag_A,
  output    flag_B,
  output    overflow_A,
  output    irq_n,
    // savestate: direct access to the registers below, 64-bit word ss_adr (see jt12_top)
    input      [ 5:0] ss_adr,
    input             ss_wr,
    input      [63:0] ss_wdata,
    output     [63:0] ss_rdata
);
// savestate: words of the blocks below
wire [63:0] ss_rd_timer_A;
wire        ss_hit_timer_A = ss_adr >= 6'd0 && ss_adr < 6'd1;
wire [63:0] ss_rd_timer_B;
wire        ss_hit_timer_B = ss_adr >= 6'd1 && ss_adr < 6'd2;


parameter num_ch = 6;

assign irq_n = ~( flag_A | flag_B );

/*
reg zero2;

always @(posedge clk, posedge rst) begin
    if( rst )
        zero2 <= 0;
    else if(clk_en) begin
        if( zero ) zero2 <= ~zero;
    end
end

wire zero       = num_ch == 6 ? zero : (zero2&zero);
*/
jt12_timer #(.CW(10)) timer_A(
    .ss_adr( ss_adr-6'd0 ), .ss_wr( ss_wr & ss_hit_timer_A ), .ss_wdata( ss_wdata ), .ss_rdata( ss_rd_timer_A ),
    .clk        ( clk         ),
    .rst        ( rst         ),
    .cen        ( clk_en      ),
    .zero       ( zero        ),
    .start_value( value_A     ),
    .load       ( load_A      ),
    .clr_flag   ( clr_flag_A  ),
    .flag       ( flag_A      ),
    .enable     ( enable_irq_A),
    .overflow   ( overflow_A  )
);

jt12_timer #(.CW(8),.FREE_EN(1)) timer_B(
    .ss_adr( ss_adr-6'd1 ), .ss_wr( ss_wr & ss_hit_timer_B ), .ss_wdata( ss_wdata ), .ss_rdata( ss_rd_timer_B ),
    .clk        ( clk         ),
    .rst        ( rst         ),
    .cen        ( clk_en      ),
    .zero       ( zero        ),
    .start_value( value_B     ),
    .load       ( load_B      ),
    .clr_flag   ( clr_flag_B  ),
    .flag       ( flag_B      ),
    .enable     ( enable_irq_B),
    .overflow   (             )
);

assign ss_rdata = (ss_hit_timer_A ? ss_rd_timer_A : 64'd0) |
                  (ss_hit_timer_B ? ss_rd_timer_B : 64'd0);

endmodule

module jt12_timer #(parameter
    CW      = 8, // counter bit width. This is the counter that can be loaded
    FW      = 4, // number of bits for the free-running counter
    FREE_EN = 0  // enables a 4-bit free enable count
) (
    input   rst,
    input   clk,
    input   cen,
    input   zero,
    input   [CW-1:0] start_value,
    input   load,
    input   clr_flag,
    input   enable,
    output reg flag,
    output reg overflow,
    // savestate: direct access to the registers below, 64-bit word ss_adr (see jt12_top)
    input      [ 5:0] ss_adr,
    input             ss_wr,
    input      [63:0] ss_wdata,
    output     [63:0] ss_rdata
);
// savestate: words of this block (registers in the order of ss_own, LSB first)
localparam SS_OWN = 1;
wire [SS_OWN*64-1:0] ss_new;

/* verilator lint_off WIDTH */
reg          load_l;
reg [CW-1:0] cnt, next;
reg [FW-1:0] free_cnt, free_next;
reg          free_ov;

always@(posedge clk, posedge rst)
    if( rst )
        flag <= 1'b0;
    else /*if(cen)*/ if( ss_wr ) begin
        flag <= ss_new[CW +: 1];
    end else begin
        if( clr_flag )
            flag <= 1'b0;
        else if( cen && zero && load && enable && overflow ) flag<=1'b1;
    end

always @(*) begin
    {free_ov, free_next} = { 1'b0, free_cnt} + 1'b1;
    {overflow, next }    = { 1'b0, cnt }     + (FREE_EN ? free_ov : 1'b1);
end

always @(posedge clk) if( ss_wr ) begin
    cnt    <= ss_new[0 +: CW];
    load_l <= ss_new[CW+1+FW +: 1];
end else begin
    load_l <= load;
    if( !load_l && load ) begin
        cnt <= start_value;
    end else if( cen && zero && load )
        cnt <= overflow ? start_value : next;
end

// Free running counter
always @(posedge clk) if( ss_wr ) begin
    free_cnt <= ss_new[CW+1 +: FW];
end else begin
    if( rst ) begin
        free_cnt <= 0;
    end else if( cen && zero ) begin
        free_cnt <= free_next;
    end
end
/* verilator lint_on WIDTH */
wire [SS_OWN*64-1:0] ss_own = { {(SS_OWN*64-(CW+1+FW+1)){1'b0}}, load_l, free_cnt, flag, cnt };
genvar ss_i;
generate for( ss_i=0; ss_i<SS_OWN; ss_i=ss_i+1 ) begin : ss_word
    assign ss_new[ss_i*64 +: 64] = ss_adr==ss_i ? ss_wdata : ss_own[ss_i*64 +: 64];
end endgenerate
assign ss_rdata = (ss_adr < SS_OWN ? ss_own[ss_adr*64 +: 64] : 64'd0);

endmodule
