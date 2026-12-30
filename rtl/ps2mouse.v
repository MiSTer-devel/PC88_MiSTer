// Outputs input signals from a PS/2 mouse in the MSX mouse protocol
// Besed on ps2mouse module in MiSTer MSX core
module ps2mouse
(
	input            clk,	// 20MHz
	input            reset,

	input            strobe,
	output reg [5:0] data,

	input     [24:0] ps2_mouse,

	// Save and restore: while HOLD is 1 every register keeps its value; REG is, from bit 0,
	// old_strobe, state, timer, mx, my, dx, dy, old_stb, and data with its button bits
	// [5:4] inverted (so all zero is buttons up); DIRSet loads DIR back. REL (one clock,
	// while held, at the end of a load) lets the buttons go, drops the moves not yet taken
	// for sending (dx, dy) and skips the last event of ps2_mouse, from before or during the load.
	// It comes after the last DIRSet, which wins over it. reset is not taken while held.
	input            HOLD,
	input            REL,
	output    [65:0] REG,
	input            DIRSet,
	input     [65:0] DIR
);

wire [11:0] mdx = {{4{ps2_mouse[4]}},ps2_mouse[15:8]};
wire [11:0] mdy = {{4{ps2_mouse[5]}},ps2_mouse[23:16]};

reg  [6:0] old_strobe;
reg  [2:0] state = 0;
reg  [8:0] timer = 0;	// 20MHz / 512 = 25.6us
reg  [7:0] mx;
reg  [7:0] my;
reg [11:0] dx;
reg [11:0] dy;
reg        old_stb;

// dx[11:9] and dy[11:9] are read by nothing but their own sums (only [8:1] and [8:5] go out), so they
// are not saved: REG shows them as 0
assign REG = {data ^ 6'b110000, old_stb, 3'b000, dy[8:0], 3'b000, dx[8:0], my, mx, timer, state, old_strobe};

always @(posedge clk) begin
	if(DIRSet) begin
		old_strobe	<= DIR[6:0];
		state	<= DIR[9:7];
		timer	<= DIR[18:10];
		mx		<= DIR[26:19];
		my		<= DIR[34:27];
		dx		<= DIR[46:35];
		dy		<= DIR[58:47];
		old_stb	<= DIR[59];
		data	<= DIR[65:60] ^ 6'b110000;
	end
	else if(REL) begin
		data[5:4]	<= 2'b11;
		dx		<= 0;
		dy		<= 0;
		old_stb	<= ps2_mouse[24];
	end
	else if(~HOLD) begin
	old_stb <= ps2_mouse[24];

	if(reset) begin
		dx     	<= 0;
		dy     	<= 0;
		data   	<= 'b110000;
		state  	<= 0;
		old_strobe	<= 7'b0000000;
		timer	<= 0;
	end
	else begin
		timer <= timer + 1'b1;
		if(old_stb ^ ps2_mouse[24]) begin
			data[5:4] <= ~ps2_mouse[1:0];
			dx <= dx - mdx;
			dy <= dy + mdy;
		end

		// sampling strobe every 25.6us
		if (&timer) begin
			old_strobe[6:1] <= old_strobe[5:0];
			old_strobe[0] 	<= strobe;

			if ({old_strobe,strobe} == 8'h0) begin
				// reset: hold L over 200us 
				state <= 0;
			end else begin
				case(state)
				0: if(~old_strobe[1] && old_strobe[0] && strobe) begin
					// first strobe: hold H over 50us
						state <= state + 1'd1;
						mx    <= dx[8:1];
						my    <= dy[8:1];
						dx    <= 0;
						dy    <= 0;
						data[3:0] <= dx[8:5];
					end

				1: if(old_strobe[0] && ~strobe) begin
						state <= state + 1'd1;
						data[3:0] <= mx[3:0];
					end

				2: if(~old_strobe[0] && strobe) begin
						state <= state + 1'd1;
						data[3:0] <= my[7:4];
					end

				3: if(old_strobe[0] && ~strobe) begin
						state <= state + 1'd1;
						data[3:0] <= my[3:0];
					end

				4: if(~old_strobe[0] && strobe) begin
						state <= 0;
						data[3:0] <= 0;
					end
				endcase
			end
		end
	end
	end
end

endmodule
