// Copyright (C) 2026 Yoshiaki Okuyama
// SPDX-License-Identifier: GPL-2.0-or-later
//
// The save-state words of the machine for ss_ctl: the same table as ss_index_pkg.vhd
// (the two must agree). Region r: base SS_RB[r], SS_RW[r] words, on clock
// SS_RC[r] (0 rclk, 1 clk21m).

localparam SS_NREG = 35;
localparam [SS_NREG*10-1:0] SS_RB = {10'd608, 10'd504, 10'd472, 10'd464, 10'd460, 10'd456, 10'd452, 10'd448, 10'd444, 10'd440, 10'd432, 10'd424, 10'd420, 10'd416, 10'd412, 10'd404, 10'd400, 10'd396, 10'd392, 10'd388, 10'd384, 10'd380, 10'd376, 10'd352, 10'd344, 10'd336, 10'd320, 10'd192, 10'd64, 10'd48, 10'd44, 10'd40, 10'd32, 10'd24, 10'd16};
localparam [SS_NREG*10-1:0] SS_RW = {10'd15, 10'd5, 10'd15, 10'd4, 10'd3, 10'd3, 10'd3, 10'd2, 10'd2, 10'd2, 10'd3, 10'd4, 10'd2, 10'd2, 10'd2, 10'd2, 10'd3, 10'd2, 10'd2, 10'd3, 10'd3, 10'd2, 10'd2, 10'd2, 10'd5, 10'd3, 10'd5, 10'd106, 10'd63, 10'd2, 10'd3, 10'd3, 10'd4, 10'd8, 10'd8};
localparam [SS_NREG-1:0]    SS_RC = 35'b01110011001010100000000000011101100;
// The regions the machine's reset does not clear, which a load writes last from its own copy (ss_ctl R2): the
// calendar's serial side (40), the memory map with RAMFILL's RAM type (392), WRPOST (400), the top's rclk registers
// (404), CFGX (412, 416), the top's clk21m parts with the RAM type (420), the SDRAM controller (424), its bridges and
// their REQ synchronizers (432, 440) and the disk emulator (504)
localparam [SS_NREG-1:0]    SS_R2 = 35'b01000000011111111010000000000001000;

// The memory areas (ss_index_pkg.vhd, SS_MA_*): their number, ids, versions and lengths in words,
// for the parameters NMAREA, MID, MVER and MLEN of ss_ctl (area n at bits 8n and 24n).
localparam SS_NMAREA = 4;
localparam [SS_NMAREA*8-1:0]  SS_MID  = {8'd8, 8'd2, 8'd1, 8'd0};
localparam [SS_NMAREA*8-1:0]  SS_MVER = {8'd2, 8'd1, 8'd2, 8'd1};
localparam [SS_NMAREA*24-1:0] SS_MLEN = {24'd576, 24'd16384, 24'd16384, 24'd4096};

// FDEB (the SDRAM bridge of the FD emulator) in the words, for ss_ctl's FDB_*: region SS_BRG (432) and its words but
// the version word; RDATb at bit 1 and ADRb at bit 17 of its word 1 (the bits of SS_BRG_KEEP packed)
localparam SS_FDB_B = 432;
localparam SS_FDB_N = 2;
localparam SS_FDB_K = 1;
localparam SS_FDB_RD = 1;
localparam SS_FDB_AD = 17;
