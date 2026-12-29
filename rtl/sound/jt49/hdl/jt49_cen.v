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

module jt49_cen(
    input       clk,
    input       rst_n,
    input       cen,    // base clock enable signal
    input       ss_hold,
    input       sel,    // when low, divide by 2 once more
    output      cen16,
    output      cen256,
    // savestate: direct access to the registers below, 64-bit word ss_adr (see jt12_top)
    input      [ 5:0] ss_adr,
    input             ss_wr,
    input      [63:0] ss_wdata,
    output     [63:0] ss_rdata
);
// savestate: words of this block (registers in the order of ss_own, LSB first)
localparam SS_OWN = 1;
wire [SS_OWN*64-1:0] ss_new;


reg cen16_r, cen256_r;  // kept while ss_hold is high, and not passed on until it goes low
assign cen16  = cen16_r  & ~ss_hold;
assign cen256 = cen256_r & ~ss_hold;

reg [9:0] cencnt;
parameter CLKDIV = 3; // use 3 for standalone JT49 or 2
localparam eg = CLKDIV; //8;

wire toggle16 = sel ? ~|cencnt[CLKDIV-1:0] : ~|cencnt[CLKDIV:0];
wire toggle256= sel ? ~|cencnt[eg-2:0]     : ~|cencnt[eg-1:0];


always @(posedge clk, negedge rst_n) begin
    if(!rst_n)
        cencnt <= 10'd0;
    else if( ss_wr ) begin
        cencnt <= ss_new[2 +: 10];
    end else begin 
        if(cen) cencnt <= cencnt+10'd1;
    end
end

always @(posedge clk) if( ss_wr ) begin
    cen16_r  <= ss_new[0 +: 1];
    cen256_r <= ss_new[1 +: 1];
end else if( !ss_hold ) begin
    cen16_r  <= cen & toggle16;
    cen256_r <= cen & toggle256;
end


// only cencnt[CLKDIV:0] is read (toggle16, toggle256): the bits above are not saved, and load anything
wire [9:0] cencnt_ss = cencnt & ~(10'h3FF << (CLKDIV+1));
wire [SS_OWN*64-1:0] ss_own = { 52'd0, cencnt_ss, cen256_r, cen16_r };
genvar ss_i;
generate for( ss_i=0; ss_i<SS_OWN; ss_i=ss_i+1 ) begin : ss_word
    assign ss_new[ss_i*64 +: 64] = ss_adr==ss_i ? ss_wdata : ss_own[ss_i*64 +: 64];
end endgenerate
assign ss_rdata = (ss_adr < SS_OWN ? ss_own[ss_adr*64 +: 64] : 64'd0);

endmodule // jt49_cen
