-- Copyright (C) 2026 Yoshiaki Okuyama
-- SPDX-License-Identifier: GPL-2.0-or-later

-- Memory of the disk sub CPU, in block RAM instead of SDRAM, so that the sub CPU
-- no longer takes the second SDRAM window from the main CPU.
-- ROM: 8KB at 0000h-1FFFh (reads only), written by the ROM loader.
-- RAM: 16KB at 4000h-7FFFh. Other addresses read FFh and writes are lost,
-- as on a real FH. ADR is the address from mmapsub (ADDR_SUBROM or ADDR_SUBRAM
-- on top of the CPU address).
-- The RAM starts with the contents a real FH has at power on and is not cleared
-- by any reset. The loader writes arrive while the sub CPU is held in reset, so
-- nothing here is held by a reset.

library ieee;
use ieee.std_logic_1164.all;
use ieee.std_logic_arith.all;
use ieee.std_logic_unsigned.all;
use work.addressmap_pkg.all;

entity SUBMEM is
	generic(
		AWIDTH	:integer	:=25;
		MS_ID	:integer	:=255		-- the memory area of its RAM for the save and restore (255: none)
	);
	port(
		ADR		:in std_logic_vector(AWIDTH-1 downto 0);
		WR		:in std_logic;
		WDAT	:in std_logic_vector(7 downto 0);
		RDAT	:out std_logic_vector(7 downto 0);

		LDADR	:in std_logic_vector(12 downto 0);
		LDDAT	:in std_logic_vector(7 downto 0);
		LDWR	:in std_logic;

		clk		:in std_logic;

		-- Save and restore: while HOLD is '1' the read registers keep their value and the RAM is
		-- not written by the CPU (the loader's ROM writes come before any save); REG is selram & selrom &
		-- ramra & romra, DIRSet loads DIR back. (The RAM's contents are not in REG.)
		HOLD	:in std_logic := '0';
		REG		:out std_logic_vector(28 downto 0);
		DIRSet	:in std_logic := '0';
		DIR		:in std_logic_vector(28 downto 0) := (others=>'0');

		-- The RAM's contents, through a memory port while held (the ROM is the
		-- loader's and is not copied): MS_REQ (a level, until MS_ACK) asks for the word
		-- MS_ADR(13 downto 0) of the area MS_ADR(23 downto 16); a write takes MS_WDAT(7 downto 0).
		-- The RAM's port is borrowed for it: one clock later the word is read (after the write),
		-- then MS_ACK is high for one clock with MS_RDAT (all zero otherwise), and the next request
		-- is taken once MS_REQ has gone low. ramra, which the borrowing moves, goes back to its value
		-- on MS_REL (given after the last MS_ACK, at the end of a save; MS_REQ is low by then, and also when DIRSet comes; on a load DIRSet has put it back after the copy). REG shows the
		-- borrowed address until then: read it before the first MS_REQ or after MS_REL. All on clk.
		MS_REQ	:in std_logic := '0';
		MS_WR	:in std_logic := '0';
		MS_ADR	:in std_logic_vector(23 downto 0) := (others=>'0');
		MS_WDAT	:in std_logic_vector(15 downto 0) := (others=>'0');
		MS_RDAT	:out std_logic_vector(15 downto 0);
		MS_ACK	:out std_logic;
		MS_REL	:in std_logic := '0'
	);
end SUBMEM;

architecture RTL of SUBMEM is
	type ROM_T is array(0 to 8191) of std_logic_vector(7 downto 0);
	type RAM_T is array(0 to 16383) of std_logic_vector(7 downto 0);

	-- FH power-on contents: alternating 00h/FFh, the value at even addresses
	-- set per 2KB from 4000h (5800h-67FFh is one 4KB block), odd addresses
	-- the opposite.
	function ram_init return RAM_T is
		type EVEN_T is array(0 to 7) of std_logic_vector(7 downto 0);
		constant EVEN	:EVEN_T :=(x"00",x"FF",x"00",x"FF",x"FF",x"00",x"FF",x"00");
		variable m		:RAM_T;
	begin
		for i in 0 to 16383 loop
			if((i mod 2)=0)then
				m(i):=EVEN(i/2048);
			else
				m(i):=not EVEN(i/2048);
			end if;
		end loop;
		return m;
	end function;

	signal	rom		:ROM_T := (others=>(others=>'1'));
	--Written only by the loader, before the sub CPU leaves reset (CPU_rstn waits for
	--LOADER_DONE), so a read of the byte being written is never used: no pass-through logic.
	attribute ramstyle	:string;
	attribute ramstyle of rom	:signal is "no_rw_check";
	signal	ram		:RAM_T := ram_init;
	signal	romra	:integer range 0 to 8191 := 0;
	signal	ramra	:integer range 0 to 16383 := 0;
	signal	isrom	:std_logic;
	signal	isram	:std_logic;
	signal	selrom	:std_logic := '0';
	signal	selram	:std_logic := '0';
	signal	ms_st	:integer range 0 to 2 := 0;		-- 0 idle, 1 the word read, 2 waiting for MS_REQ to fall
	signal	ms_ack_r	:std_logic := '0';
	signal	ms_rdat_r	:std_logic_vector(15 downto 0) := (others=>'0');
	signal	ms_sel	:std_logic;
	signal	ra_keep	:integer range 0 to 16383 := 0;	-- ramra before the port was borrowed
	signal	lent	:std_logic := '0';				-- the port is borrowed
	signal	qram	:std_logic_vector(7 downto 0);	-- the one read of the RAM
begin
	ms_sel<='1' when MS_ID<255 and conv_integer(MS_ADR(23 downto 16))=MS_ID else '0';

	isrom<='1' when ADR(AWIDTH-1 downto 13)=ADDR_SUBROM(AWIDTH-1 downto 13) else '0';
	isram<='1' when ADR(AWIDTH-1 downto 16)=ADDR_SUBRAM(AWIDTH-1 downto 16) and ADR(15 downto 14)="01" else '0';

	process(clk)begin
		if(clk'event and clk='1')then
			if(LDWR='1')then
				rom(conv_integer(LDADR))<=LDDAT;
			end if;
			if(DIRSet='1')then
				romra<=conv_integer(DIR(12 downto 0));
			elsif(HOLD='0')then
				romra<=conv_integer(ADR(12 downto 0));
			end if;
		end if;
	end process;

	process(clk)begin
		if(clk'event and clk='1')then
		 ms_ack_r<='0';
		 ms_rdat_r<=(others=>'0');
		 -- (DIRSet comes only inside the freeze of a load, so the CPU's write is not taken on its clock)
		 if(DIRSet='1')then
			ramra<=conv_integer(DIR(26 downto 13));
			lent<='0';
			ms_st<=0;
		 elsif(HOLD='1')then
			case ms_st is
				when 0 =>
					if(MS_REQ='1' and ms_sel='1')then
						if(lent='0')then
							ra_keep<=ramra;
							lent<='1';
						end if;
						if(MS_WR='1')then
							ram(conv_integer(MS_ADR(13 downto 0)))<=MS_WDAT(7 downto 0);
						end if;
						ramra<=conv_integer(MS_ADR(13 downto 0));
						ms_st<=1;
					elsif(MS_REL='1' and lent='1')then
						ramra<=ra_keep;
						lent<='0';
					end if;
				when 1 =>
					ms_rdat_r(7 downto 0)<=qram;
					ms_ack_r<='1';
					ms_st<=2;
				when others =>
					if(MS_REQ='0')then
						ms_st<=0;
					end if;
					if(MS_REL='1' and lent='1')then
						ramra<=ra_keep;
						lent<='0';
					end if;
			end case;
		 else
			-- (a save cut short by a reset leaves the port lent: ramra takes the CPU's address on
			-- this first clock anyway)
			ms_st<=0;
			lent<='0';
			if(WR='1' and isram='1')then
				ram(conv_integer(ADR(13 downto 0)))<=WDAT;
			end if;
			ramra<=conv_integer(ADR(13 downto 0));
		 end if;
		end if;
	end process;

	process(clk)begin
		if(clk'event and clk='1')then
			if(DIRSet='1')then
				selrom<=DIR(27);
				selram<=DIR(28);
			elsif(HOLD='0')then
				selrom<=isrom;
				selram<=isram;
			end if;
		end if;
	end process;

	RDAT<=	rom(romra) when selrom='1' else
			qram when selram='1' else
			x"FF";
	qram<=ram(ramra);
	MS_RDAT<=ms_rdat_r;
	MS_ACK<=ms_ack_r;
	REG<=selram & selrom & conv_std_logic_vector(ramra,14) & conv_std_logic_vector(romra,13);

end RTL;
