// Copyright (C) 2026 Yoshiaki Okuyama
// SPDX-License-Identifier: GPL-2.0-or-later
//
// Mount notices held over a freeze. While the
// machine is frozen its receivers of img_mounted do not move (diskemu_mister's lmount, the tape's
// cmt_mnt_d), and a notice is short: one that comes then would be lost. Here a notice that comes while
// frozen, for the tape also in a reset of the machine (ok low: it takes no notice then; the disk emulator runs on
// and takes it at once), or while one is still being given
// is kept with its size and read-only bit, and given to the receivers once the machine runs (and, for
// the tape, ok is up), one at a time, each after a clock of 0 (the receivers take a rising edge).
// A notice is passed on for one clock only, and its bit not again until it falls (no second rising
// edge from it after a freeze or a reset, whose zeros the receivers may see). The size is kept as
// its low 32 bits and whether any bit above is set (a disk or tape image is never 4 GB).
// held: notices of the disk drives held, not given yet: no write-back of an image may start then (the
// drive may get a new image, whose file Main has opened already).
// Channels: 0 and 1 the disk drives (img_mounted 0, 1), 2 the tape (img_mounted 4).
module ss_mnt (
	input             clk,
	input             hold,		// the machine frozen
	input             ok,		// the tape takes notices (the machine is not in a reset)
	input       [2:0] mnt_in,
	input      [63:0] size_in,
	input             ro_in,
	output reg  [2:0] mnt_out,
	output reg [63:0] size_out,
	output reg        ro_out,
	output      [1:0] held
);

reg  [2:0] mnt_d = 0;
reg  [2:0] pend = 0;
reg  [2:0] mask = 0;	// a notice passed on or kept: its bit not passed on until it falls
reg [32:0] sz [0:2];
reg  [2:0] ro = 0;
reg  [2:0] pulse = 0;	// a notice being given (one clock)
reg        aft = 0;		// the clock of 0 after it or a freeze (a receiver may hold a 1 from before)
reg        aftr = 0;	// the same for the tape after a reset
assign held = pend[1:0] | pulse[1:0];

wire [2:0] rise = mnt_in & ~mnt_d;
wire [2:0] can = {ok && !aftr, 2'b11};	// the channels that take a notice now
wire       kd = hold || (pend & can) != 0 || pulse != 0 || aft;
wire [2:0] keep = {kd || !can[2], kd, kd};
// the next notice to give
wire [1:0] nx = pend[0] ? 2'd0 : pend[1] ? 2'd1 : 2'd2;

integer i;
always @(posedge clk) begin
	mnt_d <= mnt_in;
	for (i = 0; i < 3; i = i + 1) if (!mnt_in[i]) mask[i] <= 0; else if (!keep[i]) mask[i] <= 1;
	pulse <= 0; aft <= pulse != 0 || hold; aftr <= !ok;
	// (after a freeze or a notice given, aft keeps a clock of 0 first, after a reset aftr for the tape; a new one of the channel on this
	// clock: given later)
	if ((pend & can) != 0 && !hold && !aft && !rise[nx]) begin pulse[nx] <= 1; pend[nx] <= 0; end
	// a notice given on a clock the machine froze on (or the tape's, in a reset) was not taken: again
	for (i = 0; i < 3; i = i + 1) if (pulse[i] && (hold || (i == 2 && !ok))) pend[i] <= 1;
	for (i = 0; i < 3; i = i + 1) if (rise[i] && keep[i]) begin
		pend[i] <= 1; mask[i] <= 1; ro[i] <= ro_in;
		sz[i] <= {|size_in[63:32], size_in[31:0]};
	end
end

always @* begin
	mnt_out = pulse | (mnt_in & ~mask & ~keep);
	size_out = size_in; ro_out = ro_in;
	for (i = 0; i < 3; i = i + 1) if (pulse[i]) begin size_out = {31'd0, sz[i]}; ro_out = ro[i]; end
end

endmodule
