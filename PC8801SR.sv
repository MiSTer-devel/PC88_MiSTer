//============================================================================
//  PC8801SR
//
//  Copyright (C) 2017,2020 Alexey Melnikov
//  Copyright (C) 2020 Puu
//
//  This program is free software; you can redistribute it and/or modify it
//  under the terms of the GNU General Public License as published by the Free
//  Software Foundation; either version 2 of the License, or (at your option)
//  any later version.
//
//  This program is distributed in the hope that it will be useful, but WITHOUT
//  ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or
//  FITNESS FOR A PARTICULAR PURPOSE.  See the GNU General Public License for
//  more details.
//
//  You should have received a copy of the GNU General Public License along
//  with this program; if not, write to the Free Software Foundation, Inc.,
//  51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA.
//============================================================================
module emu
(
	`include "sys/emu_ports.vh"
);
// Savestates (rtl/savestate/ss_ctl.sv): the controller on rclk with
// four slots in DDR3, the word bus of the machine's parts and the memory port of its block RAMs
`include "rtl/savestate/ss_index.vh"
wire        ss_hold, ss_wr, ss_wdef, ss_replay, ss_reload;
wire  [9:0] ss_adr;
wire [63:0] ss_wdata, ss_rdata_r, ss_rdata_c;
wire        ss_mbusy, ss_refuse, ss_fzsnd, ss_fzbnd, ss_fzce, ss_fzpbusy, ss_fzpacc, ss_fzidle, ss_fzdisk, ss_ok;
wire        ss_mreq, ss_mwr, ss_mack, ms_req, ms_ack;
wire [23:0] ss_madr;
wire [15:0] ss_mwdat, ss_mrdat, ms_rdat;
wire  [8:0] ss_dk;
wire [31:0] ss_dsig;
wire  [4:0] ss_cc;
wire        ss_rstok;
wire        ss_cfgok;
wire [23:0] ss_fdeadr;
wire        ss_loading;	// a load is copying
wire        ss_busy, ss_err, ss_info_req;	// the controller: busy with a request, the last one failed
wire  [7:0] ss_info;
wire  [1:0] ss_kslot, ss_kosd;	// the keys (ss_keys.sv)
wire        ss_kset, ss_ksave, ss_kload;

///////// Default values for ports not used in this core /////////

assign {UART_RTS, UART_DTR} = 0;
assign {SD_SCK, SD_MOSI, SD_CS} = 'Z;
assign DDRAM_CLK = clk_ram;	// savestates: ss_ctl below

assign VGA_F1 = 0;
wire video24k; // 24kHz or 15kHz video timing, taken at reset
assign VGA_SCALER = 0; // 24kHz, 15kHz: VGA as set in MiSTer.ini (vga_scaler)

assign LED_POWER = 0;
assign BUTTONS = 0;
assign AUDIO_MIX = status[30:29];
assign HDMI_FREEZE = 0;
assign HDMI_BLACKOUT = 0;
assign HDMI_BOB_DEINT = 0;
assign VGA_DISABLE = 0;
assign UART_TXD = 0;

//////////////////////////////////////////////////////////////////
wire mist_active = |dsk_rd[2:0] || |dsk_wr[2:0];   // before the arbiter, so a waiting disk request still lights it
assign LED_USER  = disk_led | ss_busy | ss_err;	// savestates: saving or loading, or it failed
assign LED_DISK  = {1'b0, mist_active};

wire [1:0] ar = status[2:1];

`include "build_id.v" 
parameter CONF_STR = {
	"PC8801;SS3C000000:1000000;",
	"-;",
	"S0,D88,FDD0;",
	"S1,D88,FDD1;",
	"S4,CMTT88,Tape;",
	"OE,Tape Record,Off,On;",
	"RF,SYNC FD0;",
	"RG,SYNC FD1;",
	"-;",
	"O78,Mode,N88V2,N88V1H,N88V1S,N;",
	"O9,Speed,4MHz,8MHz;",
	"-;",
	"P1,Audio & Video;",
	"P1-;",
	"P1O12,Aspect ratio,Original,Full Screen,[ARC1],[ARC2];",
	"P1O34,Scale,Normal,V-Integer,Narrower HV-Integer,Wider HV-Integer;",
	"P1OHJ,Scandoubler Fx,None,HQ2x,CRT 25%,CRT 50%,CRT 75%;",
	"P1OOP,Video timing,31kHz,24kHz,15kHz;",
	"P1OS,Color levels,Linear,Real PC-88;",
	"P1-;",
	"P1OLM,Sound Board,Normal(SR),OnBoard(FA/MA+),Add-on (SB2);",
	"P1OTU,Stereo Mix,None,25%,50%,100%;",
	"P2,Hardware;",
	"P2-;",
	"P2OQR,RAM,Fx (SR/FR/FH/FA),Mx (MR/MH/MA/MC),512KB,1MB;",
	"P2FC1,ROM,Dictionary ROM;",
	"P2FC0,ROM,BIOS ROM;",
	"P2-;",
	"P2OK,Input,Joypad,Mouse;",
	"P2ON,Keyboard layout,JP,US;",
	"P2O[34],Arrow keys,Cursor,Numpad 8/2/4/6;",
	"P2O[33:32],SNAC,Off,Keyboard;",
	"P2-;",
	"P2OA,Basic mode,Basic,Terminal;",
	"P2OB,Cols,80,40;",
	"P2OC,Lines,25,20;",
	"P2OD,Disk boot,Enable,Disable;",
	"-;",
	"R6,Reset;",
	"O[62:61],Savestate Slot,1,2,3,4;",
	"R[59],Save state (Alt+F1-F4);",
	"R[60],Restore state (F1-F4);",
	"O[58],Savestate keys,Off,On;",
	"J,Fire 1,Fire 2;",
	"I,",
	"Tape: recording,",
	"Tape: saved,",
	"Tape: OVERRUN - stopped,",
	"Tape: image full - stopped,",
	"Tape: image changed - stopped,",
	"Tape: no writable image,",
	"Tape: image is read-only,",
	"Tape: not a .t88 image,",
	"Tape: image too small,",
	"Tape: unsupported serial mode,",
	"Savestate: update MiSTer main,",
	"Savestate: busy,",
	"Savestate: no disk,",
	"Savestate: failed,",
	"Savestate: disks do not match,",
	"Savestate: disk changed,",
	"Savestate: sound not saved,",
	"Savestate: other version,",
	"Savestate: other ROM files,",
	"Savestate: Tape Record is On;",
	"V,v",`BUILD_DATE
};

/////////////////  CLOCKS  ////////////////////////

wire clk_ram, clk_sys, clk_emu;
wire pll_locked;

pll pll
(
	.refclk(CLK_50M),
	.rst(0),
	.outclk_0(clk_ram),
	.outclk_1(clk_sys),
	.outclk_2(clk_emu),
	.locked(pll_locked)
);

altddio_out
#(
	.extend_oe_disable("OFF"),
	.intended_device_family("Cyclone V"),
	.invert_output("OFF"),
	.lpm_hint("UNUSED"),
	.lpm_type("altddio_out"),
	.oe_reg("UNREGISTERED"),
	.power_up_high("OFF"),
	.width(1)
)
sdramclk_ddr
(
	.datain_h(1'b0),
	.datain_l(1'b1),
	.outclock(clk_ram),
	.dataout(SDRAM_CLK),
	.aclr(1'b0),
	.aset(1'b0),
	.oe(1'b1),
	.outclocken(1'b1),
	.sclr(1'b0),
	.sset(1'b0)
);

/////////////////  HPS  ///////////////////////////

wire [63:0] status;
wire  [1:0] buttons;

wire [15:0] joystick_0, joystick_1;

wire  [5:0] joyA = ~{joystick_0[5:4],joystick_0[0],joystick_0[1],joystick_0[2],joystick_0[3]};
wire  [5:0] joyB = ~{joystick_1[5:4],joystick_1[0],joystick_1[1],joystick_1[2],joystick_1[3]};

wire        ioctl_download;
wire [15:0] ioctl_index;
wire        ioctl_wr;
wire [24:0] ioctl_addr;
wire  [7:0] ioctl_dout;
reg  [19:0] ldr_addr;
reg   [7:0] ldr_dout;

wire        ps2_kbd_clk_out;
wire        ps2_kbd_data_out;
wire        ps2_kbd_clk_in;
wire        ps2_kbd_data_in;
wire        ps2_mouse_clk_out;
wire        ps2_mouse_data_out;
wire        ps2_mouse_clk_in;
wire        ps2_mouse_data_in;

wire  [31:0] sd_lba;
wire   [4:0] sd_rd;
wire   [4:0] sd_wr;
// The disk requests and acknowledges, on the core side of cmt_arb.
wire   [3:0] dsk_rd;
wire   [3:0] dsk_wr;
wire   [3:0] dsk_ack;
// The tape image's SD requests (slot 4), before and after cmt_arb.
wire  [31:0] cmt_lba, cmt_host_lba;
wire         cmt_rd, cmt_wr, cmt_ack;
wire   [7:0] cmt_buff_din;
wire         cmt_info_req;
wire   [7:0] cmt_info;
wire         own_disk, own_tape;

wire  [4:0] sd_ack;
wire  [8:0] sd_buff_addr;
wire  [7:0] sd_buff_dout;
wire  [7:0] sd_buff_din;
wire        sd_buff_wr;
wire  [4:0] img_mounted;
wire  [3:0] img_readonly;
wire [63:0] img_size;

wire [65:0] ps2_key;
wire [24:0] ps2_mouse;
wire [64:0] sysrtc;
wire [21:0] gamma_bus;
wire  [7:0] uart1_mode;
wire [31:0] uart1_speed;

hps_io #(.CONF_STR(CONF_STR), .PS2DIV(600), .PS2WE(1), .VDNUM(5)) hps_io
(
	.clk_sys(clk_sys),
	.HPS_BUS(HPS_BUS),

	.buttons(buttons),
	.status(status),
	// (the R options as 0: one read back while it is up would stay up)
	.status_in({64'd0, status[63], ss_kosd, 2'b00, status[58:17], 2'b00, status[14:7], 1'b0, status[5:0]}),
	.status_set(ss_kset),
	.status_menumask({en400p}),

	.sd_lba('{sd_lba,sd_lba,sd_lba,sd_lba,cmt_host_lba}),
	.sd_rd(sd_rd & {5{~ss_hold}}),
	.sd_wr(sd_wr & {5{~ss_hold}}),
	.sd_ack(sd_ack),
	.sd_buff_addr(sd_buff_addr),
	.sd_buff_dout(sd_buff_dout),
	.sd_buff_din('{sd_buff_din,sd_buff_din,sd_buff_din,sd_buff_din,cmt_buff_din}),
	.sd_buff_wr(sd_buff_wr),
	.info_req((cmt_info_req & ~ss_hold) | ss_info_req),
	.info(ss_info_req ? ss_info : cmt_info),
 
	.img_mounted(img_mounted),
	.img_readonly(img_readonly),
	.img_size(img_size),

	.gamma_bus(gamma_bus),

	.ioctl_download(ioctl_download),
	.ioctl_index(ioctl_index),
	.ioctl_wr(ioctl_wr),
	.ioctl_addr(ioctl_addr),
	.ioctl_dout(ioctl_dout),
	.ioctl_wait(ldr_wr),

	.ps2_kbd_clk_out(ps2_kbd_clk_out),
	.ps2_kbd_data_out(ps2_kbd_data_out),
	.ps2_kbd_clk_in(ps2_kbd_clk_in),
	.ps2_kbd_data_in(ps2_kbd_data_in),

	.ps2_key(ps2_key),
	.ps2_mouse(ps2_mouse),
	
	.RTC(sysrtc),

	.joystick_0(joystick_0),
	.joystick_1(joystick_1)
);

/////////////////  RESET  /////////////////////////

reg reset_n = 0;
always @(posedge clk_sys) begin
	reg old_download;
	
	old_download <= ioctl_download;
	if(~old_download & ioctl_download) reset_n <= 1;
end

wire reset = buttons[1] | status[6];
// the machine's reset: ss_ctl holds a reset off while a load runs and gives it after the load
wire ss_rmach;
///////////////////////////////////////////////////

wire [1:0] basicmode=~status[8:7];
wire clkmode=status[9];
wire cBT		=~status[10];
wire	c40C	=status[11];
wire	c20L	=status[12];
wire	cDisk	=status[13];
wire	MTSAVE	=1;
wire [1:0]FDsync=status[16:15];
wire	cInDev	=status[20];
wire	cKbUS	=status[23];
wire	cSnacKb	=status[33:32]==2'd1;
// USER_IO[0] is let go, so that a keyboard on the SNAC is not held low while SNAC is Off
assign USER_OUT = {6'b0, 1'b1};
wire [1:0]cSB	=status[22:21];
wire [1:0]cVtiming=status[25:24];

assign CLK_VIDEO = clk_ram;
assign AUDIO_S = 1;

wire disk_led;

wire [7:0] red, green, blue;

// Color levels: the core gives each of R, G and B as a 3-bit level repeated to 8 bits.
// "Real PC-88" maps the levels to what a PC-8801FH puts out, measured through the same
// capture chain as the core: level 0 is black and levels 1-7 rise in even steps from 75.
// The OSD bit is on clk_sys and the colors on CLK_VIDEO, so the bit passes two registers
// first; only color_real is used.
reg color_real_s1 = 0, color_real = 0;
always @(posedge CLK_VIDEO) begin
	color_real_s1 <= status[28];
	color_real    <= color_real_s1;
end
function [7:0] real_level(input [7:0] c);
	case (c[7:5])
		3'd0: real_level = 8'd0;
		3'd1: real_level = 8'd75;
		3'd2: real_level = 8'd105;
		3'd3: real_level = 8'd135;
		3'd4: real_level = 8'd167;
		3'd5: real_level = 8'd197;
		3'd6: real_level = 8'd227;
		default: real_level = 8'd255;
	endcase
endfunction
wire [7:0] red_o   = color_real ? real_level(red)   : red;
wire [7:0] green_o = color_real ? real_level(green) : green;
wire [7:0] blue_o  = color_real ? real_level(blue)  : blue;
wire HSync, VSync, ce_pix, vid_de;

//////////////////  CASSETTE (CMT) INPUT  ///////////////////

// The tape reaches the 8251 as an asynchronous serial line, either from an image in the
// Tape slot or from the ADC, where only the tone is decoded.
localparam CLK_SYS_HZ = 18973214;

wire       cmt_mton;
wire [1:0] cmt_bs;
wire       cmt_cds;
wire [7:0] cmt_mode;   // 8251 mode written by the CPU

// Port 30h is written in the CPU clock domain. The bits are synchronized in two
// stages, and the four are taken as one word only after two equal samples: if
// the bits written by one OUT arrive one clock apart, a mix of old and new bits
// (motor on with the old cassette selection) must not reach the tape logic.
// Writes are at least 1 us apart.
reg [3:0] cmt_port30_s1 = 0, cmt_port30_s2 = 0, cmt_port30_s3 = 0, cmt_port30_s = 0;
always @(posedge clk_sys) begin
	if (!ss_hold) begin
	cmt_port30_s1 <= {cmt_mton, cmt_bs, cmt_cds};
	cmt_port30_s2 <= cmt_port30_s1;
	cmt_port30_s3 <= cmt_port30_s2;
	if (cmt_port30_s3 == cmt_port30_s2) cmt_port30_s <= cmt_port30_s3;
	end
end

wire tape_motor = cmt_port30_s[3];      // 30h bit3
wire tape_sel   = ~cmt_port30_s[2];     // 30h bit5: 0 selects the cassette, 1 RS-232C
wire tape_1200  = cmt_port30_s[1];      // 30h bit4: 1 = 1200 baud, 0 = 600
wire tape_cds   = cmt_port30_s[0];      // 30h bit2

wire tape_on  = tape_sel;
wire tape_run = tape_on & tape_motor;

wire tape_level;
ltc2308_tape #(.CLK_RATE(CLK_SYS_HZ)) tape_adc
(
	.reset(1'b0),
	.clk(clk_sys),

	.ADC_BUS(ADC_BUS),

	.dout(tape_level)
);

wire tape_rxd, tape_mark, tape_space;
cmt_demod #(.CLK_HZ(CLK_SYS_HZ)) tape_demod
(
	.clk(clk_sys),
	.reset(1'b0),

	.level(tape_level),
	.rxd(tape_rxd),
	.tone_mark(tape_mark),
	.tone_space(tape_space),
	.HOLD(ss_hold)
);

// Tape image playback (SD slot 4 -> 8251 RxD) and recording (8251 TxD -> SD slot 4).
wire cmt_rst_n = reset_n & ~ss_rmach;
// OSD "Tape Record". Switched On while a load copies, it does nothing until it is Off once or the machine is
// reset: a state saved with the motor on would start a recording over the image. (ss_load_d: also when it is
// switched On on the edge the machine runs on)
reg  cmt_rec_lock = 1'b0;
reg  ss_load_d = 1'b0;
wire cmt_rec_on = status[14] & ~cmt_rec_lock & ~ss_load_d;
always @(posedge clk_sys) begin
	ss_load_d <= ss_loading;
	if (!status[14] | !cmt_rst_n)        cmt_rec_lock <= 1'b0;
	else if (ss_loading | ss_load_d)     cmt_rec_lock <= 1'b1;
end

// The frame shape comes from the mode the CPU wrote, so the image is sent the way the
// program expects to receive it.
wire [3:0] cmt_data_bits  = 4'd5 + {2'b0, cmt_mode[5:4]};
wire       cmt_parity_en  = cmt_mode[3];
wire       cmt_parity_odd = ~cmt_mode[2];
// e8251 counts stop bits in halves and its receiver checks only one, so round up.
wire [1:0] cmt_stop_bits  = cmt_mode[1] ? 2'd2 : 2'd1;
// Only the x16 factor is supported: x1 cannot reach 1200 baud with an 11-bit divisor,
// and at x64 the receiver samples at the end of the start bit.
wire cmt_mode_ok = (cmt_mode[7:6] == 2'b10);

// Must match SYSCLK in PC88MiSTer.vhd; CMT_DIV_9600 is the core's own RS-232C divisor.
localparam int CMT_SYSCLK_HZ = CLK_SYS_HZ;
localparam int CMT_OVERSAMP  = 16;
localparam [10:0] CMT_DIV_9600 = 11'(CMT_SYSCLK_HZ/(2*CMT_OVERSAMP*9600) - 1);
localparam [10:0] CMT_DIV_1200 = 11'(CMT_SYSCLK_HZ/(2*CMT_OVERSAMP*1200) - 1);
localparam [10:0] CMT_DIV_600  = 11'(CMT_SYSCLK_HZ/(2*CMT_OVERSAMP*600)  - 1);

// The mount notices of the drives and the tape, held over a freeze of the machine (ss_mnt): its
// receivers take them only after the freeze, the tape also only out of a reset of the machine.
wire  [2:0] mnt_x;
wire [63:0] size_x;
wire        ro_x;
wire  [1:0] mnt_held;
ss_mnt ss_mnt(.clk(clk_sys), .hold(ss_hold), .ok(cmt_rst_n), .mnt_in({img_mounted[4], img_mounted[1:0]}),
	.size_in(img_size), .ro_in(img_readonly[0]), .mnt_out(mnt_x), .size_out(size_x), .ro_out(ro_x), .held(mnt_held));

// img_mounted can stay high for a while; cmt_file wants a single-clock pulse.
// MiSTer signals an eject with a size of 0. A reset keeps the image in (cmt_file rewinds it).
reg cmt_mnt_d   = 1'b0;
reg cmt_present = 1'b0;
wire cmt_mnt_pulse = mnt_x[2] & ~cmt_mnt_d;
always @(posedge clk_sys) begin
	if (!ss_hold) begin
	if (!cmt_rst_n) cmt_mnt_d <= 1'b0;
	else            cmt_mnt_d <= mnt_x[2];
	if (cmt_rst_n && cmt_mnt_pulse) cmt_present <= |size_x;
	end
end

wire cmt_txd, cmt_ser_busy, cmt_cap_busy;
wire cmt_mark, cmt_space;   // a .t88 MARK or SPACE is playing
wire cmt_play_run, cmt_rec_run, cmt_rec_active;
wire cmt_rec_busy;          // the recorder still has blocks to write, also after Tape Record goes off
// The tape is only paused by a savestate, not saved. A freeze waits until a recording is on the
// card: a mount during the freeze would discard what is left of it.
wire cmt_quiet = ~cmt_rec_active & ~cmt_cap_busy & ~cmt_rec_busy;

// Playback and recording are exclusive; Tape Record selects which one the motor runs.
cmt_deck cmt_deck_i
(
	.clk(clk_sys),
	.rst_n(cmt_rst_n),
	.mton(tape_motor),
	.cmt_sel(tape_on),
	.rec_enable(cmt_rec_on),
	.file_mounted(cmt_present),
	.play_run(cmt_play_run),
	.tape_run(),
	.rec_run(cmt_rec_run),
	.rec_active(cmt_rec_active),
	.HOLD(ss_hold)
);

// The serializer finishes the byte it is sending after the motor stops, and the capture
// finishes the byte it is receiving, so the line and the USART clock selection stay with
// the tape until that frame is through. While recording, the line idles at mark.
wire cmt_line_hold = cmt_play_run | cmt_rec_run | cmt_ser_busy | cmt_cap_busy;

// Rate and shape are taken only while no frame is being sent; the CPU may rewrite them at
// any time. A change by the CPU while frames follow each other waits until the line is idle,
// so a .cmt image and the 8251's clock change together.
reg       cmt_baud_hold  = 1'b0;
// A .t88 image is sent at the rate written in its data block, a .cmt image at the CPU's rate.
// The 8251 always receives at the CPU's rate, so a 600 baud image read with CAS1: fails as on
// a PC-8801FH.
wire      cmt_is_t88, cmt_t88_speed1200;
wire      cmt_tx_1200 = cmt_is_t88 ? cmt_t88_speed1200 : tape_1200;
reg       cmt_tx_hold    = 1'b0;
reg [3:0] cmt_fmt_bits_h = 4'd8;
reg       cmt_fmt_pen_h  = 1'b0;
reg       cmt_fmt_podd_h = 1'b0;
reg [1:0] cmt_fmt_stop_h = 2'd2;
always @(posedge clk_sys) begin
	if (!ss_hold) begin
	if (!cmt_rst_n) begin
		cmt_baud_hold  <= 1'b0;
		cmt_tx_hold    <= 1'b0;
		cmt_fmt_bits_h <= 4'd8;
		cmt_fmt_pen_h  <= 1'b0;
		cmt_fmt_podd_h <= 1'b0;
		cmt_fmt_stop_h <= 2'd2;
	end
	else if (!cmt_ser_busy) begin
		cmt_baud_hold  <= tape_1200;
		cmt_tx_hold    <= cmt_tx_1200;
		cmt_fmt_bits_h <= cmt_data_bits;
		cmt_fmt_pen_h  <= cmt_parity_en;
		cmt_fmt_podd_h <= cmt_parity_odd;
		cmt_fmt_stop_h <= cmt_stop_bits;
	end
	end
end

// No frame starts on the clock the held values change. When a .t88 image's rate changes,
// the next frame also waits for the line to go idle, since data blocks may follow without a gap
// (and so does a .cmt mounted while the last .t88 rate is still held). cmt_tx_wait is the real
// gate: cmt_cfg_new only stops a frame on an idle clock, and the next block can start while busy.
wire cmt_tx_new  = (cmt_tx_1200 != cmt_tx_hold);
wire cmt_tx_wait = cmt_is_t88 ? cmt_tx_new : (cmt_tx_hold != cmt_baud_hold);
wire cmt_cfg_new = (tape_1200 != cmt_baud_hold) | cmt_tx_new | (cmt_data_bits != cmt_fmt_bits_h) |
                   (cmt_parity_en != cmt_fmt_pen_h) | (cmt_parity_odd != cmt_fmt_podd_h) |
                   (cmt_stop_bits != cmt_fmt_stop_h);
wire cmt_run_frame = cmt_play_run & cmt_mode_ok & ~(~cmt_ser_busy & cmt_cfg_new);
wire cmt_run       = cmt_run_frame & ~cmt_tx_wait;

// clocks per bit, minus one: (D+1) x 2 x 16
wire [10:0] cmt_com_div = (cmt_line_hold & cmt_mode_ok) ? (cmt_baud_hold ? CMT_DIV_1200 : CMT_DIV_600)
                                                       : CMT_DIV_9600;
wire [15:0] cmt_div     = ((16'(cmt_com_div) + 16'd1) << 5) - 16'd1;
wire [10:0] cmt_tx_com_div = (cmt_line_hold & cmt_mode_ok) ? (cmt_tx_hold ? CMT_DIV_1200 : CMT_DIV_600)
                                                          : CMT_DIV_9600;
wire [15:0] cmt_tx_div     = ((16'(cmt_tx_com_div) + 16'd1) << 5) - 16'd1;

// The USART clock follows the image while it holds the line, otherwise the ADC tape
// while its motor runs, otherwise the RS-232C rate as before.
wire [1:0] cmt_clk_sel = (cmt_line_hold & cmt_mode_ok) ? (cmt_baud_hold ? 2'b10 : 2'b01)
                       : tape_run                      ? (tape_1200     ? 2'b10 : 2'b01)
                       : 2'b00;

// With no image mounted and Tape Record off this is the ADC path exactly as before. A
// mounted image idles at mark, and ejecting it hands the line back to the ADC once neither
// playback nor recording holds it. With RS-232C selected nothing is connected, and the
// line idles at mark as on a PC-8801FH.
wire cmt_line_mark = cmt_present & tape_on;
wire cmt_rxd = cmt_line_hold ? cmt_txd : (cmt_line_mark | ~tape_on) ? 1'b1 : tape_run ? tape_rxd : 1'b0;

// Port 40h bit 2, measured on a PC-8801FH: 0 while the motor is off or RS-232C is
// selected. Otherwise 1 after a mark (2400 Hz) and 0 after a space (1200 Hz), kept
// through silence; until the first tone it is the inverse of the 30h bit 2 written with
// the OUT that turned this on. An image gives the bits it sends and, for a .t88, its MARK
// and SPACE records.
// A frame still being sent comes before the record that follows it.
wire img_mark  = cmt_ser_busy ?  cmt_txd : cmt_mark;
wire img_space = cmt_ser_busy ? ~cmt_txd : cmt_space;
wire dcd_mark  = cmt_line_mark ? cmt_run_frame & img_mark  : tape_mark;
wire dcd_space = cmt_line_mark ? cmt_run_frame & img_space : tape_space;
reg  dcd_hold = 1'b0, cmt_dcd = 1'b0, tape_run_d = 1'b0;
always @(posedge clk_sys) begin
	if (!ss_hold) begin
	tape_run_d <= tape_run;
	if (!tape_run_d)    dcd_hold <= ~tape_cds;
	else if (dcd_mark)  dcd_hold <= 1'b1;
	else if (dcd_space) dcd_hold <= 1'b0;
	cmt_dcd <= tape_run & dcd_hold;
	end
end

// diskemu takes the shared sd_buff_wr without looking at its ack, so tape and disk
// transfers must not overlap. cmt_arb lets one side at a time through to the host.
cmt_arb cmt_arb_i
(
	.clk(clk_sys),
	.rst_n(cmt_rst_n),

	.dsk_rd(dsk_rd),
	.dsk_wr(dsk_wr),
	.dsk_ack(dsk_ack),

	.tap_rd(cmt_rd),
	.tap_wr(cmt_wr),
	.tap_ack(cmt_ack),
	.tap_lba(cmt_lba),
	.host_lba(cmt_host_lba),

	.host_rd(sd_rd),
	.host_wr(sd_wr),
	.host_ack(sd_ack),

	.own_disk(own_disk),
	.own_tape(own_tape),
	.HOLD(ss_hold)
);

wire [31:0] cmt_play_lba;
wire        cmt_play_rd, cmt_play_ack;

cmt_play #(.TICK_CLK(CMT_SYSCLK_HZ/4800)) cmt_play_i
(
	.clk(clk_sys),
	.rst_n(cmt_rst_n),

	.run(cmt_run),

	.mounted(cmt_mnt_pulse),
	.img_size(size_x),

	.sd_lba(cmt_play_lba),
	.sd_rd(cmt_play_rd),
	.sd_ack(cmt_play_ack),
	.sd_buff_addr(sd_buff_addr),
	.sd_buff_dout(sd_buff_dout),
	.sd_buff_wr(sd_buff_wr & own_tape),

	.div(cmt_tx_div),
	.data_bits(cmt_fmt_bits_h),
	.parity_en(cmt_fmt_pen_h),
	.parity_odd(cmt_fmt_podd_h),
	.stop_bits(cmt_fmt_stop_h),

	.txd(cmt_txd),
	.ser_busy(cmt_ser_busy),
	.ser_load(),

	.is_t88(cmt_is_t88),
	.eof(),
	.no_file(),
	.carrier(cmt_mark),
	.space(cmt_space),
	.t88_done(),
	.t88_bad_tag(),
	.t88_speed_1200(cmt_t88_speed1200),
	.HOLD(ss_hold)
);

// Recording: the 8251's transmit line is captured byte by byte and written to the mounted
// .t88 as DATA blocks. cmt_rec also merges the playback requests into the one SD port.
wire       cmt_txd_8251;
wire       cmt_ev_req;
wire [3:0] cmt_ev_code;

cmt_rec #(.TICK_CLK(CMT_SYSCLK_HZ/4800), .FLUSH_CLK(CMT_SYSCLK_HZ)) cmt_rec_i
(
	.clk(clk_sys),
	.rst_n(cmt_rst_n),

	.txd(cmt_txd_8251),
	.div(cmt_div),
	.data_bits(cmt_fmt_bits_h),
	.parity_en(cmt_fmt_pen_h),
	.parity_odd(cmt_fmt_podd_h),
	.cap_busy(cmt_cap_busy),
	.busy(cmt_rec_busy),

	.rec_run(cmt_rec_run & cmt_mode_ok),
	.rec_active(cmt_rec_active),
	.rec_enable(cmt_rec_on),
	.speed_1200(cmt_baud_hold),
	.mode_ok(cmt_mode_ok),

	.mounted(cmt_mnt_pulse),
	.img_size(size_x),
	.img_ro(ro_x),

	.play_lba(cmt_play_lba),
	.play_rd(cmt_play_rd),
	.play_ack(cmt_play_ack),

	.sd_lba(cmt_lba),
	.sd_rd(cmt_rd),
	.sd_wr(cmt_wr),
	.sd_ack(cmt_ack),
	.sd_buff_addr(sd_buff_addr),
	.sd_buff_dout(sd_buff_dout),
	.sd_buff_wr(sd_buff_wr & own_tape),
	.sd_buff_din(cmt_buff_din),

	.ev_req(cmt_ev_req),
	.ev_code(cmt_ev_code),
	.HOLD(ss_hold)
);

// INFO_BASE is the position of the first tape line in the "I," list of CONF_STR.
cmt_ev #(.INFO_BASE(8'd1)) cmt_ev_i
(
	.clk(clk_sys),
	.rst_n(cmt_rst_n),
	.ev_req(cmt_ev_req),
	.ev_code(cmt_ev_code),
	.info_req(cmt_info_req),
	.info(cmt_info),
	.HOLD(ss_hold)
);

PC88MiSTer PC88_top
(
	.clk21m(clk_sys),
	.rclk(clk_ram),
	.emuclk(clk_emu),
	.plllocked(pll_locked),
	
	.sysrtc(sysrtc),

	.LOADER_ADR(ldr_addr),
	.LOADER_WDAT(ldr_dout),
	.LOADER_OE((ioctl_download | ldr_wr) & ~ldr_done),
	.LOADER_WR(ldr_wr),
	.LOADER_ACK(ldr_ack),
	.LOADER_DONE(ldr_done),
	.JISYO_EN(ldr_jisyo),
	.RAMTYPE(status[27:26]),

	.pMemCke(SDRAM_CKE),
	.pMemCs_n(SDRAM_nCS),
	.pMemRas_n(SDRAM_nRAS),
	.pMemCas_n(SDRAM_nCAS),
	.pMemWe_n(SDRAM_nWE),
	.pMemUdq(SDRAM_DQMH),
	.pMemLdq(SDRAM_DQML),
	.pMemBa1(SDRAM_BA[1]),
	.pMemBa0(SDRAM_BA[0]),
	.pMemAdr(SDRAM_A),
	.pMemDat(SDRAM_DQ),

	.pPs2Clkin(ps2_kbd_clk_out),
	.pPs2Clkout(ps2_kbd_clk_in),
	.pPs2Datin(ps2_kbd_data_out),
	.pPs2Datout(ps2_kbd_data_in),

	.ps2_mouse(ps2_mouse),

	.pJoyA(joyA),
	.pJoyB(joyB),

	.mist_mounted({img_mounted[3:2], mnt_x[1:0]}),
	.mist_readonly(img_readonly),
	.mist_imgsize(size_x),
	.mist_held(mnt_held),

	.mist_lba(sd_lba),
	.mist_rd(dsk_rd),
	.mist_wr(dsk_wr),
	.mist_ack({dsk_ack[3:2], |dsk_ack[1:0], |dsk_ack[1:0]}),

	.mist_buffaddr(sd_buff_addr),
	.mist_buffdout(sd_buff_dout),
	.mist_buffdin(sd_buff_din),
	.mist_buffwr(sd_buff_wr & own_disk),

	.pFd_sync(FDsync),

	.pLed(disk_led),
	.pDip({clkmode,2'b0,cDisk,c20L,c40C,MTSAVE,cBT,basicmode}),
	.pCoreConfig({cKbUS,cVtiming,cSB,cInDev}),
	.pNumArrow(status[34]),
	.pPsw(2'b11),

	.pVideoR(red),
	.pVideoG(green),
	.pVideoB(blue),
	.pVideoHS(HSync),
	.pVideoVS(VSync),
	.pVideoEN(vid_de),
	.pVideoClk(ce_pix),
	.pVideo24k(video24k),

	.pSndL(AUDIO_L),
	.pSndR(AUDIO_R),

	.cmt_mton(cmt_mton),
	.cmt_bs(cmt_bs),
	.cmt_cds(cmt_cds),
	.cmt_dcd(cmt_dcd),
	.cmt_clk_sel(cmt_clk_sel),
	.cmt_mode(cmt_mode),
	.pCOM_RxD(cmt_rxd),
	.pCOM_TxD(cmt_txd_8251),

	.ss_hold(ss_hold), .ss_adr(ss_adr), .ss_wdata(ss_wdata), .ss_wr(ss_wr), .ss_wdef(ss_wdef),
	.ss_replay(ss_replay), .ss_rdata_r(ss_rdata_r), .ss_rdata_c(ss_rdata_c), .ss_busy(ss_mbusy), .ss_refuse(ss_refuse),
	.ss_fzsnd(ss_fzsnd), .ss_fzbnd(ss_fzbnd), .ss_fzce(ss_fzce), .ss_fzpbusy(ss_fzpbusy), .ss_fzpacc(ss_fzpacc), .ss_fzidle(ss_fzidle), .ss_fzdisk(ss_fzdisk), .ss_ok(ss_ok),
	.ss_mreq(ss_mreq), .ss_mwr(ss_mwr), .ss_madr(ss_madr), .ss_mwdat(ss_mwdat), .ss_mrdat(ss_mrdat), .ss_mack(ss_mack),
	.ss_reload(ss_reload), .ms_req(ms_req), .ms_rdat(ms_rdat), .ms_ack(ms_ack),
	.ss_dk(ss_dk), .ss_dsig(ss_dsig), .ss_clkcount(ss_cc), .ss_rstok(ss_rstok),
	.ss_cfgok(ss_cfgok), .ss_fdeadr(ss_fdeadr),

	.pSnacKbEn(cSnacKb),
	.pSnacKbRxd(USER_IN[0]),

	.rstn(reset_n & ~ss_rmach)
);

wire ldr_ack;
reg ldr_wr = 0;
reg ldr_end = 0;
reg ldr_done = 0;
wire ldr_idx0 = (ioctl_index == 16'h0000);	// boot.rom, or FC0 in CONF_STR
wire ldr_idx1 = (ioctl_index[5:0] == 6'd1);	// FC1 in CONF_STR
wire ldr_in1 = ~|ioctl_addr[24:19];	// within the 512KB of the dictionary
// The dictionary is used only when the file is 512KB: its last byte came and
// nothing after it. Main_MiSTer sends it at start before boot.rom, so before
// the CPU runs. It also comes before a BIOS ROM chosen in the OSD, as FC1 is
// before FC0 in CONF_STR: Main sends them in that order and ldr_done is set
// at the end of the first index 0 download. A file chosen while the core runs
// comes after ldr_done and is not taken until the core is loaded again.
reg ldr_jisyo = 0;
reg jisyo_last = 0;
reg jisyo_over = 0;
// The CRC-32 of the bytes of the ROMs taken (boot.rom or the BIOS ROM, and the dictionary): a savestate holds it
// and is not loaded on other ROMs.
reg [31:0] ldr_crc = 32'hFFFFFFFF;
function automatic [31:0] crc8(input [31:0] c, input [7:0] d);
	integer i;
	begin
		crc8 = c;
		for (i = 7; i >= 0; i = i - 1) crc8 = {crc8[30:0], 1'b0} ^ ((crc8[31] ^ d[i]) ? 32'h04C11DB7 : 32'd0);
	end
endfunction
always @(posedge clk_sys) begin
	reg old_ack, old_download;

	old_download <= ioctl_download;
	old_ack <= ldr_ack;

	if(~old_ack & ldr_ack & ldr_wr) ldr_wr <= 0;
	// The address and data are held until the write is acknowledged: at the end
	// of the download hps_io moves ioctl_addr on without waiting for ioctl_wait.
	// boot.rom or the BIOS ROM chosen in the OSD (FC0: index 0, and Main does not
	// send boot.rom then), and the dictionary ROM of the MA chosen in the OSD
	// (FC1: index 1 in the low 6 bits, the extension number above them).
	if(ioctl_wr & ~ldr_done & (ldr_idx0 | (ldr_idx1 & ldr_in1))) begin
		ldr_crc <= crc8(ldr_crc, ioctl_dout);
		ldr_wr <= 1;
		ldr_addr <= {ldr_idx1, ioctl_addr[18:0]};
		ldr_dout <= ioctl_dout;
	end

	if(~old_download & ioctl_download & ldr_idx1) begin
		jisyo_last <= 0;
		jisyo_over <= 0;
		if(~ldr_done) ldr_crc <= 32'hFFFFFFFF;
	end
	if(ioctl_wr & ~ldr_done & ldr_idx1) begin
		if(~ldr_in1) jisyo_over <= 1;
		if(ioctl_addr == 25'h7FFFF) jisyo_last <= 1;
	end
	// (it comes before boot.rom or the BIOS ROM, so a file not used is taken out of the CRC by starting it again)
	if(old_download & ~ioctl_download & ldr_idx1 & ~ldr_done) begin
		ldr_jisyo <= jisyo_last & ~jisyo_over;
		if(~jisyo_last | jisyo_over) ldr_crc <= 32'hFFFFFFFF;
	end

	// Done only when the last write is acknowledged. Until then LOADER_OE keeps
	// the loader on the SDRAM port, so the last byte is not lost.
	if(old_download & ~ioctl_download & ldr_idx0) ldr_end <= 1;
	if(ldr_end & ~ldr_wr & ~ioctl_wr) ldr_done <= 1;
end


//////////////////   SD LED   ///////////////////
// reg sd_act;

always @(posedge clk_sys) begin
	reg old_mosi, old_miso;
	integer timeout = 0;

	old_mosi <= SD_MOSI;
	old_miso <= SD_MISO;

	// sd_act <= 0;
	if(timeout < 1000000) begin
		timeout <= timeout + 1;
		// sd_act <= 1;
	end

	if((old_mosi ^ SD_MOSI) || (old_miso ^ SD_MISO)) timeout <= 0;
end

////////////////////////////  VIDEO  ////////////////////////////////////


assign VGA_SL = sl[1:0];
reg en400p = 0;
always @(posedge CLK_VIDEO) en400p <= (HDMI_HEIGHT == 1080 &&  !scale);

wire vga_de;

video_freak video_freak
(
    .*,
    .VGA_DE_IN(vga_de),
    .ARX((!ar) ? 12'd16 : (ar - 1'd1)),
    .ARY((!ar) ? 12'd10 : 12'd0),
    .CROP_SIZE((en400p & ~video24k) ? 10'd400 : 10'd0),
    .CROP_OFF(0),
    .SCALE(status[4:3])
);


wire [2:0] scale = status[19:17];
wire [2:0] sl = scale ? scale - 1'd1 : 3'd0;

// wire freeze = 0;
wire freeze_sync;

assign CE_PIXEL=ce_pix;

gamma_fast gamma
(
    .clk_vid(CLK_VIDEO),
    .ce_pix(CE_PIXEL),

    .gamma_bus(gamma_bus),

    .HSync(HSync),
    .VSync(VSync),
    .DE(vid_de),
    .RGB_in( {red_o,green_o,blue_o}),
   

    .HSync_out(VGA_HS),
    .VSync_out(VGA_VS),
    .DE_out(vga_de),
    .RGB_out({VGA_R,VGA_G,VGA_B})
);

// Savestates: the keys and the controller. The tape is not in the save: ss_hold only pauses it.
// A save or a load is refused while the disk emulator loads or writes back an image and while a recording
// session is open (dk[8]: busy). After Tape Record goes Off, one waits for the end of the byte being captured.

ss_keys ss_keys(.clk(clk_sys), .ps2_key(ps2_key[10:0]), .status_slot(status[62:61]), .busy(ss_busy),
	.defer(reset | ss_rmach | status[59] | status[60]), .enable(status[58]), .slot(ss_kslot), .osd_slot(ss_kosd),
	.slot_set(ss_kset), .req_save(ss_ksave), .req_load(ss_kload));

// What tells the ROMs of a savestate from others (word 3): whether the dictionary ROM is used, and the CRC of the
// ROMs. The OSD settings may differ on a load: RAM and Video timing, taken at the machine's reset, come back with the
// save until the next one, and the others go on as they are on the OSD.
wire [63:0] ss_roms = {31'd0, ldr_jisyo, ldr_crc};

ss_ctl #(.NREG(SS_NREG), .RB(SS_RB), .RW(SS_RW), .RC(SS_RC), .R2(SS_R2),
	.NMAREA(SS_NMAREA), .MID(SS_MID), .MVER(SS_MVER), .MLEN(SS_MLEN),
	.FDB_B(SS_FDB_B), .FDB_N(SS_FDB_N), .FDB_K(SS_FDB_K), .FDB_RD(SS_FDB_RD), .FDB_AD(SS_FDB_AD)) ss_ctl
(
	.clk(clk_ram), .clk21(clk_sys), .reset(reset), .rst_mach(ss_rmach),
	.req_save(status[59] | ss_ksave), .req_load(status[60] | ss_kload), .slot(ss_kslot), .mnt(|img_mounted),
	.loading(ss_loading), .busy(ss_busy), .err(ss_err), .info(ss_info), .info_req(ss_info_req),
	.ss_ok(ss_ok), .sd_idle(~|sd_rd && ~|sd_wr && ~|sd_ack), .rst_ok(ss_rstok & reset_n & ~reset),
	.dk({ss_dk[8] | cmt_rec_active, ss_dk[7:0]}), .dsig(ss_dsig), .clkcount(ss_cc),
	.fz_bnd(ss_fzbnd), .fz_ce(ss_fzce), .fz_snd(ss_fzsnd), .fz_pbusy(ss_fzpbusy), .fz_pacc(ss_fzpacc),
	.fz_idle(ss_fzidle & cmt_quiet), .fz_disk(ss_fzdisk & cmt_quiet),
	.roms(ss_roms), .rec(status[14]), .cfg_ok(ss_cfgok), .fde_adr(ss_fdeadr),
	.ss_hold(ss_hold), .ss_adr(ss_adr), .ss_wdata(ss_wdata), .ss_wr(ss_wr), .ss_wdef(ss_wdef),
	.ss_replay(ss_replay), .ss_reload(ss_reload), .ss_rdata_r(ss_rdata_r), .ss_rdata_c(ss_rdata_c),
	.ss_busy(ss_mbusy), .ss_refuse(ss_refuse),
	.ss_mreq(ss_mreq), .ss_mwr(ss_mwr), .ss_madr(ss_madr), .ss_mwdat(ss_mwdat), .ss_mrdat(ss_mrdat), .ss_mack(ss_mack),
	.ms_req(ms_req), .ms_rdat(ms_rdat), .ms_ack(ms_ack),
	.DDRAM_BUSY(DDRAM_BUSY), .DDRAM_BURSTCNT(DDRAM_BURSTCNT), .DDRAM_ADDR(DDRAM_ADDR), .DDRAM_DOUT(DDRAM_DOUT),
	.DDRAM_DOUT_READY(DDRAM_DOUT_READY), .DDRAM_RD(DDRAM_RD), .DDRAM_DIN(DDRAM_DIN), .DDRAM_BE(DDRAM_BE), .DDRAM_WE(DDRAM_WE)
);

endmodule
