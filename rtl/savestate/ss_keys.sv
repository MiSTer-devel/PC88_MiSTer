// Copyright (C) 2026 Yoshiaki Okuyama
// SPDX-License-Identifier: GPL-2.0-or-later
//
// The keys of the save states, as in the other cores: Alt+F1..F4 saves to slot 1..4, F1..F4 loads from it,
// and the slot of the OSD follows the key (osd_slot, slot_set: hps_io status_in/status_set). The keys reach
// the machine as well (F1..F4 are its f.1..f.4), so a request is held until the keys of it are up and the
// keyboard has been quiet for 2^QUIET clocks (about 55 ms): the machine is not frozen with a key half sent
// to it, and not saved with the keys of the request down (a load would bring them back down, and no break
// would come for them). Main sends the repeats of a held key too (PS2WE): a make of a key already down is
// not a press. The last press before the request goes stands. No key event for 2^(QUIET+5) clocks (about 1.8
// s) while an F key is down means its break or repeats are kept back (Main does while the OSD is open): the
// request waiting is dropped, and the key is taken as up but not pressed again until its break comes (a
// repeat after the OSD closes is not a press). An Alt down that long drops it too, and is not known to be up
// or down: the F keys ask for nothing until that Alt is pressed, repeated or released (not to load for a
// save, or save for a load). The request's slot stands as long as the request: ss_ctl takes both on its
// rising edge. While ss_ctl is busy a key does nothing (a slot written back to the OSD then would bring back
// the settings a load sets). A request waits while defer is up (the reset, or the machine's reset that
// ss_ctl gives after a load or stretches, in which ss_ctl does not take requests, or a request of the OSD,
// whose bit would hide its rising edge).
// With enable low (the OSD's Savestate keys: Off, the default) the keys do nothing: F1..F4 are the
// machine's only, and a request standing is dropped.
module ss_keys #(parameter QUIET = 20, parameter HOLD = 16)
(
	input            clk,
	input     [10:0] ps2_key,
	input      [1:0] status_slot,	// the slot of the OSD
	input            busy,			// ss_ctl (another clock)
	input            defer,			// no request sent while up
	input            enable,		// the keys used at all
	output     [1:0] slot,			// the slot of a request: the key's while it is up
	output reg [1:0] osd_slot = 0,	// the OSD's, or the last key's
	output reg       slot_set = 0,	// a key changed the slot: osd_slot written back to the OSD
	output reg       req_save = 0,	// held for 2^HOLD clocks (ss_ctl takes the rising edge on its clock)
	output reg       req_load = 0
);

reg        old_t = 0;
reg  [1:0] old_st = 0;
reg  [1:0] bsy = 0;
reg        lalt = 0, ralt = 0;
reg  [3:0] fdown = 0;
reg  [3:0] flost = 0;		// taken as up after the long quiet, no press until its break
reg  [1:0] alost = 0;		// the same for an Alt (right, left): until its next event no F key asks for anything
reg        pend = 0, pload = 0;
reg  [1:0] kslot = 0;
reg [QUIET+4:0] q = 0;
reg [HOLD-1:0] hold = 0;

assign slot = (req_save | req_load) ? kslot : osd_slot;

wire pressed = ps2_key[9];
wire ev = old_t != ps2_key[10];

always @(posedge clk) begin
	slot_set <= 0;
	old_t <= ps2_key[10];
	old_st <= status_slot;
	bsy <= {bsy[0], busy};
	if (old_st != status_slot) osd_slot <= status_slot;

	if (ev) begin
		q <= 0;
		if (ps2_key[7:0] == 8'h11) begin
			if (ps2_key[8]) ralt <= pressed; else lalt <= pressed;
			alost[ps2_key[8]] <= 0;
		end else if (!ps2_key[8]) begin
			case (ps2_key[7:0])
				8'h05: fkey(2'd0);	// F1
				8'h06: fkey(2'd1);	// F2
				8'h04: fkey(2'd2);	// F3
				8'h0C: fkey(2'd3);	// F4
				default: ;
			endcase
		end
	end else if (!(&q)) q <= q + 1'd1;

	if (hold != 0) hold <= hold - 1'd1;
	else begin req_save <= 0; req_load <= 0; end

	if (!enable) pend <= 0;

	if (!ev && &q[QUIET-1:0]) begin
		if (pend && enable && !fdown && !lalt && !ralt && hold == 0 && !bsy[1] && !defer) begin
			pend <= 0;
			if (pload) req_load <= 1; else req_save <= 1;
			hold <= {HOLD{1'b1}};
		end
		if (&q) begin
			if (|fdown || lalt || ralt) pend <= 0;
			flost <= flost | fdown;
			fdown <= 0;
			alost <= alost | {ralt, lalt};
		end
	end
end

task fkey(input [1:0] n);
	begin
		fdown[n] <= pressed;
		if (!pressed) flost[n] <= 0;
		if (pressed && enable && !fdown[n] && !flost[n] && alost == 0 && !bsy[1] && hold == 0) begin
			pend <= 1;
			pload <= !(lalt || ralt);
			kslot <= n;
			osd_slot <= n;
			slot_set <= 1;
		end
	end
endtask

endmodule
