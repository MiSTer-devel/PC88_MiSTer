-- Copyright (C) 2026 Yoshiaki Okuyama
-- SPDX-License-Identifier: GPL-2.0-or-later
--
-- Savestate words of a T80's register file, through its own ports (RFA, RFRD, RFWE, RFDI, RFDO
-- of T80a_ce) instead of a bit each in REG and DIR. Four words from SS_BASE: word j holds pair 2j
-- in bits 15 downto 0 and pair 2j+1 in bits 31 downto 16 (bits 63 downto 32 read as 0).
-- Only while HOLD is '1' (the CPU's clock enables held at '0') and ss_adr is one of the words, the
-- ports are taken: a bit c that turns over every clock picks the pair 2j+c. A read puts the two
-- pairs into rd one clock each (the word is complete two clocks after ss_adr, ss_ctl takes it
-- three common beats = 12 clocks after). A write (ss_wr, or ss_wdef for 0) writes the pair of
-- the clock, so a strobe of two clocks or more writes both (ss_ctl's strobes are 4 clocks).

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity ss_t80rf is
	generic(
		SS_BASE	:natural
	);
	port(
		clk		:in std_logic;
		ss_adr	:in std_logic_vector(9 downto 0);
		ss_wdata:in std_logic_vector(63 downto 0);
		ss_wr	:in std_logic;
		ss_wdef	:in std_logic;
		HOLD	:in std_logic;
		ss_rdata:out std_logic_vector(63 downto 0);

		RFA		:out std_logic_vector(2 downto 0);
		RFRD	:out std_logic;
		RFWE	:out std_logic;
		RFDI	:out std_logic_vector(15 downto 0);
		RFDO	:in std_logic_vector(15 downto 0)
	);
end ss_t80rf;

architecture rtl of ss_t80rf is
signal	hit		:std_logic;
signal	hitr	:std_logic;
signal	j		:std_logic_vector(1 downto 0);
signal	c		:std_logic	:='0';
signal	rd		:std_logic_vector(31 downto 0);
begin
	hit<='1' when HOLD='1' and to_integer(unsigned(ss_adr))>=SS_BASE and to_integer(unsigned(ss_adr))<SS_BASE+4 else '0';
	j<=std_logic_vector(unsigned(ss_adr(1 downto 0))-to_unsigned(SS_BASE mod 4,2));

	RFA<=j & c;
	RFRD<=hit;
	RFWE<=hit and (ss_wr or ss_wdef);
	RFDI<=(others=>'0') when ss_wdef='1' else
		ss_wdata(15 downto 0) when c='0' else
		ss_wdata(31 downto 16);

	process(clk)begin
		if(clk' event and clk='1')then
			c<=not c;
			hitr<=hit;
			if(hit='1')then
				if(c='0')then
					rd(15 downto 0)<=RFDO;
				else
					rd(31 downto 16)<=RFDO;
				end if;
			end if;
		end if;
	end process;
	ss_rdata<=x"00000000" & rd when hitr='1' else (others=>'0');

end rtl;
