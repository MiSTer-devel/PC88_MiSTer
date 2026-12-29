-- Copyright (C) 2026 Yoshiaki Okuyama
-- SPDX-License-Identifier: GPL-2.0-or-later

LIBRARY	IEEE;
USE	IEEE.STD_LOGIC_1164.ALL;

--The sub CPU's port to the FDC when the FDC runs on its own clock (FDCs with
--oneclk). The CPU side runs on cclk with the clock enable ce (the CPU's CE_R).
--
--An access to the FDC is taken on the first ce that sees it: read or write, A0
--and the write data go into registers that are held until the next access,
--and the request goes up one cclk later. The FDC side copies those registers
--when the synchronised request rises and drives the FDC's bus from the copy.
--For a read it then takes the FDC's data and answers, and the CPU waits
--(WAITn) until the answer has brought the data over (cdc_busport).
--
--The events that set the FDC interrupt come over a handshake and set INTn on
--the CPU side. As in FDCs, INTn is cleared at the end of an access to the data
--register, and a set on the same ce wins. TC goes the other way.
entity fdcport is
port(
	CSn		:in std_logic;
	RDn		:in std_logic;
	WRn		:in std_logic;
	A0		:in std_logic;
	WDAT	:in std_logic_vector(7 downto 0);
	RDAT	:out std_logic_vector(7 downto 0);
	DATOE	:out std_logic;
	WAITn	:out std_logic;
	INTn	:out std_logic;
	TC		:in std_logic;

	cclk	:in std_logic;
	ce		:in std_logic;
	crstn	:in std_logic;	--released on cclk

	fCSn	:out std_logic;
	fRDn	:out std_logic;
	fWRn	:out std_logic;
	fA0		:out std_logic;
	fWDAT	:out std_logic_vector(7 downto 0);
	fRDAT	:in std_logic_vector(7 downto 0);
	fTC		:out std_logic;
	fINTEV	:in std_logic;

	fclk	:in std_logic;
	frstn	:in std_logic;	--released on fclk

	--Save and restore: while HOLD is '1' every register keeps its value. REGC is the cclk side,
	--from bit 0: intb, iset, tcl, tcpend, the port's cclk side (25), ints' side B (9), tcs' side A
	--(8); REGF the fclk side: ipend, the port's fclk side (24), ints' side A (8), tcs' side B (9).
	--DIRSetC and DIRSetF load them back.
	HOLD	:in std_logic	:='0';
	REGC	:out std_logic_vector(45 downto 0);
	DIRSetC	:in std_logic	:='0';
	DIRC	:in std_logic_vector(45 downto 0)	:=(others=>'0');
	REGF	:out std_logic_vector(41 downto 0);
	DIRSetF	:in std_logic	:='0';
	DIRF	:in std_logic_vector(41 downto 0)	:=(others=>'0')
);
end fdcport;

architecture rtl of fdcport is
component cdc_busport
generic(
	AW		:integer;
	DW		:integer;
	CAPT_CE	:boolean;
	FAST	:boolean;
	BUSYWAIT:boolean
);
port(
	acc_rd	:in std_logic;
	acc_wr	:in std_logic;
	adr		:in std_logic_vector(AW-1 downto 0);
	wdat	:in std_logic_vector(DW-1 downto 0);
	rdat	:out std_logic_vector(DW-1 downto 0);
	waitn	:out std_logic;
	taken	:out std_logic;
	hadr	:out std_logic_vector(AW-1 downto 0);

	cclk	:in std_logic;
	ce		:in std_logic;
	crstn	:in std_logic;

	f_adr	:out std_logic_vector(AW-1 downto 0);
	f_wdat	:out std_logic_vector(DW-1 downto 0);
	f_rd	:out std_logic;
	f_act	:out std_logic;
	f_sel	:out std_logic;
	f_rdat	:in std_logic_vector(DW-1 downto 0);
	f_busy	:in std_logic;

	fclk	:in std_logic;
	frstn	:in std_logic;

	HOLD	:in std_logic	:='0';
	REGC	:out std_logic_vector(AW+2*DW+7 downto 0);
	DIRSetC	:in std_logic	:='0';
	DIRC	:in std_logic_vector(AW+2*DW+7 downto 0)	:=(others=>'0');
	REGF	:out std_logic_vector(AW+2*DW+6 downto 0);
	DIRSetF	:in std_logic	:='0';
	DIRF	:in std_logic_vector(AW+2*DW+6 downto 0)	:=(others=>'0')
);
end component;

component cdc_hs
generic(
	AW		:integer	:=1;
	BW		:integer	:=1
);
port(
	a_start	:in std_logic;
	a_data	:in std_logic_vector(AW-1 downto 0);
	a_busy	:out std_logic;
	a_done	:out std_logic;
	a_rdata	:out std_logic_vector(BW-1 downto 0);
	a_clk	:in std_logic;
	a_rstn	:in std_logic;

	b_valid	:out std_logic;
	b_data	:out std_logic_vector(AW-1 downto 0);
	b_rdata	:in std_logic_vector(BW-1 downto 0);
	b_clk	:in std_logic;
	b_rstn	:in std_logic;

	HOLD	:in std_logic	:='0';
	REGA	:out std_logic_vector(AW+BW+5 downto 0);
	DIRSetA	:in std_logic	:='0';
	DIRA	:in std_logic_vector(AW+BW+5 downto 0)	:=(others=>'0');
	REGB	:out std_logic_vector(AW+BW+6 downto 0);
	DIRSetB	:in std_logic	:='0';
	DIRB	:in std_logic_vector(AW+BW+6 downto 0)	:=(others=>'0')
);
end component;

signal	acc_rd,acc_wr	:std_logic;
signal	lvl				:std_logic;
signal	ha0				:std_logic_vector(0 downto 0);
signal	dend			:std_logic;
signal	fact,frd		:std_logic;
signal	fadr			:std_logic_vector(0 downto 0);
signal	ipend,ibusy		:std_logic;
signal	iev,iset,intb	:std_logic;
signal	tcl,tcpend,tcbusy	:std_logic;

begin
	acc_rd<='1' when CSn='0' and RDn='0' else '0';
	acc_wr<='1' when CSn='0' and WRn='0' else '0';

	--Reads and writes: the access is taken on ce, and the FDC's bus is driven
	--from a copy taken on fclk while the request is up.
	port0	:cdc_busport generic map(1,8,true,false,false) port map(
		acc_rd	=>acc_rd,
		acc_wr	=>acc_wr,
		adr(0)	=>A0,
		wdat	=>WDAT,
		rdat	=>RDAT,
		waitn	=>WAITn,
		taken	=>lvl,
		hadr	=>ha0,

		cclk	=>cclk,
		ce		=>ce,
		crstn	=>crstn,

		f_adr	=>fadr,
		f_wdat	=>fWDAT,
		f_rd	=>frd,
		f_act	=>fact,
		f_sel	=>open,
		f_rdat	=>fRDAT,
		f_busy	=>'0',

		fclk	=>fclk,
		frstn	=>frstn,

		HOLD	=>HOLD,
		REGC	=>REGC(28 downto 4),
		DIRSetC	=>DIRSetC,
		DIRC	=>DIRC(28 downto 4),
		REGF	=>REGF(24 downto 1),
		DIRSetF	=>DIRSetF,
		DIRF	=>DIRF(24 downto 1)
	);

	--End of an access to the data register, seen on this ce.
	dend<='1' when lvl='1' and acc_rd='0' and acc_wr='0' and ha0(0)='1' else '0';

	fCSn<=not fact;
	fRDn<=not(fact and frd);
	fWRn<=not(fact and not frd);
	fA0<=fadr(0);

	DATOE<=acc_rd;

	--Interrupt events: keep one pending while the handshake is busy.
	process(fclk,frstn)begin
		if(frstn='0')then
			ipend<='0';
		elsif(fclk' event and fclk='1')then
			if(DIRSetF='1')then
				ipend<=DIRF(0);
			elsif(HOLD='0')then
				if(ipend='1' and ibusy='0')then
					ipend<=fINTEV;
				elsif(fINTEV='1')then
					ipend<='1';
				end if;
			end if;
		end if;
	end process;

	ints	:cdc_hs generic map(1,1) port map(
		a_start	=>ipend,
		a_data	=>"0",
		a_busy	=>ibusy,
		a_done	=>open,
		a_rdata	=>open,
		a_clk	=>fclk,
		a_rstn	=>frstn,

		b_valid	=>iev,
		b_data	=>open,
		b_rdata	=>"0",
		b_clk	=>cclk,
		b_rstn	=>crstn,

		HOLD	=>HOLD,
		REGA	=>REGF(32 downto 25),
		DIRSetA	=>DIRSetF,
		DIRA	=>DIRF(32 downto 25),
		REGB	=>REGC(37 downto 29),
		DIRSetB	=>DIRSetC,
		DIRB	=>DIRC(37 downto 29)
	);

	process(cclk,crstn)begin
		if(crstn='0')then
			intb<='0';
			iset<='0';
		elsif(cclk' event and cclk='1')then
		 if(DIRSetC='1')then
			intb<=DIRC(0);
			iset<=DIRC(1);
		 elsif(HOLD='0')then
			if(ce='1')then
				if(iset='1' or iev='1')then
					intb<='1';
				elsif(dend='1')then
					intb<='0';
				end if;
				iset<='0';
			elsif(iev='1')then
				iset<='1';
			end if;
		 end if;
		end if;
	end process;

	INTn<=not intb;

	--TC: one handshake per rising edge, kept pending while the handshake is busy.
	process(cclk,crstn)begin
		if(crstn='0')then
			tcl<='0';
			tcpend<='0';
		elsif(cclk' event and cclk='1')then
			if(DIRSetC='1')then
				tcl<=DIRC(2);
				tcpend<=DIRC(3);
			elsif(HOLD='0')then
				tcl<=TC;
				if(tcpend='1' and tcbusy='0')then
					tcpend<=TC and not tcl;
				elsif(TC='1' and tcl='0')then
					tcpend<='1';
				end if;
			end if;
		end if;
	end process;

	tcs	:cdc_hs generic map(1,1) port map(
		a_start	=>tcpend,
		a_data	=>"0",
		a_busy	=>tcbusy,
		a_done	=>open,
		a_rdata	=>open,
		a_clk	=>cclk,
		a_rstn	=>crstn,

		b_valid	=>fTC,
		b_data	=>open,
		b_rdata	=>"0",
		b_clk	=>fclk,
		b_rstn	=>frstn,

		HOLD	=>HOLD,
		REGA	=>REGC(45 downto 38),
		DIRSetA	=>DIRSetC,
		DIRA	=>DIRC(45 downto 38),
		REGB	=>REGF(41 downto 33),
		DIRSetB	=>DIRSetF,
		DIRB	=>DIRF(41 downto 33)
	);

	REGC(3 downto 0)<=tcpend & tcl & iset & intb;
	REGF(0)<=ipend;

end rtl;
