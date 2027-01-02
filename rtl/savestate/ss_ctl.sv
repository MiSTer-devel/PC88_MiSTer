// Copyright (C) 2026 Yoshiaki Okuyama
// SPDX-License-Identifier: GPL-2.0-or-later
//
// The save-state controller, on rclk.
// The parts of the machine hang on a bus of 64-bit words (ss_adr, ss_wdata, ss_wr, ss_replay,
// ss_reload; ss_rdata from the parts on rclk and on clk21m, ss_busy, ss_refuse). The regions of the
// words are the parameters RB, RW, RC (ss_index.vh).
//
// Common beats: the rclk edges that are clk21m edges. Every strobe of the bus is a level from one
// common edge to the next (4 rclk), so a part on clk21m sees it once and a part on rclk up to four
// times. A word is read three common beats after its address is put out (the RAM words of opn_ss).
// The parts' words come without a register and ORed (a part puts out 0 for an address not its own):
// rcap takes them on every rclk, and the word is used on that third common edge from rcap, taken one
// rclk before it. The machine is frozen then and the address has not moved since it was put out, so
// what rcap takes there was launched three rclk or more before (the last: opn_ss's RAM, on the
// second common edge): a multicycle path of 3 in PC88.sdc.
//
// A save freezes the machine on a common edge where nothing is on its way inside it: the SDRAM
// engine and SD are idle, no reset is held, both CPUs are on an instruction boundary and do not
// step on the edge, the sound chips may stop, and the main port has been idle for three common
// beats (fz_* inputs). A load waits only for the SDRAM, SD and resets, the port idle for three
// beats, no CPU step on the edge, no access being taken and the disk side quiet (fz_disk). Neither waits more than FZMAX: then
// the request is refused (busy) and the machine was not stopped.
//
// Main does not talk to the core. Main's process_ss reads the .ss files of a set of disks into the
// slots and writes FFFFFFFFh into the low half of word 0, and writes a slot out to its file when
// that count changes. A request is refused, in this order, while an image is being loaded or
// written back (busy), when no disk is in (no disk), and when word 0 is neither FFFFFFFFh nor the
// count this core last wrote into the slot (update MiSTer main). A mount (any bit of img_mounted)
// from the request on refuses a save that has not written word 0 yet and a load that has not
// started to copy; a load that has started is copied through and the machine reset, unless it has committed (below).
//
// Save: refused when a sound chip's shadow is not reliable (ss_refuse); else the words, the table of
// the SDRAM parts and their contents, the RAM wrappers reload (ss_reload), the head words, the end
// mark, the header, and last word 0 (read again first: if it changed, the save is refused). Load:
// the header, the head words (the disk mark against the drives now), the size in word 0 and the end
// mark, the words a save has, the versions and the table are checked before anything changes; then
// the areas are copied, every word is written twice, ss_replay goes out once and the machine runs on
// from the round position of the save (clkcount) once ss_busy has dropped. A CRC of the head words
// and the contents (A) and one of the words (R, checked on both passes) must match the end mark:
// if not, the machine is reset.
//
// The words of the parts the machine's reset does not clear (R2: the OSD settings' crossing, the SDRAM
// controller and its bridges, the posted write, the disk emulator and the like) are read on both passes
// into a copy here and not written. They are written, twice, from that copy only after every check has
// passed (both CRCs, the size and no mount): that is the point a load commits. A load that fails before that
// leaves those parts as they were and resets the machine; a mount after it does not stop it (the slot is
// not read again).
//
// Every wait for an answer of DDR3 has a bound (not the wait until it takes a request, DDRAM_BUSY): a read
// not answered in RDMAX refuses the request (or, in a load that has begun to copy, resets the machine), and
// the next read waits for that answer (or RDMAX more) so that a late one is not taken for it; the header
// read back after a save at most DRNMAX times; ss_busy and the run on at most FZMAX (then the machine is
// reset, still frozen; opn_ss leaves any state on it).
//
// The SDRAM bridge of the FD emulator (FDEB) keeps the last word it read and its address. The disk images are not
// in a save, so after a load that word may be an old one: once the words are written, the word at the address
// the FD emulator reads now (fde_adr, from the parts just loaded) is read through the ss port of the SDRAM and
// written into FDEB with that address (the FDB_N words of its region from FDB_B + 1 written again, read off the
// bus, with the data at bit FDB_RD and the address at bit FDB_AD of word FDB_K).
//
// What tells the ROMs from others (roms: their CRC, and whether the dictionary is used) is word 3 of a save. A
// load on other ROMs is refused before anything changes. The OSD settings are not compared: those taken at the
// machine's reset come back with the save, the others go on as they are now, as when they are changed while the
// machine runs. Tape Record is the exception (rec): a load is refused while it is On up to the freeze, as a save
// made with the motor on would start a recording over the image (switched On later, the top level holds it back:
// loading). The OSD settings that cross to rclk (cfg_ok: the two sides
// the same) must have crossed for a freeze.
//
// A slot (64-bit words from its start): 0 {its size in 32-bit words less 2, the count of saves},
// 1 the header, 2 {what tells the disks in the drives from others, the mark of the save},
// 3 the ROMs, 4 {clkcount at the freeze, the disk mark, the entries of the table}, 16-31 the
// words a save has (a bit each), 32-1055 the words, 1056 the table of the SDRAM parts (two words
// an entry), 2080 their contents (each part from a new word, bit 63 first), then the end mark
// {MAGIC, version, the mark} and {CRC R, CRC A}.

module ss_ctl #(
	parameter [28:0] BASE = 29'h07800000,	// in 64-bit words (0x3C000000)
	parameter [28:0] SLOTW = 29'h00200000,	// 16 MB a slot
	parameter [7:0] INFO_MAIN = 8'd11, INFO_BUSY = 8'd12, INFO_NODISK = 8'd13, INFO_FAIL = 8'd14,
	parameter [7:0] INFO_DISK = 8'd15, INFO_MNT = 8'd16, INFO_SND = 8'd17, INFO_OLD = 8'd18, INFO_ROM = 8'd19,
	parameter [7:0] INFO_REC = 8'd20,
	parameter [26:0] FZMAX = 27'd75892857,	// the longest wait for a freeze (1 s), for ss_busy and for the machine to run on
	parameter [19:0] RDMAX = 20'd759000,	// the longest wait for a read of DDR3 (10 ms)
	parameter [11:0] DRNMAX = 12'd4000,	// the most reads of the header after a save's last write
	// the SDRAM areas of the machine (in 16-bit words; the disk images are not in the save)
	parameter NAREA = 3,
	parameter [4*24-1:0] ABASE = {24'h0, 24'h600000, 24'h200000, 24'h400000},
	parameter [4*24-1:0] ALEN  = {24'h0, 24'h040000, 24'h100000, 24'h028000},
	// the memory areas of the RAM wrappers (block RAM): their number, their ids (MS_ID of the wrapper,
	// 8 bits each), versions (8 bits each: raised when the meaning of the words changes) and lengths
	// (16-bit words, 24 bits each, not 0)
	parameter NMAREA = 0,
	parameter [8*(NMAREA > 0 ? NMAREA : 1)-1:0] MID = 8'd255,
	parameter [8*(NMAREA > 0 ? NMAREA : 1)-1:0] MVER = 8'd0,
	parameter [24*(NMAREA > 0 ? NMAREA : 1)-1:0] MLEN = 24'd0,
	// FDEB in the words (FDB_N 0: none)
	parameter [9:0] FDB_B = 10'd432, parameter [1:0] FDB_N = 2'd0, FDB_K = 2'd1,
	parameter [5:0] FDB_RD = 6'd1, FDB_AD = 6'd17,
	// the entries of the table (W_TBL to W_CONT holds 512)
	parameter [15:0] NTBL = 16'd512,
	// the regions of the words (ss_index.vh)
	parameter NREG = 1,
	parameter [NREG*10-1:0] RB = 10'd16,
	parameter [NREG*10-1:0] RW = 10'd1,
	parameter [NREG-1:0]    RC = 1'b0,	// (the clock of each region: the read ORs both, so it is not used)
	parameter [NREG-1:0]    R2 = 1'b0	// the regions a load writes last, from its own copy (not cleared by the machine's reset)
)(
	input             clk,		// rclk
	input             clk21,	// clk21m: rclk / 4 from the same PLL, in phase
	input             reset,
	output reg        rst_mach = 0,	// the machine's reset (clk21m): reset, held off while a load runs (lhold) and given after it
	input             req_save,	// taken on their rising edges
	input             req_load,
	input       [1:0] slot,		// the slot of a request (taken with it)
	input             mnt,		// a disk or a tape mounted (img_mounted, any bit): its rising edge
	output            loading,	// a load is copying: from its first change of the machine until it runs on or is reset
	output reg        busy = 0,
	output reg        err = 0,		// the last request failed or was refused
	output reg  [7:0] info,		// a line of the OSD for it (the "I," list), held with info_req for 64K rclk
	output reg        info_req = 0,

	input             ss_ok,	// the SDRAM engine may let the machine freeze (or run on)
	input             sd_idle,	// no SD request to Main and none being served
	input             rst_ok,	// every reset of the machine released
	input       [8:0] dk,		// the drives: 1:0 in, 3:2 2DD/2HD, 5:4 drive 0 and 7:6 drive 1 {media type, density written};
							// 8: an image being loaded or written back
	input      [31:0] dsig,		// the disks in them (diskemu_mister's SSSIG: 16 bits a drive, 0: none in)
	input       [4:0] clkcount,	// the CPUs' round (sdramcde0cvDEMU2)
	input             fz_bnd,	// both CPUs on an instruction boundary
	input             fz_ce,	// a CE_R or CE_F of either CPU on this edge
	input             fz_snd,	// the sound chips may stop (fz_ok of both, registered)
	input             fz_pbusy,	// the main port is serving an access
	input             fz_idle,	// the parts saved only while quiet are so (the disk side, the SDRAM, the tape): a save waits
	input             fz_disk,	// the disk side a load keeps is quiet (the FDC, the emulated drives, the tape): a load waits
	input             fz_pacc,	// the CPU is accessing the main port
	input      [63:0] roms,		// what tells the ROMs loaded from others (word 3): it does not change once the machine runs
	input             rec,		// Tape Record is On: no load (looked at up to the freeze)
	input             cfg_ok,	// the OSD settings that cross to rclk have crossed
	input      [23:0] fde_adr,	// the SDRAM address the FD emulator reads

	output reg        ss_hold = 0,
	output reg  [9:0] ss_adr,
	output reg [63:0] ss_wdata,
	output reg        ss_wr = 0,
	output reg        ss_wdef = 0,	// (a save has every word: never used)
	output reg        ss_replay = 0,
	output reg        ss_reload = 0,
	input      [63:0] ss_rdata_r,	// the parts on rclk (ORed)
	input      [63:0] ss_rdata_c,	// the parts on clk21m (ORed)
	input             ss_busy,
	input             ss_refuse,

	output reg        ss_mreq = 0,	// the ss port of the SDRAM: held until ss_mack
	output reg        ss_mwr,
	output reg [23:0] ss_madr,
	output     [15:0] ss_mwdat,
	input      [15:0] ss_mrdat,
	input             ss_mack,
	output reg        ms_req = 0,	// the memory port of the RAM wrappers (address ss_madr = {id, word}, data
	input      [15:0] ms_rdat,	// ss_mwdat, write ss_mwr): held until ms_ack, and the next request only
	input             ms_ack,	// once ms_ack has fallen (a wrapper on clk21m holds it four rclk)

	input             DDRAM_BUSY,
	output      [7:0] DDRAM_BURSTCNT,
	output reg [28:0] DDRAM_ADDR,
	input      [63:0] DDRAM_DOUT,
	input             DDRAM_DOUT_READY,
	output reg        DDRAM_RD = 0,
	output reg [63:0] DDRAM_DIN,
	output      [7:0] DDRAM_BE,
	output reg        DDRAM_WE = 0
);

assign DDRAM_BURSTCNT = 8'd1;
assign DDRAM_BE = 8'hFF;

localparam [15:0] MAGIC = 16'h5357, VER = 16'd4;	// (raised when the layout of a slot changes)
localparam [28:0] W_PC = 29'd4, W_PRES = 29'd16, W_WORDS = 29'd32, W_TBL = 29'd1056, W_CONT = 29'd2080;
// the table holds (W_CONT - W_TBL) / 2 = 512 entries: a larger NTBL is cut to that (its entries would go into the contents)
localparam [15:0] NTBLC = (NTBL > 16'd512) ? 16'd512 : NTBL;
localparam [9:0] NENT = 10'(NAREA + NMAREA);

// the words this build has
function automatic [1023:0] pres_f;
	input dummy;
	integer r, k;
	begin
		pres_f = 1024'd0;
		for (r = 0; r < NREG; r = r + 1)
			for (k = 0; k < RW[10*r +: 10]; k = k + 1) pres_f[RB[10*r +: 10] + k] = 1'b1;
	end
endfunction
localparam [1023:0] PRES = pres_f(1'b0);

// the end mark: right after the contents (every part from a new word, four 16-bit words a word)
function automatic [28:0] pend_f;
	input dummy;
	integer a;
	begin
		pend_f = W_CONT;
		for (a = 0; a < NAREA; a = a + 1) pend_f = pend_f + ((ALEN[24*a +: 24] + 29'd3) >> 2);
		for (a = 0; a < NMAREA; a = a + 1) pend_f = pend_f + ((MLEN[24*a +: 24] + 29'd3) >> 2);
	end
endfunction
localparam [28:0] W_END = pend_f(1'b0);
localparam [28:0] W_E = W_END + 29'd2;	// the words of a save
generate if (W_E > SLOTW) begin : save_larger_than_a_slot
	ss_ctl_save_does_not_fit_in_a_slot never();
end endgenerate

// CRC-32 (04C11DB7h) of 16 bits, bit 15 first (a 64-bit word in four rclk, from its top)
function automatic [31:0] crc16(input [31:0] c, input [15:0] d);
	integer i;
	begin
		crc16 = c;
		for (i = 15; i >= 0; i = i - 1) crc16 = {crc16[30:0], 1'b0} ^ ((crc16[31] ^ d[i]) ? 32'h04C11DB7 : 32'd0);
	end
endfunction

// the disk mark: per drive, in or not and (if in) 2DD/2HD, the media type and the density written
wire [7:0] dmark = {dk[1] ? {1'b1, dk[3], dk[7:6]} : 4'd0, dk[0] ? {1'b1, dk[2], dk[5:4]} : 4'd0};

// common beats: t21 turns on every clk21m edge, so t1 turns on the rclk edge after a common one
// (C+1), and ph is 3 for the clock that ends on the common edge C+4. (A path from clk21m to rclk of
// one rclk: the clocks are related.)
reg t21 = 0, t1 = 0, t2 = 0;
always @(posedge clk21) t21 <= ~t21;
reg [1:0] ph = 0;
always @(posedge clk) begin
	t1 <= t21; t2 <= t1;
	ph <= t1 != t2 ? 2'd2 : ph + 2'd1;
end
wire com = ph == 2'd3;	// this edge is a common one

localparam S_IDLE = 0, S_CK = 1, S_SCW = 3, S_FREEZE = 4, S_HZ = 5, S_STEP = 6,
           S_HW = 7, S_HWW = 8, S_EM = 9, S_EMW = 10, S_PR = 11, S_PRW = 12,
           S_WA = 16, S_WW = 17, S_WN = 18,				// a word read out
           S_PW = 19,									// the words a save has
           S_SEG = 20, S_TE = 21, S_TEW = 22, S_TE2 = 23, S_TEW2 = 24,	// the SDRAM parts
           S_MEM = 25, S_MACK = 26, S_MNEXT = 27,
           S_RD = 28, S_RDW = 29, S_WR = 30, S_FL = 31, S_DRN = 32, S_DRNW = 33,
           S_HRD = 35, S_HRDW = 36,
           S_VB = 39, S_VBW = 40, S_VL = 43, S_VLW = 44,	// the versions
           S_LP = 46, S_LD = 48, S_LDW = 49, S_LS = 50, S_LC = 51, S_LN = 52,	// the words written
           S_RP0 = 53, S_RP1 = 54, S_RP2 = 55,			// ss_replay, ss_reload
           S_TAIL = 56, S_CNT = 69, S_CNTW = 70,
           S_CNTWR = 71, S_RUN = 72, S_MACK2 = 76,
           S_FB0 = 77, S_FB1 = 78, S_FB2 = 79, S_FB3 = 80, S_FB4 = 81, S_FB5 = 82;	// FDEB
reg  [6:0] st = S_IDLE, ret, bret;
// the states that wait for the answer of a read
wire       wst = st == S_SCW || st == S_HWW || st == S_EMW || st == S_PRW || st == S_TEW || st == S_TEW2 || st == S_RDW ||
                 st == S_DRNW || st == S_HRDW || st == S_VBW || st == S_LDW || st == S_CNTW;
reg        save_d = 0, load_d = 0;
reg  [3:0] step;		// where a request is (S_STEP)
reg        load;
reg        rq_s = 0, rq_l = 0;	// a request seen (taken in S_IDLE)
reg  [28:0] sb = BASE;	// the slot of this request
// a slot is SLOTW words (a power of two) from a multiple of SLOTW: an address in it is {its top bits, an offset}
localparam OW = $clog2(SLOTW);
wire [28-OW:0] sbh = sb[28:OW];
generate if ((SLOTW & (SLOTW - 29'd1)) != 0 || (BASE & (SLOTW - 29'd1)) != 0) begin : slot_not_aligned
	ss_ctl_slot_must_be_an_aligned_power_of_two never();
end endgenerate
reg [15:0] itmr = 0;
reg  [1:0] rq_slot = 2'd0;	// the slot of the request, taken with its edge
reg  [1:0] rslot;
// the counts of saves: one for the core (from its load, 0 and FFFFFFFFh skipped), and for each slot the
// one this core last wrote into it. They are lost only when the core is loaded (not on a reset)
reg [31:0] gcnt = 0;
reg [31:0] ocnt [0:3];
reg  [3:0] oval = 0;
wire [31:0] gnext = gcnt >= 32'hFFFFFFFE ? 32'd1 : gcnt + 32'd1;
reg [31:0] smark;		// the mark of this save (a load: the mark in word 2)
reg [63:0] w0;			// word 0 when the request was taken
reg        mnt_d = 0;
wire       mnew = mnt && !mnt_d;
reg        mseen;		// a mount since the request was taken
reg        lhold = 0;	// a load copying: a reset is not taken until it has run on
assign     loading = lhold;
reg        rpend = 0;	// a reset came while lhold: it is given when lhold drops
reg        keeperr = 0;	// a reset this controller gives after a load that failed: err stays
reg  [7:0] rext = 0;	// the rclk it is given for (the machine's reset is a level: a short one could be missed);
						// also for a reset that unfreezes the machine, which stays frozen until rst_mach is up
wire       rtake = !lhold && (reset || rpend || rext != 0);	// a reset taken here and given to the machine
always @(posedge clk21) rst_mach <= rtake;
// the freeze
reg [26:0] ftmr;
reg        pb1, pb2;		// fz_pbusy on the last two common edges
reg  [6:0] fc = 0;		// rclk since the freeze, mod 76
reg        resume_cc;	// a load done: run on from the round position of the save
reg  [4:0] cc;			// clkcount at the freeze (a load: of the save)
reg  [7:0] ldm;			// a load: the disk mark of the save
reg  [7:0] sdm;			// a save: the disk mark at the freeze
reg        sbad;		// a load: word 3 is not that of the ROMs loaded
reg        dbad;		// a load: the disks in the drives are others than those of the save
reg [15:0] fdw;			// the word at fde_adr
reg  [1:0] fk;			// the word of FDEB's region
// the bounds
reg        rout = 0;	// a read of DDR3 not answered yet
reg [19:0] rtmr;		// rclk since it was given (or since the request it was for was dropped)
reg [11:0] drn;			// the reads of the header after a save
reg  [6:0] st_d;
reg [26:0] wtmr;		// rclk in this state (S_RP2, S_RUN)
// the words
localparam RN = $clog2(NREG + 1);
reg  [RN-1:0] r;	// the region
reg  [9:0] k;			// the word in it
wire [9:0] radr = RB[10*r +: 10] + k;
reg  [1:0] wc;			// common beats since the address
reg  [1:0] hw;			// the head word (2 + hw)
reg  [4:0] pwi;			// the word of the bits of the words a save has
reg        frel;		// a load that failed after the copy began: ss_reload instead of ss_replay, then the reset
reg        s2;			// a load's second stage: the R2 regions from the copy
reg  [4:0] si;			// the word of the copy
reg [63:0] shw [0:31];	// the copy of the R2 words (block RAM: written one rclk late, read registered)
reg [63:0] shr;
reg        shwe = 0;
reg  [4:0] shwa;
always @(posedge clk) begin
	if (shwe) shw[shwa] <= wb;	// (the clock after S_LDW took it: wb still holds the word)
	shr <= shw[si];
end
// the R2 words (but the version words) fit in the copy
function automatic integer nr2_f(input dummy);
	integer q;
	begin
		nr2_f = 0;
		for (q = 0; q < NREG; q = q + 1) if (R2[q]) nr2_f = nr2_f + RW[10*q +: 10] - 1;
	end
endfunction
generate if (nr2_f(1'b0) > 32) begin : r2_copy_too_small
	ss_ctl_r2_words_do_not_fit_in_the_copy never();
end endgenerate
// the SDRAM parts
reg  [1:0] mode;		// 0 save, 1 a load's check of the table, 2 a load's copy
reg  [1:0] area;
reg        mph;			// on the memory areas of the RAM wrappers
reg  [7:0] marea;
reg        curm;		// the part being copied is a memory area (ms_req, not ss_mreq)
reg        dph;			// past the areas
reg  [9:0] ni;			// the entry of the table (at most NTBLC, 512)
reg [10:0] nent;		// a load: the entries of the save (bit 10: more than 1023)
reg [63:0] ea, eb;		// the entry: {kind, index, track, length}, {address, where}
reg [OW:0] pw;			// a load's check of the table: where the part of the entry starts
reg [23:0] mleft;
reg        ovf;			// a word past the end of the slot (not written, or read as 0)
reg [OW:0] pp;			// the offset in the slot of the next write (a save) or read (a load) (bit OW: past its end)
reg [63:0] wb;			// the word being written (a save) or read (a load): a save shifts 16 bits in at the bottom, a load
						// takes them from the top (one register: a save and a load never use it at once)
// DDR3's answers leave the HPS's port about 1 ns behind this clock, so a register that takes them with no logic
// before it can miss its hold time when it is placed next to the port. So the registers below and the copy of the
// R2 words take theirs from wb (which has a multiplexer), one clock later.
reg  [1:0] cap = 0;		// wb holds: 1 word 0, 2 the head word before hw, 3 the CRCs of the end mark
reg [63:0] rcap;		// the parts' words, taken on every rclk (used only on the edge after the one a word is valid on)
always @(posedge clk) rcap <= ss_rdata_c | ss_rdata_r;
reg  [6:0] obn;		// a save: the bits shifted into wb; a load: the bits of wb used (64: none left)
assign ss_mwdat = wb[63:48];
// the CRCs: A the head words and the contents, R the words (a load: each pass); x the ones of the end mark
reg [31:0] crca, crcr, xa, xr;
reg  [1:0] cacc;		// this edge: 1 adds cdat to A, 2 to R
reg [63:0] cdat;
reg [63:0] cq;			// the word being added (16 bits an rclk, from the top)
reg  [2:0] cn = 0;		// its 16 bits left: a word is taken only when none are (cfree)
reg        cr;			// it goes to R (else A)
wire       cfree = cn == 3'd0;
reg        cclr;		// this edge: a request starts the CRCs again (a word of the last one left is dropped)

// the DDR3 request of this edge, put together in the states and given out once after them (one place
// for the address and the data, instead of one in each state)
localparam [3:0] D_ZERO = 1, D_EA = 3, D_EB = 4, D_WB = 5, D_HW = 6, D_EM = 7, D_HDR = 8, D_CRC = 9, D_CNT = 10;
reg        dwe, drd, ddin;	// a write, a read, DDRAM_DIN only (S_CNTW)
reg  [3:0] dsel;
reg [OW-1:0] doff;
function automatic [63:0] hval(input [1:0] i, input [31:0] m, input [4:0] c, input [7:0] dm, input [31:0] dg, input [63:0] st);
	case (i)
	2'd0:    hval = {dg, m};
	2'd1:    hval = st;
	2'd2:    hval = {27'd0, c, 8'd0, dm, 6'd0, NENT};
	default: hval = 64'd0;
	endcase
endfunction
function automatic [63:0] dval(input [3:0] sel);
	case (sel)
	D_EA:    dval = ea;
	D_EB:    dval = eb | {32'd0, 3'd0, 29'(pp)};
	D_WB:    dval = wb;
	D_HW:    dval = hval(hw, smark, cc, sdm, dsig, roms);
	D_EM:    dval = {MAGIC, VER, smark};
	D_CRC:   dval = {crcr, crca};
	D_HDR:   dval = {MAGIC, VER, 32'd0};
	D_CNT:   dval = {32'(W_E * 2 - 2), smark};
	default: dval = 64'd0;
	endcase
endfunction

task automatic tell(input [7:0] what);
	begin info <= what; info_req <= 1; itmr <= 16'hFFFF; end
endtask
// a load that has begun to change the machine fails: the RAM wrappers reload, then the machine is reset
task automatic lfail(input [7:0] what);
	begin tell(what); err <= 1; keeperr <= 1; frel <= 1; ret <= S_RUN; st <= S_RP0; end
endtask

always @(posedge clk) begin
	dwe = 0; drd = 0; ddin = 0; dsel = D_ZERO; doff = OW'(0); cacc = 2'd0; cdat = 64'd0; cclr = 0;
	shwe <= 0;
	cap <= 0;
	case (cap)
	2'd1: w0 <= wb;
	2'd2: if (hw == 2'd1) smark <= wb[31:0];
	      else if (hw == 2'd3) begin cc <= wb[36:32]; ldm <= wb[23:16]; nent <= {|wb[15:10], wb[9:0]}; end
	2'd3: begin xr <= wb[63:32]; xa <= wb[31:0]; end
	default: ;
	endcase
	save_d <= req_save; load_d <= req_load; mnt_d <= mnt;
	if (req_save && !save_d && !busy) begin rq_s <= 1; rq_slot <= slot; end
	if (req_load && !load_d && !busy) begin rq_l <= 1; rq_slot <= slot; end
	if (busy && mnew) mseen <= 1;
	if (itmr != 0) itmr <= itmr - 16'd1; else info_req <= 0;
	fc <= fc == 7'd75 ? 7'd0 : fc + 7'd1;
	if (com) begin pb2 <= pb1; pb1 <= fz_pbusy; end
	if (!DDRAM_BUSY) begin DDRAM_WE <= 0; DDRAM_RD <= 0; end
	if (lhold) begin if (reset) rpend <= 1; end
	else if (rpend) begin rpend <= 0; rext <= 8'hFF; end
	else if (rext != 0) begin rext <= rext - 8'd1; if (rext == 8'd1) keeperr <= 0; end
	else if (reset && ss_hold) rext <= 8'hFF;
	if (rtake) begin
		// (DDRAM_WE/RD are not dropped here: a request held while DDR3 is busy must stay until it is taken)
		// (the machine stays frozen until its reset is up: it must not step from a half loaded state.
		// busy drops first: a request in between is dropped here, as one during a reset is)
		st <= S_IDLE; if (rst_mach) ss_hold <= 0; busy <= 0; if (!keeperr) err <= 0; ss_mreq <= 0; ms_req <= 0; curm <= 0;
		ss_wr <= 0; ss_replay <= 0; ss_reload <= 0;
		rq_s <= 0; rq_l <= 0;
	end else begin case (st)
	S_IDLE: if (rq_s || rq_l) begin
		load <= rq_l; rq_s <= 0; rq_l <= 0; busy <= 1; err <= 0; keeperr <= 0; mseen <= mnew; frel <= 0;
		sb <= BASE + SLOTW * {27'd0, rq_slot}; rslot <= rq_slot;
		crca <= 32'hFFFFFFFF; crcr <= 32'hFFFFFFFF; cclr = 1;
		st <= S_CK;
	end
	// a request: refused with Tape Record On (a load; first, as a recording open is busy until it is Off), while
	// an image is being loaded or written back, with no disk in, and (from word 0) when Main is not one that
	// reads the slots in
	S_CK: if (load && rec) begin tell(INFO_REC); err <= 1; busy <= 0; st <= S_IDLE; end
	else if (dk[8]) begin tell(INFO_BUSY); err <= 1; busy <= 0; st <= S_IDLE; end
	else if (dk[1:0] == 2'd0) begin tell(INFO_NODISK); err <= 1; busy <= 0; st <= S_IDLE; end
	else if (!DDRAM_BUSY && !rout && !DDRAM_RD && !DDRAM_WE) begin
		drd = 1; doff = OW'(0); st <= S_SCW;
	end
	S_SCW: if (DDRAM_DOUT_READY) begin
		wb <= DDRAM_DOUT; cap <= 2'd1;
		if (DDRAM_DOUT[31:0] == 32'hFFFFFFFF || (oval[rslot] && DDRAM_DOUT[31:0] == ocnt[rslot])) begin ftmr <= 0; st <= S_FREEZE; end
		else begin tell(INFO_MAIN); err <= 1; busy <= 0; st <= S_IDLE; end
	end

	// the freeze: on a common edge, from the values before it
	S_FREEZE: begin
		ftmr <= ftmr + 27'd1;
		if (load && rec) begin
			tell(INFO_REC); err <= 1; busy <= 0; st <= S_IDLE;
		end else if (dk[8] || mseen) begin
			tell(dk[8] ? INFO_BUSY : INFO_MNT); err <= 1; busy <= 0; st <= S_IDLE;
		end else if (dk[1:0] == 2'd0) begin
			tell(INFO_NODISK); err <= 1; busy <= 0; st <= S_IDLE;
		end else if (com && ss_ok && sd_idle && rst_ok && cfg_ok && !fz_ce && !fz_pbusy && !pb1 && !pb2 &&
		    (load ? fz_disk && !fz_pacc : fz_idle && fz_bnd && fz_snd)) begin
			fc <= 7'd1; ovf <= 0; resume_cc <= 0; cc <= clkcount;
			sbad <= 0; dbad <= 0;
			ss_hold <= 1;
			step <= 0; st <= S_HZ;
		end else if (ftmr >= FZMAX) begin
			tell(INFO_BUSY); err <= 1; busy <= 0; st <= S_IDLE;
		end
	end
	// frozen: refused while an image is being loaded or written back, no disk is in or the disk side is not
	// quiet (a recording tape is busy, dk[8]; nothing of the slot or the machine changed), a save also while a sound chip's shadow is
	// not reliable. dk and fz_idle (fz_disk) are taken again here, from the frozen machine: the edge of the freeze
	// may start a transfer the value before it did not show.
	// A save clears the slot's header before it writes anything of it (written again at the end)
	S_HZ: begin
		if (dk[8]) begin
			tell(INFO_BUSY); err <= 1; st <= S_RUN;
		end else if (dk[1:0] == 2'd0) begin
			tell(INFO_NODISK); err <= 1; st <= S_RUN;
		end else if (load ? !fz_disk : !fz_idle) begin
			tell(INFO_BUSY); err <= 1; st <= S_RUN;
		end else if (load) st <= S_STEP;
		else if (ss_refuse) begin
			tell(INFO_SND); err <= 1; st <= S_RUN;
		end else if (!DDRAM_BUSY && !DDRAM_WE) begin
			dwe = 1; dsel = D_ZERO; doff = OW'(29'd1);
			gcnt <= gnext; smark <= gnext; sdm <= dmark; hw <= 0; st <= S_HW;
		end
	end

	// the steps of a save and of a load
	// (the CRCs read here have taken their last word)
	S_STEP: if (cfree) begin
		step <= step + 4'd1;
		if (!load) case (step)
		0: begin pwi <= 0; obn <= 0; st <= S_PW; end
		1: begin r <= 0; k <= 0; pp <= OW'(W_WORDS); ret <= S_STEP; st <= S_WA; end
		2: begin mode <= 0; area <= 0; mph <= 0; marea <= 0; dph <= 0; ni <= 0; obn <= 0; pp <= OW'(W_CONT); st <= S_SEG; end
		3: begin ret <= S_STEP; st <= S_FL; end
		4: begin ss_reload <= 0; ret <= S_STEP; st <= S_RP0; end
		5: if (ovf || pp != (OW+1)'(W_END)) begin tell(INFO_FAIL); err <= 1; st <= S_RUN; end
		   else begin hw <= 0; st <= S_TAIL; end
		default: st <= S_RUN;
		endcase
		else case (step)
		// a load: the header, the head words, the size and the end mark, the words a save has, the versions,
		// the table, before anything changes
		0: st <= S_HRD;
		1: begin pwi <= 0; st <= S_PR; end
		2: begin r <= 0; st <= S_VB; end
		3: begin mode <= 1; area <= 0; mph <= 0; marea <= 0; dph <= 0; ni <= 0; pw <= (OW+1)'(W_CONT); st <= S_SEG; end
		4: if ({1'b0, ni} != nent) begin tell(INFO_OLD); err <= 1; st <= S_RUN; end
		   else if (mseen || mnew) begin tell(INFO_MNT); err <= 1; st <= S_RUN; end
		   // (from here a reset waits until the load has run on)
		   else begin lhold <= 1; mode <= 2; area <= 0; mph <= 0; marea <= 0; dph <= 0; ni <= 0; obn <= 7'd64; pp <= OW'(W_CONT); st <= S_SEG; end
		5: if (crca != xa) lfail(INFO_FAIL);
		   else begin crcr <= 32'hFFFFFFFF; r <= 0; k <= 1; s2 <= 0; si <= 0; st <= S_LP; end
		6: if (crcr != xr) lfail(INFO_FAIL);
		   else begin crcr <= 32'hFFFFFFFF; r <= 0; k <= 1; si <= 0; st <= S_LP; end
		// the commit: a load that read outside its slot, or saw a mount while it copied, is reset with the R2
		// parts as they were; else they are written from the copy
		7: if (crcr != xr || ovf) lfail(INFO_FAIL);
		   else if (mseen || mnew) lfail(INFO_MNT);
		   else begin s2 <= 1; r <= 0; k <= 1; si <= 0; st <= S_LP; end
		8: begin r <= 0; k <= 1; si <= 0; st <= S_LP; end
		9: begin ret <= S_STEP; st <= FDB_N != 0 ? S_FB0 : S_RP0; end
		// (a mount from the commit on is passed on once the machine runs: ss_mnt holds it)
		10: begin resume_cc <= 1; st <= S_RUN; end
		default: st <= S_RUN;
		endcase
	end

	// the head words 2, 3, 4 into CRC A: a save before anything else (all of them are known at the freeze),
	// a load read from the slot (word 4: the round position, the disk mark and the entries of the table)
	S_HW: if (!load) begin
		if (cfree) begin
			cacc = 2'd1; cdat = hval(hw, smark, cc, sdm, dsig, roms);
			hw <= hw + 2'd1; if (hw == 2'd2) st <= S_STEP;
		end
	end else if (cfree && !DDRAM_BUSY && !rout && !DDRAM_RD) begin
		drd = 1; doff = OW'(29'd2 + {27'd0, hw}); st <= S_HWW;
	end
	S_HWW: if (DDRAM_DOUT_READY) begin
		cacc = 2'd1; cdat = DDRAM_DOUT; wb <= DDRAM_DOUT; cap <= 2'd2;
		if (hw == 2'd0) dbad <= DDRAM_DOUT[63:32] != dsig;
		if (hw == 2'd1 && DDRAM_DOUT != roms) sbad <= 1;
		hw <= hw + 2'd1;
		st <= hw == 2'd2 ? S_EM : S_HW;
	end
	// a load: the disk mark, the round position (one where ss_ok may be 1), the size in word 0 (in 32-bit
	// words less 2: the save and its end mark in it, not larger than a slot), then the end mark (the mark of
	// word 2, and the CRCs)
	S_EM: if (cap != 2'd0) begin end	// (head word 4 is on its way from wb)
	else if (hw == 2'd3) begin
		if (ldm != dmark || dbad) begin tell(INFO_DISK); err <= 1; st <= S_RUN; end
		else if (sbad) begin tell(INFO_ROM); err <= 1; st <= S_RUN; end
		else if (!(cc <= 5'd4 || (cc >= 5'd7 && cc <= 5'd9)) || {1'b0, w0[63:32]} + 33'd2 < 33'(W_E * 2) || {1'b0, w0[63:32]} + 33'd2 > 33'(SLOTW * 2)) begin
			tell(INFO_FAIL); err <= 1; st <= S_RUN;
		end else hw <= 0;
	end else if (!DDRAM_BUSY && !rout && !DDRAM_RD) begin
		drd = 1; doff = OW'(W_END + {28'd0, hw[0]}); st <= S_EMW;
	end
	S_EMW: if (DDRAM_DOUT_READY) begin
		if (hw == 2'd0) begin
			if (DDRAM_DOUT != {MAGIC, VER, smark}) begin tell(INFO_FAIL); err <= 1; st <= S_RUN; end
			else begin hw <= 2'd1; st <= S_EM; end
		end else begin wb <= DDRAM_DOUT; cap <= 2'd3; st <= S_STEP; end
	end
	// a load: the words a save has are this build's
	S_PR: if (pwi == 5'd16) st <= S_STEP;
	else if (!DDRAM_BUSY && !rout && !DDRAM_RD) begin
		drd = 1; doff = OW'(W_PRES + {25'd0, pwi[3:0]}); st <= S_PRW;
	end
	S_PRW: if (DDRAM_DOUT_READY) begin
		if (DDRAM_DOUT != PRES[64*pwi[3:0] +: 64]) begin tell(INFO_OLD); err <= 1; st <= S_RUN; end
		else begin pwi <= pwi + 5'd1; st <= S_PR; end
	end

	// a save: a word out: its address on a common edge, its value from the third common edge after it
	S_WA: if (r == NREG) st <= ret;
	else if (k == RW[10*r +: 10]) begin r <= r + 1'b1; k <= 0; end
	else if (com) begin ss_adr <= radr; wc <= 0; st <= S_WW; end
	S_WW: if (com) begin
		wc <= wc + 2'd1;
		if (wc == 2'd2) begin
			wb <= rcap; pp <= OW'(W_WORDS + {19'd0, radr});
			// (CRC R: the words but the version words, in the order a load writes them)
			if (k != 0) begin cacc = 2'd2; cdat = rcap; end
			bret <= S_WN; st <= S_WR;
		end
	end
	S_WN: begin k <= k + 10'd1; st <= S_WA; end
	// the words a save has (16 words, bit i of word j: the word 64j + i)
	// (each word put together 16 bits at a time from its top, as the SDRAM parts are)
	S_PW: if (pwi == 5'd16) st <= S_STEP;
	else if (obn[6]) begin pp <= OW'(W_PRES + {25'd0, pwi[3:0]}); pwi <= pwi + 5'd1; bret <= S_PW; st <= S_WR; end
	else begin wb <= {wb[47:0], PRES[{pwi[3:0], ~obn[5:4], 4'd0} +: 16]}; obn <= obn + 7'd16; end

	// the SDRAM parts: the next one (mode 0 a save, 1 a load's check of the table, 2 a load's copy)
	S_SEG: begin
		if (!dph && !mph) begin
			ea <= {8'd1, 6'd0, area, 16'd0, 8'd0, ALEN[24*area +: 24]};
			eb <= {8'd0, ABASE[24*area +: 24], 32'd0};
			ss_madr <= ABASE[24*area +: 24]; mleft <= ALEN[24*area +: 24]; curm <= 0;
			if (area == NAREA - 1) begin if (NMAREA > 0) mph <= 1; else dph <= 1; end
			else area <= area + 2'd1;
			st <= S_TE;
		end else if (mph) begin
			// a memory area of a RAM wrapper: {3, version, id, length}
			ea <= {8'd3, MVER[8*marea +: 8], MID[8*marea +: 8], 16'd0, MLEN[24*marea +: 24]};
			eb <= 64'd0;
			ss_madr <= {MID[8*marea +: 8], 16'd0}; mleft <= MLEN[24*marea +: 24]; curm <= 1;
			if (marea == NMAREA - 1) begin mph <= 0; dph <= 1; end else marea <= marea + 8'd1;
			st <= S_TE;
		end else st <= S_STEP;
	end
	// its entry: a save writes it (after the last word of the part before, so the part starts from a new
	// word); a load checks it, where the part is too (another layout of the areas: refused before anything changes)
	S_TE: if (mode == 2) begin ni <= ni + 1'b1; obn <= 7'd64; st <= S_MEM; end
	else if (mode == 0 && obn != 0) begin ret <= S_TE; st <= S_FL; end
	// (the table has room for NTBLC entries)
	else if (ni == NTBLC) begin
		// a save puts the borrowed ports of the RAM wrappers back first (ss_reload), as at its end
		tell(mode == 1 ? INFO_OLD : INFO_FAIL); err <= 1; ret <= S_RUN;
		st <= mode == 1 ? S_RUN : S_RP0;
	end
	else if (mode == 0) begin
		if (!DDRAM_BUSY && !DDRAM_WE) begin
			dwe = 1; dsel = D_EA; doff = OW'(W_TBL + {18'd0, ni, 1'b0});
			st <= S_TE2;
		end
	end else if (!DDRAM_BUSY && !rout && !DDRAM_RD && !DDRAM_WE) begin
		drd = 1; doff = OW'(W_TBL + {18'd0, ni, 1'b0}); st <= S_TEW;
	end
	S_TEW: if (DDRAM_DOUT_READY) begin
		if (DDRAM_DOUT != ea) begin tell(INFO_OLD); err <= 1; st <= S_RUN; end
		else st <= S_TE2;
	end
	S_TE2: if (mode == 0) begin
		if (!DDRAM_BUSY && !DDRAM_WE) begin
			dwe = 1; dsel = D_EB; doff = OW'(W_TBL + {18'd0, ni, 1'b1});
			ni <= ni + 1'b1; st <= S_MEM;
		end
	end else if (!DDRAM_BUSY && !rout && !DDRAM_RD && !DDRAM_WE) begin
		drd = 1; doff = OW'(W_TBL + {18'd0, ni, 1'b1}); st <= S_TEW2;
	end
	S_TEW2: if (DDRAM_DOUT_READY) begin
		if (DDRAM_DOUT != (eb | {32'd0, 3'd0, 29'(pw)})) begin tell(INFO_OLD); err <= 1; st <= S_RUN; end
		else begin ni <= ni + 1'b1; pw <= pw + (OW+1)'((mleft + 24'd3) >> 2); st <= S_SEG; end
	end
	// a part, a 16-bit word at a time through the ss port of the SDRAM
	S_MEM: if (mode == 2 && obn == 7'd64) begin bret <= S_MEM; st <= S_RD; end
	else if (mode == 0 && obn == 7'd64) begin bret <= S_MEM; st <= S_WR; end
	else begin if (curm) ms_req <= 1; else ss_mreq <= 1; ss_mwr <= mode == 2; st <= S_MACK; end
	S_MACK: if (curm ? ms_ack : ss_mack) begin
		ss_mreq <= 0; ms_req <= 0;
		wb <= {wb[47:0], mode == 2 ? 16'd0 : curm ? ms_rdat : ss_mrdat};
		obn <= obn + 7'd16;
		st <= curm ? S_MACK2 : S_MNEXT;
	end
	S_MACK2: if (!ms_ack) st <= S_MNEXT;	// a wrapper's acknowledge has fallen
	S_MNEXT: begin
		ss_madr <= ss_madr + 24'd1; mleft <= mleft - 24'd1;
		st <= mleft == 24'd1 ? S_SEG : S_MEM;
	end

	// DDR3: a word read (not outside the slot), a word written (not past its end: the next slot's word
	// 0 is there), the last bits written from bit 63 down. The contents go into CRC A
	S_RD: if (pp[OW]) begin
		ovf <= 1; wb <= 64'd0; obn <= 0; st <= bret;
	end else if (cfree && !DDRAM_BUSY && !rout && !DDRAM_RD) begin
		drd = 1; doff = pp[OW-1:0]; pp <= pp + 1'b1; st <= S_RDW;
	end
	S_RDW: if (DDRAM_DOUT_READY) begin
		cacc = 2'd1; cdat = DDRAM_DOUT;
		wb <= DDRAM_DOUT; obn <= 0; st <= bret;
	end
	S_WR: if (pp[OW]) begin
		ovf <= 1; obn <= 0; st <= bret;
	end else if (cfree && !DDRAM_BUSY && !DDRAM_WE) begin
		if (bret != S_WN && bret != S_PW) begin cacc = 2'd1; cdat = wb; end
		dwe = 1; dsel = D_WB; doff = pp[OW-1:0]; pp <= pp + 1'b1; obn <= 0; st <= bret;
	end
	S_FL: if (obn == 0) st <= ret;
	// (obn is 16, 32, 48 or 64 here: it is only ever 0, 64 or stepped by 16): 16 bits at a time up to 64
	else if (obn[6]) begin bret <= ret; st <= S_WR; end
	else begin wb <= {wb[47:0], 16'd0}; obn <= obn + 7'd16; end
	// DDR3 may answer a read with what was there before a write still on its way: the writes arrive in
	// order, so once the last one reads back as written, all have
	S_DRN: if (drn == DRNMAX) begin tell(INFO_FAIL); err <= 1; st <= S_RUN; end
	else if (!DDRAM_BUSY && !rout && !DDRAM_RD && !DDRAM_WE) begin
		drd = 1; doff = OW'(29'd1); drn <= drn + 12'd1; st <= S_DRNW;
	end
	S_DRNW: if (DDRAM_DOUT_READY) st <= DDRAM_DOUT == {MAGIC, VER, 32'd0} ? S_CNT : S_DRN;	// (the header: S_DRN follows only S_TAIL)

	// a load: the header
	S_HRD: if (!DDRAM_BUSY && !rout && !DDRAM_RD) begin
		drd = 1; doff = OW'(29'd1); st <= S_HRDW;
	end
	S_HRDW: if (DDRAM_DOUT_READY) begin
		if (DDRAM_DOUT != {MAGIC, VER, 32'd0}) begin tell(DDRAM_DOUT[63:48] == MAGIC && DDRAM_DOUT[47:32] != VER ? INFO_OLD : INFO_FAIL); err <= 1; st <= S_RUN; end
		else begin hw <= 0; st <= S_HW; end
	end

	// a load: the version of each region (the word at its base) is this build's
	S_VB: if (r == NREG) st <= S_STEP;
	else if (!DDRAM_BUSY && !rout && !DDRAM_RD) begin
		drd = 1; doff = OW'(W_WORDS + {19'd0, RB[10*r +: 10]}); st <= S_VBW;
	end
	S_VBW: if (DDRAM_DOUT_READY) begin wb <= DDRAM_DOUT; k <= 0; st <= S_VL; end	// (wb holds the saved version word: a load writes nothing)
	// (the live version word, read off the bus as a save reads it)
	S_VL: if (com) begin ss_adr <= radr; wc <= 0; st <= S_VLW; end
	S_VLW: if (com) begin
		wc <= wc + 2'd1;
		if (wc == 2'd2) begin
			if (rcap != wb) begin tell(INFO_OLD); err <= 1; st <= S_RUN; end
			else begin r <= r + 1'b1; st <= S_VB; end
		end
	end

	// a load: every word but the version words, ss_wr with the saved value, for a common beat each
	// (CRC R of the pass). The R2 words go into the copy on the passes, and are written from it in the second stage
	S_LP: if (r == NREG) st <= S_STEP;
	else if (k == RW[10*r +: 10] || (s2 && !R2[r])) begin r <= r + 1'b1; k <= 1; end
	else st <= S_LD;
	S_LD: if (s2) begin wb <= shr; st <= S_LS; end
	else if (cfree && !DDRAM_BUSY && !rout && !DDRAM_RD) begin
		drd = 1; doff = OW'(W_WORDS + {19'd0, radr}); st <= S_LDW;
	end
	S_LDW: if (DDRAM_DOUT_READY) begin
		cacc = 2'd2; cdat = DDRAM_DOUT; wb <= DDRAM_DOUT;
		if (R2[r]) begin shwe <= 1; shwa <= si; st <= S_LN; end
		else st <= S_LS;
	end
	S_LS: if (com) begin
		ss_adr <= radr; ss_wdata <= wb; ss_wr <= 1;
		st <= S_LC;
	end
	S_LC: if (com) begin ss_wr <= 0; st <= S_LN; end
	S_LN: begin k <= k + 10'd1; if (R2[r]) si <= si + 5'd1; st <= S_LP; end

	// a load: FDEB gets the word at the address the FD emulator reads now
	S_FB0: begin ss_madr <= fde_adr; ss_mwr <= 0; ss_mreq <= 1; st <= S_FB1; end
	S_FB1: if (ss_mack) begin ss_mreq <= 0; fdw <= ss_mrdat; fk <= 2'd1; st <= S_FB2; end
	S_FB2: if (com) begin ss_adr <= FDB_B + {8'd0, fk}; wc <= 0; st <= S_FB3; end
	S_FB3: if (com) begin
		wc <= wc + 2'd1;
		if (wc == 2'd2) begin
			wb <= rcap;
			if (fk == FDB_K) begin wb[FDB_RD +: 16] <= fdw; wb[FDB_AD +: 24] <= fde_adr; end
			st <= S_FB4;
		end
	end
	S_FB4: if (com) begin ss_wdata <= wb; ss_wr <= 1; st <= S_FB5; end
	S_FB5: if (com) begin
		ss_wr <= 0;
		if (fk == FDB_N) st <= S_RP0; else begin fk <= fk + 2'd1; st <= S_FB2; end
	end

	// ss_replay (a load) or ss_reload (a save, or a load that failed after it began to copy) for a common
	// beat, then ss_busy from the second common edge after it until it drops
	S_RP0: if (com) begin if (load && !frel) ss_replay <= 1; else ss_reload <= 1; st <= S_RP1; end
	S_RP1: if (com) begin ss_replay <= 0; ss_reload <= 0; st <= S_RP2; end
	S_RP2: if (com && !ss_busy) begin
		st <= ret;
		if (frel) begin lhold <= 0; rpend <= 1; end	// (then the reset, with the machine still frozen)
	end else if (wtmr >= FZMAX) begin
		tell(INFO_FAIL); err <= 1; keeperr <= 1; lhold <= 0; rpend <= 1; st <= S_RUN;
	end

	// a save: the head words, the end mark, the header (read back: every write before it has arrived)
	S_TAIL: if (!DDRAM_BUSY && !DDRAM_WE) begin
		dwe = 1;
		if (hw != 2'd3) begin dsel = D_HW; doff = OW'(29'd2 + {27'd0, hw}); hw <= hw + 2'd1; end
		else if (pp != (OW+1)'(W_E)) begin dsel = pp == (OW+1)'(W_END) ? D_EM : D_CRC; doff = pp[OW-1:0]; pp <= pp + 1'b1; end
		else begin dsel = D_HDR; doff = OW'(29'd1); drn <= 0; st <= S_DRN; end
	end
	// a save: word 0 last (Main writes the slot out when its count changes): read again first, and not
	// written when it is not what it was when the request was taken, or a mount came (this edge too)
	S_CNT: if (!DDRAM_BUSY && !rout && !DDRAM_WE && !DDRAM_RD) begin
		drd = 1; doff = OW'(0); st <= S_CNTW;
	end
	S_CNTW: if (DDRAM_DOUT_READY) begin
		if (DDRAM_DOUT != w0) begin tell(INFO_MNT); err <= 1; st <= S_RUN; end
		else begin ddin = 1; dsel = D_CNT; st <= S_CNTWR; end
	end
	S_CNTWR: if (mseen || mnew) begin tell(INFO_MNT); err <= 1; st <= S_RUN; end
	else if (!DDRAM_BUSY && !DDRAM_WE) begin
		DDRAM_WE <= 1; DDRAM_ADDR <= {sbh, OW'(0)};	// (DDRAM_DIN from S_CNTW)
		ocnt[rslot] <= smark; oval[rslot] <= 1; st <= S_RUN;
	end
	// run on: where the machine was frozen (a multiple of 76 rclk: 19 for the round, 4 for the beats),
	// or after a load at the round position of the save, on a common edge
	// (a reset that came while lhold: not run on, the reset is given while it is still frozen)
	S_RUN: if (rpend) lhold <= 0;
	else if (ss_ok && (resume_cc ? com && clkcount == cc : fc == 0)) begin
		ss_hold <= 0; busy <= 0; lhold <= 0; st <= S_IDLE;
	end else if (wtmr >= FZMAX) begin
		tell(INFO_FAIL); err <= 1; keeperr <= 1; rpend <= 1;
	end
	default: st <= S_IDLE;
	endcase
	// a read not answered in RDMAX: the request refused (a load that has begun to copy: the machine reset)
	if (rout && rtmr >= RDMAX && wst) begin
		tell(INFO_FAIL); err <= 1;
		if (!ss_hold) begin busy <= 0; st <= S_IDLE; end
		else if (lhold) lfail(INFO_FAIL);
		else st <= S_RUN;
	end
	end
	// (its answer may still come: the next read waits for it, or RDMAX more)
	st_d <= st; wtmr <= st != st_d ? 27'd0 : wtmr + 27'd1;
	if (drd) begin rout <= 1; rtmr <= 0; end
	else if (DDRAM_DOUT_READY) rout <= 0;
	else if (rout && rtmr >= RDMAX) begin if (wst && !rtake) rtmr <= 0; else rout <= 0; end
	else if (rout) rtmr <= rtmr + 20'd1;
	if (cclr) cn <= 3'd0;
	else if (cacc != 2'd0) begin cq <= cdat; cn <= 3'd4; cr <= cacc[1]; end
	else if (!cfree) begin
		if (cr) crcr <= crc16(crcr, cq[63:48]); else crca <= crc16(crca, cq[63:48]);
		cq <= {cq[47:0], 16'd0}; cn <= cn - 3'd1;
	end
	if (dwe || ddin) DDRAM_DIN <= dval(dsel);
	if (dwe) DDRAM_WE <= 1;
	if (drd) DDRAM_RD <= 1;
	if (dwe || drd) DDRAM_ADDR <= {sbh, doff};
end

endmodule
