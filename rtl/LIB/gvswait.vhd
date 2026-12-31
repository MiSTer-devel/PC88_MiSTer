-- Copyright (C) 2026 Yoshiaki Okuyama
-- SPDX-License-Identifier: GPL-2.0-or-later

library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

--Adds wait states to CPU reads and writes of graphic VRAM selected for direct
--access (5Ch-5Eh) in V1S and N.
--While graphic VRAM is selected and displayed (STR high), it waits 4 states at
--8MHz, and at 4MHz 2 in 24kHz timing and 1.8 in the others (2,2,1,2,2, one step
--per access), fitted to GVRAM read and write loops on a MA2, on top of the stops
--by the bus request in PC88MiSTer. 31kHz has the values of 15kHz.
--Otherwise it waits 2 states at 8MHz and none at 4MHz, as on a real FH.
--Only ce_f samples where no other wait holds the CPU are counted, so these
--waits add to the others. Once the CPU has seen WAIT_n high in an access, the
--wait stays off until the access ends, even if STR, FAST or en changes.
entity GVSWAIT is
port(
	SEL		:in std_logic;	-- GVRAM read or write strobe is out
	OTHERWAIT	:in std_logic;	-- '1' while any other wait holds the CPU
	FAST	:in std_logic;	-- '1' at 8MHz
	STR		:in std_logic;	-- '1' while graphic VRAM is selected and displayed
	en		:in std_logic;

	WAITn	:out std_logic;

	clk		:in std_logic;
	ce_f	:in std_logic;
	rstn	:in std_logic;

	T24		:in std_logic;	-- '1' in 24kHz timing

	--Save and restore: while HOLD is '1' every register keeps its value, REG shows
	--them all, and DIRSet, given while HOLD is '1', loads back what REG showed (DIR is
	--not checked). All zero in REG is a state it can hold.
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(8 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(8 downto 0)	:=(others=>'0')
);
end GVSWAIT;

architecture rtl of GVSWAIT is
signal	k		:integer range 0 to 4;	-- access number, mod 5
signal	cnt		:integer range 0 to 7;	-- waits taken in this access
signal	target	:integer range 0 to 7;
signal	lsel	:std_logic;
signal	done	:std_logic;	-- the CPU has passed the wait in this access
signal	kok		:std_logic;	-- this access began with STR high
begin
	target<=	4 when FAST='1' and STR='1' else
				2 when FAST='1' else
				1 when STR='1' and T24='0' and k=2 else
				2 when STR='1' else
				0;

	process(clk,rstn)begin
		if(rstn='0')then
			k<=0;
			cnt<=0;
			lsel<='0';
			done<='0';
			kok<='0';
		elsif(clk' event and clk='1')then
			if(DIRSet='1')then
				k<=to_integer(unsigned(DIR(2 downto 0)));
				cnt<=to_integer(unsigned(DIR(5 downto 3)));
				lsel<=DIR(6);
				done<=DIR(7);
				kok<=DIR(8);
			elsif(HOLD='0')then
				lsel<=SEL;
				if(SEL='1' and lsel='0')then
					kok<=STR;
				end if;
				if(SEL='0')then
					cnt<=0;
					done<='0';
					if(lsel='1' and en='1' and kok='1')then
						if(k=4)then
							k<=0;
						else
							k<=k+1;
						end if;
					end if;
				elsif(ce_f='1' and OTHERWAIT='0')then
					if(en='1' and cnt<target and done='0')then
						cnt<=cnt+1;
					else
						done<='1';
					end if;
				end if;
			end if;
		end if;
	end process;

	WAITn<='0' when SEL='1' and en='1' and OTHERWAIT='0' and cnt<target and done='0' else '1';

	REG<=kok & done &
		lsel &
		std_logic_vector(to_unsigned(cnt,3)) &
		std_logic_vector(to_unsigned(k,3));

end rtl;
