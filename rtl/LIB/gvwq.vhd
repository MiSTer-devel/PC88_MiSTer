-- Copyright (C) 2026 Yoshiaki Okuyama
-- SPDX-License-Identifier: GPL-2.0-or-later

library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

--Holds CPU writes to graphic VRAM back while they wait for a free slot.
--On a real FH in 24kHz timing, writes that follow each other closely while
--the screen is drawn wait longer than single writes. At 8MHz, PUSH to
--graphic VRAM takes about 26 states on the FH and 22.4 in the core without
--this. At 4MHz, eight PUSHes in a row take about 1 state more each on the FH
--than in the core without this.
--This is not the circuit of the FH. It is a model that gives the measured
--waits: up to depth writes are held, the oldest one goes out when it is at
--least minage states old and a slot comes, and a write that finds all places
--taken waits until one is free, unless GVWAIT gives the access no wait (in
--the retrace at 4MHz).
--A slot comes in the horizontal or vertical retrace, and while the screen is
--drawn at random, phit in 256 per state (an LFSR).
--depth, minage and phit are 3, 6 and 18 at 8MHz, and 4, 8 and 32 at 4MHz.
--QWAIT is high while a write waits for a free place. GVWAIT adds its own
--wait after that.
entity GVWQ is
port(
	SEL		:in std_logic;	-- GVRAM read or write strobe is out
	WRn		:in std_logic;
	FAST	:in std_logic;	-- '1' at 8MHz
	en		:in std_logic;	-- 24kHz timing, V1H or V2, graphic screen on

	QWAIT	:out std_logic;

	HRTC	:in std_logic;
	VRTC	:in std_logic;

	clk		:in std_logic;
	ce_f	:in std_logic;
	rstn	:in std_logic;

	--Save and restore: while HOLD is '1' every register keeps its value, REG shows
	--them all, and DIRSet, given while HOLD is '1', loads back what REG showed (DIR is
	--not checked). All zero in REG is a state it can hold.
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(35 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(35 downto 0)	:=(others=>'0')
);
end GVWQ;

architecture rtl of GVWQ is
constant DMAX	:integer	:=4;
constant SEED	:std_logic_vector(15 downto 0)	:=x"ace1";
constant TAPS	:std_logic_vector(15 downto 0)	:=x"b400";
type age_t is array(0 to DMAX-1) of integer range 0 to 8;
signal	depth	:integer range 1 to DMAX;
signal	phit	:integer range 0 to 255;
signal	minage	:integer range 0 to 8;
signal	cnt		:integer range 0 to DMAX;	-- writes held
signal	age		:age_t;	-- states since each held write came, oldest first
signal	pushed	:std_logic;	-- this write is held already
signal	lfsr	:std_logic_vector(15 downto 0);
signal	nlfsr	:std_logic_vector(15 downto 0);
signal	wr		:std_logic;

function step8(s:std_logic_vector(15 downto 0)) return std_logic_vector is
variable v	:std_logic_vector(15 downto 0);
begin
	v:=s;
	for i in 0 to 7 loop
		if(v(0)='1')then
			v:=('0' & v(15 downto 1)) xor TAPS;
		else
			v:='0' & v(15 downto 1);
		end if;
	end loop;
	return v;
end function;

begin
	depth<=3 when FAST='1' else 4;
	phit<=18 when FAST='1' else 32;
	minage<=6 when FAST='1' else 8;
	wr<='1' when SEL='1' and WRn='0' else '0';
	nlfsr<=step8(lfsr);
	QWAIT<='1' when en='1' and wr='1' and pushed='0' and cnt>=depth else '0';

	process(clk,rstn)
	variable n	:integer range 0 to DMAX;
	variable a	:age_t;
	begin
		if(rstn='0')then
			cnt<=0;
			age<=(others=>0);
			pushed<='0';
			lfsr<=SEED;
		elsif(clk' event and clk='1')then
			if(DIRSet='1')then
				cnt<=to_integer(unsigned(DIR(2 downto 0)));
				age(0)<=to_integer(unsigned(DIR(6 downto 3)));
				age(1)<=to_integer(unsigned(DIR(10 downto 7)));
				age(2)<=to_integer(unsigned(DIR(14 downto 11)));
				age(3)<=to_integer(unsigned(DIR(18 downto 15)));
				pushed<=DIR(19);
				lfsr<=DIR(35 downto 20) xor SEED;
			elsif(HOLD='0')then
				if(SEL='0')then
					pushed<='0';
				end if;
				if(ce_f='1')then
					lfsr<=nlfsr;
					if(en='0')then
						cnt<=0;
						age<=(others=>0);
					else
						n:=cnt;
						a:=age;
						for i in 0 to DMAX-1 loop
							if(i<n and a(i)<8)then
								a(i):=a(i)+1;
							end if;
						end loop;
						if(n>0 and a(0)>=minage and (HRTC='1' or VRTC='1' or unsigned(nlfsr(7 downto 0))<phit))then
							for i in 0 to DMAX-2 loop
								a(i):=a(i+1);
							end loop;
							a(DMAX-1):=0;
							n:=n-1;
						end if;
						if(wr='1' and pushed='0' and n<depth)then
							a(n):=0;
							n:=n+1;
							pushed<='1';
						end if;
						cnt<=n;
						age<=a;
					end if;
				end if;
			end if;
		end if;
	end process;

	REG<=(lfsr xor SEED) &
		pushed &
		std_logic_vector(to_unsigned(age(3),4)) & std_logic_vector(to_unsigned(age(2),4)) & std_logic_vector(to_unsigned(age(1),4)) & std_logic_vector(to_unsigned(age(0),4)) &
		std_logic_vector(to_unsigned(cnt,3));

end rtl;
