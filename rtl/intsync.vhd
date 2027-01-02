-- Copyright (C) 2026 Yoshiaki Okuyama
-- SPDX-License-Identifier: GPL-2.0-or-later

library IEEE;
use IEEE.std_logic_1164.all;

--The interrupt lines from the clk21m side (the sound chips, the 8251 receive and the
--600Hz timer) into the rclk side of the interrupt controller. The two sound lines are
--combined with their masks on clk21m first: synchronized apart, the two could swap on
--the same clk21m edge and give a false falling edge. The lines are registered on clk21m
--before they cross, as the combined line can glitch.
--Save and restore: while HOLD is '1' every register keeps its value; REG is
--INTLf(2:0), then the s2 & s1 pairs of the INT0, INT2, INT4, SINTM and S2INTM
--synchronizers (2 bits each, from bit 3), and DIRSet loads DIR back.
entity intsync is
port(
	INTn_OPN	:in std_logic;
	INTn_FM2	:in std_logic;
	SINTM		:in std_logic;		-- sound interrupt masks (rclk)
	S2INTM		:in std_logic;
	RTI			:in std_logic;
	INT_COMRX	:in std_logic;
	INTLr		:out std_logic_vector(2 downto 0);	-- INT_COMRX, RTI, sound (rclk)

	clk21m		:in std_logic;
	rclk		:in std_logic;

	HOLD		:in std_logic	:='0';
	REG			:out std_logic_vector(12 downto 0);
	DIRSet		:in std_logic	:='0';
	DIR			:in std_logic_vector(12 downto 0)	:=(others=>'0')
);
end intsync;

architecture rtl of intsync is
component cdc_sync2
port(
	d		:in std_logic;
	q		:out std_logic;

	clk		:in std_logic;

	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(1 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(1 downto 0)	:="00"
);
end component;
signal	SINTMf,S2INTMf	:std_logic;
signal	INT4f	:std_logic;
signal	INTLf	:std_logic_vector(2 downto 0);
begin
	SINTMs	:cdc_sync2 port map(SINTM,SINTMf,clk21m,HOLD,REG(10 downto 9),DIRSet,DIR(10 downto 9));
	S2INTMs	:cdc_sync2 port map(S2INTM,S2INTMf,clk21m,HOLD,REG(12 downto 11),DIRSet,DIR(12 downto 11));
	INT4f<=(INTn_OPN or SINTMf) and (INTn_FM2 or S2INTMf);
	process(clk21m)begin
		if(clk21m' event and clk21m='1')then
			if(DIRSet='1')then
				INTLf<=DIR(2 downto 0);
			elsif(HOLD='0')then
				INTLf<=INT4f & RTI & INT_COMRX;
			end if;
		end if;
	end process;
	INT0s	:cdc_sync2 port map(INTLf(0),INTLr(0),rclk,HOLD,REG(4 downto 3),DIRSet,DIR(4 downto 3));
	INT2s	:cdc_sync2 port map(INTLf(1),INTLr(1),rclk,HOLD,REG(6 downto 5),DIRSet,DIR(6 downto 5));
	INT4s	:cdc_sync2 port map(INTLf(2),INTLr(2),rclk,HOLD,REG(8 downto 7),DIRSet,DIR(8 downto 7));
	REG(2 downto 0)<=INTLf;
end rtl;
