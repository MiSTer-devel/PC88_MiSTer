-- Copyright (C) 2026 Yoshiaki Okuyama
-- SPDX-License-Identifier: GPL-2.0-or-later
--
-- Savestate word port for a part that saves its state as one vector (REG, DIR, DIRSet).
--
-- Words from SS_BASE: +0 the version of the part (read only), +1.. REG from bit 0,
-- 64 bits a word (the bits above W in the last word read as 0). ss_rdata is the word at ss_adr
-- without a register, and 0 for an address outside the block, so the words of all the parts are
-- ORed; ss_ctl reads them only while the machine is frozen.
-- A write of word k (ss_wr: ss_wdata, ss_wdef: that word of DEF) below the last is kept here
-- (on clk, the part's clock); the write of the last word puts out DIR = the words kept with the
-- last one, and DIRSet on the same clock. ss_ctl writes the words of a block in order, so the
-- part loads its whole state at once, from one write, and needs no word of its own back (REG is
-- read only by ss_rdata). DIRSet is high while the last word of the block is written
-- (ss_wr is four rclk long, and a load writes every word twice): loading the same DIR again must change nothing.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity ss_vec is
	generic(
		W		:positive;
		SS_BASE	:natural;
		VER		:std_logic_vector(15 downto 0)	:=x"0001";
		DEF		:std_logic_vector				:="0"	-- W bits (any other length means all zero)
	);
	port(
		clk		:in std_logic;
		ss_adr	:in std_logic_vector(9 downto 0);
		ss_wdata:in std_logic_vector(63 downto 0);
		ss_wr	:in std_logic;
		ss_wdef	:in std_logic;
		ss_rdata:out std_logic_vector(63 downto 0);

		REG		:in std_logic_vector(W-1 downto 0);
		DIR		:out std_logic_vector(W-1 downto 0);
		DIRSet	:out std_logic
	);
end ss_vec;

architecture rtl of ss_vec is
constant NW		:natural:=(W+63)/64;
subtype word_t is std_logic_vector(63 downto 0);
signal	pad		:std_logic_vector(NW*64-1 downto 0);
signal	defp	:std_logic_vector(NW*64-1 downto 0);
signal	off		:integer range 0 to 1023;
signal	hit		:std_logic;		-- a word of REG (not the version)
signal	inblk	:std_logic;
signal	k		:integer range 0 to NW-1;
signal	rdat	:word_t;
signal	wsel	:word_t;		-- the word being written: ss_wdata, or that word of DEF
signal	kept	:std_logic_vector(NW*64-1 downto 0):=(others=>'0');	-- the words below the last (the top word unused)

function defpad(d :std_logic_vector; w,n :natural) return std_logic_vector is
variable r	:std_logic_vector(n-1 downto 0):=(others=>'0');
variable dn	:std_logic_vector(d'length-1 downto 0):=d;
begin
	if(d'length=w)then
		for i in 0 to d'length-1 loop
			r(i):=dn(i);
		end loop;
	end if;
	return r;
end defpad;

begin
	pad(W-1 downto 0)<=REG;
	padz:if(NW*64>W)generate
		pad(NW*64-1 downto W)<=(others=>'0');
	end generate;
	defp<=defpad(DEF,W,NW*64);

	off<=to_integer(unsigned(ss_adr))-SS_BASE when to_integer(unsigned(ss_adr))>=SS_BASE else 1023;
	inblk<='1' when off<=NW else '0';
	hit<='1' when off>=1 and off<=NW else '0';
	k<=off-1 when off>=1 and off<=NW else 0;

	-- (not registered: ss_ctl takes the OR of all the parts' words in its rcap, a multicycle path in PC88.sdc)
	rdat<=	(others=>'0') when inblk='0' else
			x"000000000000" & VER when off=0 else
			pad(k*64+63 downto k*64);
	ss_rdata<=rdat;

	wsel<=defp(k*64+63 downto k*64) when ss_wdef='1' else ss_wdata;

	process(clk)
	begin
		if(rising_edge(clk))then
			if(hit='1' and (ss_wr='1' or ss_wdef='1') and k<NW-1)then
				kept(k*64+63 downto k*64)<=wsel;
			end if;
		end if;
	end process;

	process(kept,wsel)
	variable v	:std_logic_vector(NW*64-1 downto 0);
	begin
		v:=kept;
		v(NW*64-1 downto (NW-1)*64):=wsel;
		DIR<=v(W-1 downto 0);
	end process;
	DIRSet<=hit and (ss_wr or ss_wdef) when k=NW-1 else '0';

end rtl;
