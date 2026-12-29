-- Copyright (C) 2026 Yoshiaki Okuyama
-- SPDX-License-Identifier: GPL-2.0-or-later

library IEEE;
use IEEE.std_logic_1164.all;

--Brings a single bit into the clk domain through two registers. Use only
--q; s1 must feed nothing but s2. There is no reset: after a reset q follows
--d within two clocks.
--Save and restore: while HOLD is '1' both registers keep their value; REG is s2 & s1,
--and DIRSet loads DIR back. REG has s1 for a save only: read it only while HOLD is '1'.
entity cdc_sync2 is
port(
	d		:in std_logic;
	q		:out std_logic;

	clk		:in std_logic;

	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(1 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(1 downto 0)	:="00"
);
end cdc_sync2;

architecture rtl of cdc_sync2 is
signal	s1,s2	:std_logic;

--Keep the synchronising registers from being duplicated or retimed.
attribute preserve : boolean;
attribute dont_replicate : boolean;
attribute dont_retime : boolean;
attribute preserve of s1, s2 : signal is true;
attribute dont_replicate of s1, s2 : signal is true;
attribute dont_retime of s1, s2 : signal is true;

begin
	process(clk)begin
		if(clk' event and clk='1')then
			if(DIRSet='1')then
				s1<=DIR(0);
				s2<=DIR(1);
			elsif(HOLD='0')then
				s1<=d;
				s2<=s1;
			end if;
		end if;
	end process;

	q<=s2;
	REG<=s2 & s1;

end rtl;
