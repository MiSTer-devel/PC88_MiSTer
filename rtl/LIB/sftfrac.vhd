-- Copyright (C) 2026 Yoshiaki Okuyama
-- SPDX-License-Identifier: GPL-2.0-or-later

-- sftgen with a fractional period: len is in 1/256 clocks. The remainder is
-- carried, so the pulses average len/256 clocks. Like sftgen, len is read only
-- when a pulse is given, and the first pulse comes on the first clock after
-- reset. When len is a multiple of 256, the pulses are those of sftgen with
-- len/256.
library IEEE,work;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

entity sftfrac is
generic(
	maxlen	:integer	:=100*256
);
port(
	len		:in integer range 0 to maxlen;
	sft		:out std_logic;

	clk		:in std_logic;
	rstn	:in std_logic;

	-- save and restore: while HOLD is '1' every register keeps its value; REG has them all
	-- (the layout is in REG<= below), and DIRSet loads DIR back
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(32-1 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(32-1 downto 0)	:=(others=>'0')
);
end sftfrac;
architecture rtl of sftfrac is
signal	count	:integer range 0 to maxlen+256;
signal	sft_ss	:std_logic;	-- sft, read back by the save and restore
begin
	sft<=sft_ss;

	process(clk,rstn)begin
		if(rstn='0')then
			count<=256;
			sft_ss<='0';
		elsif(clk' event and clk='1')then
			if(count>256)then
				count<=count-256;
				sft_ss<='0';
			else
				sft_ss<='1';
				if(count+len>256)then
					count<=count-256+len;
				else
					count<=256;		-- under one clock: a pulse on every clock, as sftgen
				end if;
			end if;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				if(to_integer(unsigned(DIR(30 downto 0)))>(maxlen+256)-(0))then count<=0; else count<=to_integer(unsigned(DIR(30 downto 0)))+(0); end if;
				sft_ss<=DIR(31);
			elsif(HOLD='1')then
				count<=count;
				sft_ss<=sft_ss;
			end if;
		end if;
	end process;
	REG(31+1-1 downto 0)<=sft_ss &
		std_logic_vector(to_unsigned(count-(0),31));
end rtl;
