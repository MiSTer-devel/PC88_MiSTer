LIBRARY	IEEE,WORK;
	USE	IEEE.STD_LOGIC_1164.ALL;
	USE	IEEE.STD_LOGIC_ARITH.ALL;
	USE	IEEE.STD_LOGIC_UNSIGNED.ALL;
	USE	WORK.addressmap_pkg.ALL;

entity memorymaps is
generic(
	addrwidth	:integer	:=25
);
port(
	CPU_ADR		:in std_logic_vector(15 downto 0);
	CPU_MREQn	:in std_logic;
	CPU_IORQn	:in std_logic;
	CPU_RDn		:in std_logic;
	CPU_WRn		:in std_logic;
	CPU_WDAT	:in std_logic_vector(7 downto 0);
	CPU_RDAT	:out std_logic_vector(7 downto 0);
	CPU_OE		:out std_logic;
	
	KNJ1_ADR		:in std_logic_vector(16 downto 0);
	KNJ1_RD		:in std_logic;

	KNJ2_ADR		:in std_logic_vector(16 downto 0);
	KNJ2_RD		:in std_logic;
	
	RAM_ADR		:out std_logic_vector(addrwidth-1 downto 0);
	RAM_CE		:out std_logic;
	
	TRAM_ADR	:out std_logic_vector(11 downto 0);
	TRAM_CE		:out std_logic;
	
	TVRAM_ADR	:out std_logic_vector(11 downto 0);
	TVRAM_CE	:out std_logic;
	
	TXTWINEN	:out std_logic;
	
	G_EXTMODE	:out std_logic;
	G_RAMSEL	:out integer range 0 to 3;
	G_PLANESEL	:out std_logic;	-- a graphic plane is selected (5Ch-5Eh)
	ALUOE		:out std_logic;
	ALUME		:out std_logic;
	ALURE		:out std_logic;
	GADR_MSEL	:out std_logic;
	
	--Extended RAM (E2h/E3h): "00" none, "01" 4 banks (E3h 0-3), "10" 16 banks,
	--"11" 1MB as an I-O DATA board: 32 banks 00h-07h, 10h-17h, 20h-27h, 30h-37h.
	--"01" and "10" decode the low 4 bits of E3h and read it back with the high
	--4 bits set, as NEC's 128KB boards. "11" decodes and reads back all 8 bits.
	--A bank that is not there acts as if E2h had the RAM disabled, and E2h/E3h
	--then read as FFh, as on the MA.
	EXTTYPE		:in std_logic_vector(1 downto 0);

	--Dictionary ROM of the MA (F0h/F1h), 32 banks of 16KB. JISYO_EN is '1' when
	--a dictionary ROM of 512KB was loaded. As measured on a MA2: F1h=00h shows the bank of F0h at
	--C000h-FFFFh for reads, any other value hides it. F0h with any of bits 5-7 set
	--picks bank 0. The bank wins over the text RAM at F000h and the graphic VRAM.
	--Writes go where they go without it. F0h and F1h read as FFh.
	JISYO_EN	:in std_logic := '0';
	JISYO_RD	:out std_logic;

	--'1' in V1H and V2. A real FH in V1S and N keeps F000h-FFFFh in main RAM
	--whatever 32h bit 4 says.
	HS			:in std_logic;

	--The bits of 31h, 32h and 35h that choose the map, from the port registers
	P31_RMODE	:in std_logic;
	P31_MMODE	:in std_logic;
	P32_ROM4SEL	:in std_logic_vector(1 downto 0);
	P32_TMODE	:in std_logic;
	P35_GAM		:in std_logic;

	clk			:in std_logic;
	rstn		:in std_logic;
	ce			:in std_logic := '1';
	--Save and restore: while HOLD is '1' every register keeps its value, REG shows
	--them all (IEROMn, TXWADR, G_RAMSELb, GVAM, extre, extwe, extsel(3:0), lWRn, extsel(7:4),
	--jbank, jshow from bit 0),
	--and DIRSet, given while HOLD is '1', loads back what REG showed. Use them with
	--rstn at '1'.
	HOLD		:in std_logic	:='0';
	REG			:out std_logic_vector(28 downto 0);
	DIRSet		:in std_logic	:='0';
	DIR			:in std_logic_vector(28 downto 0)	:=(others=>'0')
);
end memorymaps;

architecture MAIN of memorymaps is
signal	LOWSEL		:std_logic_vector(1 downto 0);
signal	ROM4SEL	:std_logic_vector(1 downto 0);
signal	VRAMSEL		:std_logic_vector(1 downto 0);
signal	TXWADR		:std_logic_vector(7 downto 0);
signal	RMODE		:std_logic;
signal	MMODE		:std_logic;
signal	IEROMn		:std_logic;
signal	TMODE		:std_logic;
signal	RAM_ADRF	:std_logic_vector(27 downto 0);
signal	ADRSEL		:integer range 0 to 4;
constant ADR_ROM	:integer	:=0;
constant ADR_RAM	:integer	:=1;
constant ADR_VRAM	:integer	:=2;
constant ADR_ERAM	:integer	:=3;
constant ADR_TRAM	:integer	:=4;
signal	TXW_BASE	:std_logic_vector(15 downto 0);
signal	TXW_OFFSET	:std_logic_vector(15 downto 0);
signal	TXW_SUM		:std_logic_vector(15 downto 0);
signal	TXW_SELV	:std_logic;
signal	IO5c		:std_logic_vector(7 downto 0);
signal	IO70		:std_logic_vector(7 downto 0);
signal	IO71		:std_logic_vector(7 downto 0);
signal	G_RAMSELb	:integer range 0 to 3;
signal	GVAM		:std_logic;
signal	GAM			:std_logic;
signal	TRAMSEL		:std_logic;
constant	TVRMODE		:std_logic	:='0';	--A PC-8801FH has no port 38h.
signal	IOWRn		:std_logic;
signal	lWRn		:std_logic;
signal	TXTWINENb	:std_logic;
signal	extsel		:std_logic_vector(7 downto 0);
signal	extidx		:std_logic_vector(5 downto 0);
signal	extwe		:std_logic;
signal	extre		:std_logic;
signal	extbank		:std_logic;
signal	extren		:std_logic;
signal	extwen		:std_logic;
signal	jbank		:std_logic_vector(4 downto 0);
signal	jshow		:std_logic;
signal	jrd			:std_logic;

begin

	IOWRn<=CPU_IORQn or CPU_WRn;
	
	RMODE<=P31_RMODE;
	MMODE<=P31_MMODE;
	ROM4SEL<=P32_ROM4SEL;
	TMODE<=P32_TMODE;
	GAM<=P35_GAM;
	
	process(clk,rstn)begin
		if(rstn='0')then
			IEROMn<='1';
			TXWADR<=x"00";
			G_RAMSELb<=3;
			GVAM<='0';
			extre<='0';
			extwe<='0';
			extsel<=(others=>'0');
			jbank<=(others=>'0');
			jshow<='0';
		elsif(clk' event and clk='1')then
		 if(DIRSet='1')then
			IEROMn<=DIR(0);
			TXWADR<=DIR(8 downto 1);
			G_RAMSELb<=conv_integer(DIR(10 downto 9));
			GVAM<=DIR(11);
			extre<=DIR(12);
			extwe<=DIR(13);
			extsel<=DIR(22 downto 19) & DIR(17 downto 14);
			lWRn<=DIR(18);
			jbank<=DIR(27 downto 23);
			jshow<=DIR(28);
		 elsif(HOLD='0' and ce='1')then
			if(IOWRn='0')then
				case CPU_ADR(7 downto 0) is
				when x"32" =>
					GVAM<=CPU_WDAT(6);
					if(CPU_WDAT(6)='1')then
						G_RAMSELb<=3;
					end if;
				-- the plane select is ignored while the extended access mode (32h bit 6) is on
				when x"5c" =>
					if(GVAM='0')then
						G_RAMSELb<=0;
					end if;
				when x"5d" =>
					if(GVAM='0')then
						G_RAMSELb<=1;
					end if;
				when x"5e" =>
					if(GVAM='0')then
						G_RAMSELb<=2;
					end if;
				when x"5f" =>
					if(GVAM='0')then
						G_RAMSELb<=3;
					end if;
				when x"70" =>
					TXWADR<=CPU_WDAT;
				when x"71" =>
					IEROMn<=CPU_WDAT(0);
				when x"78" =>
					if(lWRn='1')then
						TXWADR<=TXWADR+1;
					end if;
				when x"e2" =>
					if(EXTTYPE="00")then
						extre<='0';
						extwe<='0';
					else
						extre<=CPU_WDAT(0);
						extwe<=CPU_WDAT(4);
					end if;
				when x"e3" =>
					if(EXTTYPE="00")then
						extsel<=(others=>'0');
					else
						extsel<=CPU_WDAT;
					end if;
				when x"f0" =>
					if(CPU_WDAT(7 downto 5)="000")then
						jbank<=CPU_WDAT(4 downto 0);
					else
						jbank<=(others=>'0');
					end if;
				when x"f1" =>
					if(CPU_WDAT=x"00")then
						jshow<='1';
					else
						jshow<='0';
					end if;
				when others=>
				end case;
			end if;
			lWRn<=IOWRn;
		 end if;
		end if;
	end process;
	
	G_EXTMODE<=GVAM;
	REG<=jshow & jbank & extsel(7 downto 4) & lWRn & extsel(3 downto 0) & extwe & extre & GVAM & conv_std_logic_vector(G_RAMSELb,2) & TXWADR & IEROMn;
	TXW_BASE<=TXWADR & x"00";
	TXW_OFFSET<=x"0" & "00" & CPU_ADR(9 downto 0);
	TXW_SUM<=TXW_BASE+TXW_OFFSET;
	TXW_SELV<='1' when TXW_SUM(15 downto 14)="11" else '0';
	IO70<=TXWADR;

	TXTWINENb<='1' when RMODE='0' and MMODE='0' and CPU_ADR(15 downto 10)="100000" else '0';
	TXTWINEN<=TXTWINENb;

	extbank<=	'1' when EXTTYPE="10" else
				'1' when EXTTYPE="01" and extsel(3 downto 2)="00" else
				'1' when EXTTYPE="11" and extsel(7 downto 6)="00" and extsel(3)='0' else
				'0';
	--Bank in the 2MB at ADDR_EXTRAM, 32KB each.
	extidx<=	'0' & extsel(5 downto 4) & extsel(2 downto 0) when EXTTYPE="11" else
				"00" & extsel(3 downto 0);
	extren<=extre and extbank;
	extwen<=extwe and extbank;

	jrd<='1' when JISYO_EN='1' and jshow='1' and CPU_ADR(15 downto 14)="11" and CPU_MREQn='0' and CPU_RDn='0' else '0';
	JISYO_RD<=jrd;

	TRAMSEL<=	'1' when GVAM='0' and G_RAMSELb=3 else
				'1' when GVAM='1' and GAM='0' else
				'0';
	RAM_ADRF<=	
				ADDR_KANJI1(27 downto 17) & KNJ1_ADR when KNJ1_RD='1' else		--Kanji1 ROM
				ADDR_KANJI2(27 downto 17) & KNJ2_ADR when KNJ2_RD='1' else		--Kanji2 ROM
				ADDR_JISYO(27 downto 19) & jbank & CPU_ADR(13 downto 0) when jrd='1' else	--dictionary ROM
				ADDR_EXTRAM(27 downto 21) & extidx & CPU_ADR(14 downto 0) when CPU_ADR(15)='0' and extren='1' and CPU_RDn='0' else	--ext ram(read)
				ADDR_EXTRAM(27 downto 21) & extidx & CPU_ADR(14 downto 0) when CPU_ADR(15)='0' and extwen='1' and CPU_WRn='0' else	--ext ram(write)
				ADDR_BACKRAM(27 downto 15) & CPU_ADR(14 downto 0) when CPU_ADR(15)='0' and CPU_WRn='0' else	--write ram when rom assigned
				ADDR_GVRAM(27 downto 15) & TXW_SUM(13 downto 0) & '0' when TXTWINENb='1' and TXW_SELV='1' else	--text window(VRAM area)
				ADDR_MAINRAM(27 downto 16) & TXW_SUM when TXTWINENb='1' else		--text window
				ADDR_N88_4_0(27 downto 15) & ROM4SEL & CPU_ADR(12 downto 0) when RMODE='0' and MMODE='0' and IEROMn='0' and CPU_ADR(15 downto 13)="011" else	--4th ROM
				ADDR_N88(27 downto 16) & RMODE & CPU_ADR(14 downto 0) when CPU_ADR(15)='0' and MMODE='0' else	--N88 or N80 BASIC
				ADDR_MAINRAM(27 downto 14) & CPU_ADR(13 downto 0) when CPU_ADR(15 downto 14)="10" else	--MAIN RAM
				ADDR_GVRAM(27 downto 15) & CPU_ADR(13 downto 0) & '0' when CPU_ADR(15 downto 14)="11" else	--VRAM
				ADDR_MAINRAM(27 downto 16) & CPU_ADR;	--MAIN RAM
	
	ADRSEL<=	
				ADR_ROM		when jrd='1' else
				ADR_TRAM 	when TRAMSEL='1' and TMODE='0' and HS='1' and CPU_ADR(15 downto 12)=x"F" else
				ADR_VRAM		when CPU_ADR(15 downto 14)="11" else
				ADR_RAM		when CPU_ADR(15)='0' and extren='1' and CPU_WRn='1' else
				ADR_ROM		when MMODE='0' and CPU_ADR(15)='0' and CPU_WRn='1' else
				ADR_RAM;
	
	ALUOE<=	'1' when CPU_MREQn='0' and CPU_RDn='0' and ADRSEL=ADR_VRAM and GVAM='1' and GAM='1' else '0';

	ALUME<=	'1' when CPU_MREQn='0' and CPU_RDn='0' and ADRSEL=ADR_VRAM and GVAM='1' and GAM='0' else
			'1' when CPU_MREQn='0' and CPU_RDn='0' and ADRSEL=ADR_VRAM and GVAM='0' else --and G_RAMSELb=3 else
			'0';
	
	ALURE<=	'1' when CPU_MREQn='0' and CPU_RDn='0' and ADRSEL=ADR_VRAM and GVAM='1' and GAM='1' else
--			'1' when CPU_MREQn='0' and CPU_RDn='0' and ADRSEL=ADR_VRAM and GVAM='0' and G_RAMSELb/=3 else
			'0';
	
	GADR_MSEL<=	'1' when CPU_MREQn='0' and ADRSEL=ADR_VRAM and GVAM='0' and G_RAMSELb=3 else
				'1' when CPU_MREQn='0' and ADRSEL=ADR_VRAM and GVAM='1' and GAM='0' else
				'0';
	
	
	RAM_CE		<=not CPU_MREQn when ADRSEL=ADR_VRAM or ADRSEL=ADR_ROM or ADRSEL=ADR_RAM else '0';
	TRAM_CE		<=not CPU_MREQn when ADRSEL=ADR_TRAM and TVRMODE='0' else '0';
	TVRAM_CE	<=not CPU_MREQn when ADRSEL=ADR_TRAM and TVRMODE='1' else '0';
	
	RAM_ADR<=RAM_ADRF(addrwidth-1 downto 0);
	TRAM_ADR<=CPU_ADR(11 downto 0);
	TVRAM_ADR<=CPU_ADR(11 downto 0);
	
	G_RAMSEL<=	3 when (GVAM='1' and GAM='0') else
				3 when TXTWINENb='1' and TXW_SELV='1' else	--TXTWINDOW
				G_RAMSELb;
	
	G_PLANESEL<='0' when G_RAMSELb=3 else '1';

	IO5c<=	"11111001" when G_RAMSELb=0 else
			"11111010" when G_RAMSELb=1 else
			"11111100" when G_RAMSELb=2 else
			"11111000";
	
	IO71<=	"1111111" & IEROMn;
	
	process(CPU_ADR,CPU_IORQn,CPU_RDn,IO5c,IO70,IO71,extwe,extre,extsel,extbank,EXTTYPE)begin
		if(CPU_IORQn='1' or CPU_RDn='1')then
			CPU_RDAT<=(others=>'1');
			CPU_OE<='0';
		else
			case CPU_ADR(7 downto 0) is
			when x"5c" =>
				CPU_RDAT<=IO5c;
				CPU_OE<='1';
			when x"70" =>
				CPU_RDAT<=IO70;
				CPU_OE<='1';
			when x"71" =>
				CPU_RDAT<=IO71;
				CPU_OE<='1';
			when x"e2" =>
				if(extbank='1')then
					CPU_RDAT<="111" & not extwe & "111" & not extre;
					CPU_OE<='1';
				else
					CPU_RDAT<=(others=>'1');
					CPU_OE<='0';
				end if;
			when x"e3" =>
				if(extbank='1')then
					if(EXTTYPE="11")then
						CPU_RDAT<=extsel;
					else
						CPU_RDAT<="1111" & extsel(3 downto 0);
					end if;
					CPU_OE<='1';
				else
					CPU_RDAT<=(others=>'1');
					CPU_OE<='0';
				end if;
			when others=>
				CPU_RDAT<=(others=>'1');
				CPU_OE<='0';
			end case;
		end if;
	end process;
			
	
end MAIN;


