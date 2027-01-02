LIBRARY	IEEE,work;
	USE	IEEE.STD_LOGIC_1164.ALL;
	USE IEEE.STD_LOGIC_ARITH.ALL;
	USE	IEEE.STD_LOGIC_UNSIGNED.ALL;
	USE	WORK.addressmap_pkg.ALL;
	
entity PC88MiSTer is
generic(
	SYSCLK		:integer	:=18973;		--kHz
	SYSCLK_HZ	:integer	:=18973214;	--Hz, for the counts that add up over time (RTC, 600Hz)
	VIDCLK		:integer	:=75892;		--kHz
	RAMCLK		:integer	:=75892;		--kHz
	USE_OPN		:integer	:=5;
	RAMAWIDTH	:integer	:=24;
	RAMCAWIDTH	:integer	:=9	
);
port(
	clk21m		:in std_logic;
	rclk			:in std_logic;
	emuclk		:in std_logic;
	plllocked	:in std_logic;

	sysrtc	:in std_logic_vector(64 downto 0);
	
	LOADER_ADR	:in std_logic_vector(19 downto 0);	-- bit 19: dictionary ROM
	LOADER_WDAT	:in std_logic_vector(7 downto 0);
	LOADER_OE	:in std_logic;
	LOADER_WR	:in std_logic;
	LOADER_ACK	:out std_logic;
	LOADER_DONE	:in std_logic;
	--'1' when a 512KB dictionary ROM of the MA was loaded. Set by
	--the loader on clk21m before boot.rom, while the CPU is still held in reset.
	JISYO_EN	:in std_logic := '0';
	--RAM type from the OSD (clk21m): "00" Fx, "01" Mx, "10" 512KB, "11" 1MB (RAMFILL, RAMTYPECTL)
	RAMTYPE		:in std_logic_vector(1 downto 0) := "00";
	
	-- SD-RAM ports
	pMemCke     : out std_logic;                        -- SD-RAM Clock enable
	pMemCs_n    : out std_logic;                        -- SD-RAM Chip select
	pMemRas_n   : out std_logic;                        -- SD-RAM Row/RAS
	pMemCas_n   : out std_logic;                        -- SD-RAM /CAS
	pMemWe_n    : out std_logic;                        -- SD-RAM /WE
	pMemUdq     : out std_logic;                        -- SD-RAM UDQM
	pMemLdq     : out std_logic;                        -- SD-RAM LDQM
	pMemBa1     : out std_logic;                        -- SD-RAM Bank select address 1
	pMemBa0     : out std_logic;                        -- SD-RAM Bank select address 0
	pMemAdr     : out std_logic_vector(12 downto 0);    -- SD-RAM Address
	pMemDat     : inout std_logic_vector(15 downto 0);  -- SD-RAM Data

	-- PS/2 keyboard ports
	pPs2Clkin	: in std_logic;
	pPs2Clkout	: out std_logic;
	pPs2Datin 	: in std_logic;
	pPs2Datout	: out std_logic;

	-- PS/2 mouse
	ps2_mouse	: in std_logic_vector(24 downto 0);

	-- Joystick ports (Port_A, Port_B)
	pJoyA		: inout std_logic_vector( 5 downto 0);
	pJoyB		: inout std_logic_vector( 5 downto 0);
	pStrA		: out std_logic;
	pStrB		: out std_logic;
	
	--MiSTer port
	mist_mounted	:in std_logic_vector(3 downto 0);	--SRAM & HDD & FDD1 &FDD0
	mist_readonly	:in std_logic_vector(3 downto 0);
	mist_imgsize	:in std_logic_vector(63 downto 0);

	mist_lba		:out std_logic_vector(31 downto 0);
	mist_rd			:out std_logic_vector(3 downto 0);
	mist_wr			:out std_logic_vector(3 downto 0);
	mist_ack		:in std_logic_vector(3 downto 0);

	mist_buffaddr	:in std_logic_vector(8 downto 0);
	mist_buffdout	:in std_logic_vector(7 downto 0);
	mist_buffdin	:out std_logic_vector(7 downto 0);
	mist_buffwr		:in std_logic;

	--Cassette (CMT) input. Port 30h is decoded in here, so its bits are brought out.
	cmt_mton		:out std_logic;						--30h bit3: motor on
	cmt_bs			:out std_logic_vector(1 downto 0);	--30h bit5: 0=CMT, bit4: 1=1200 baud
	cmt_cds			:out std_logic;						--30h bit2
	cmt_dcd			:in std_logic;						--40h bit2, a register on clk21m
	--USART clock: "00" is the RS-232C rate, "01" is 600 baud and "10" is 1200 baud.
	--Ignored unless the CPU has put the 8251 in its x16 mode.
	cmt_clk_sel		:in std_logic_vector(1 downto 0);
	--8251 mode set by the CPU: factor(7:6), length(5:4), parity enable(3), even(2), stop(1:0).
	cmt_mode		:out std_logic_vector(7 downto 0);
	

	-- FDD ports
	pFd_sync		:in std_logic_vector(1 downto 0);

    -- DIP switch, Lamp ports
	pDip        : in std_logic_vector(9 downto 0);
	pCoreConfig	: in std_logic_vector(5 downto 0);
	pNumArrow	: in std_logic	:='0';
	pLed        : out std_logic;
	pPsw		: in std_logic_vector(1 downto 0);
	pMonDbus	:out std_logic_vector(7 downto 0);

   -- Video, Audio/CMT ports
	pVideoR		: out std_logic_vector(7 downto 0);
	pVideoG		: out std_logic_vector(7 downto 0);
	pVideoB		: out std_logic_vector(7 downto 0);
	pVideoHS		: out std_logic;
	pVideoVS		: out std_logic;
	pVideoEn	: out std_logic;
	pVideoClk	: out std_logic;
	pVideo24k	: out std_logic;	-- 1:24kHz or 15kHz timing (taken at reset)
	pSndL			: out std_logic_vector(15 downto 0);
	pSndR			: out std_logic_vector(15 downto 0);
	
	-- COM(RS-232C) port
	pCOM_TxD	:out std_logic;
	pCOM_RxD	:in std_logic;
	pCOM_CTS	:in std_logic;
	pCOM_RTS	:out std_logic;

	-- A real keyboard on the user port (SNAC)
	pSnacKbEn	:in std_logic	:='0';
	pSnacKbRxd	:in std_logic	:='1';
	
	rstn		:in std_logic
);
end PC88MiSTer;

architecture MAIN of PC88MiSTer is
component SDRAMCde0cvDEMU2
	generic(
		CAWIDTH			:integer	:=10;
		AWIDTH			:integer	:=25;
		CLKMHZ			:integer	:=82;			--MHz
		REFCYC			:integer	:=64000/8192	--usec
	);
	port(
		-- SDRAM PORTS
		PMEMCKE			: OUT	STD_LOGIC;							-- SD-RAM CLOCK ENABLE
		PMEMCS_N		: OUT	STD_LOGIC;							-- SD-RAM CHIP SELECT
		PMEMRAS_N		: OUT	STD_LOGIC;							-- SD-RAM ROW/RAS
		PMEMCAS_N		: OUT	STD_LOGIC;							-- SD-RAM /CAS
		PMEMWE_N		: OUT	STD_LOGIC;							-- SD-RAM /WE
		PMEMUDQ			: OUT	STD_LOGIC;							-- SD-RAM UDQM
		PMEMLDQ			: OUT	STD_LOGIC;							-- SD-RAM LDQM
		PMEMBA1			: OUT	STD_LOGIC;							-- SD-RAM BANK SELECT ADDRESS 1
		PMEMBA0			: OUT	STD_LOGIC;							-- SD-RAM BANK SELECT ADDRESS 0
		PMEMADR			: OUT	STD_LOGIC_VECTOR( 12 DOWNTO 0 );	-- SD-RAM ADDRESS
		PMEMDAT			: INOUT	STD_LOGIC_VECTOR( 15 DOWNTO 0 );	-- SD-RAM DATA

		CPUADR			:in std_logic_vector(AWIDTH-1 downto 0);
		CPURDAT			:out std_logic_vector(7 downto 0);
		CPUWDAT			:in std_logic_vector(7 downto 0);
		CPUWR			:in std_logic;
		CPURD			:in std_logic;
		CPURDV2			:in std_logic;
		CPUWAIT			:out std_logic;
		CPUCLK			:out std_logic;
		CPURSTn			:out std_logic;
		MRAMDAT			:out std_logic_vector(7 downto 0);
		
		SUBADR			:in std_logic_vector(AWIDTH-1 downto 0);
		SUBRDAT			:out std_logic_vector(7 downto 0);
		SUBWDAT			:in std_logic_vector(7 downto 0);
		SUBWR			:in std_logic;
		SUBRD			:in std_logic;
		SUBWAIT			:out std_logic;
		SUBCLK			:out std_logic;
		SUBCE_R			:out std_logic;
		SUBCE_F			:out std_logic;
		CPUCE_R			:out std_logic;
		CPUCE_F			:out std_logic;

		ALURD0			:out std_logic_vector(7 downto 0);
		ALURD1			:out std_logic_vector(7 downto 0);
		ALURD2			:out std_logic_vector(7 downto 0);
		VRAMRSEL		:in integer range 0 to 3;
		
		ALUCWD			:out std_logic_vector(7 downto 0);
		ALUWD0			:in std_logic_vector(7 downto 0);
		ALUWD1			:in std_logic_vector(7 downto 0);
		ALUWD2			:in std_logic_vector(7 downto 0);
		VRAMWE			:in std_logic_vector(3 downto 0);
		
		VIDADR			:in std_logic_vector(AWIDTH-1 downto 0);
		VIDDAT0			:out std_logic_vector(7 downto 0);
		VIDDAT1			:out std_logic_vector(7 downto 0);
		VIDDAT2			:out std_logic_vector(7 downto 0);
		VIDRD			:in std_logic;
		VIDWAIT			:out std_logic;
		
		FDEADR			:in std_logic_vector(AWIDTH-1 downto 0)	:=(others=>'0');
		FDEREQ			:in std_logic								:='0';
		FDEWR				:in std_logic								:='0';
		FDERDAT			:out std_logic_Vector(15 downto 0);
		FDEWDAT			:in std_logic_vector(15 downto 0)	:=(others=>'0');
		FDEACK			:out std_logic;
		
		FECADR			:in std_logic_vector(AWIDTH-1 downto 0)	:=(others=>'0');
		FECREQ			:in std_logic								:='0';
		FECWR				:in std_logic								:='0';
		FECRDAT			:out std_logic_vector(15 downto 0);
		FECWDAT			:in std_logic_vector(15 downto 0)	:=(others=>'0');
		FECACK			:out std_logic;
		
		SNDADR			:in std_logic_vector(AWIDTH-1 downto 0);
		SNDREQ			:in std_logic;
		SNDWR			:in std_logic;
		SNDRDAT			:out std_logic_vector(7 downto 0);
		SNDWDAT			:in std_logic_vector(7 downto 0);
		SNDACK			:out std_logic;
		SNDH_Ln			:in std_logic;
				
		monout			:out std_logic_vector(7 downto 0);
		
		CLOCKM			:in std_logic;
		
		memclk			:in std_logic;
		rstn			:in std_logic
	);
end component;

component memorymaps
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
	
	KNJ1_ADR	:in std_logic_vector(16 downto 0);
	KNJ1_RD		:in std_logic;
	
	KNJ2_ADR	:in std_logic_vector(16 downto 0);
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
	G_PLANESEL	:out std_logic;
	ALUOE		:out std_logic;
	ALUME		:out std_logic;
	ALURE		:out std_logic;
	GADR_MSEL	:out std_logic;
	
	EXTTYPE		:in std_logic_vector(1 downto 0);
	JISYO_EN	:in std_logic;
	JISYO_RD	:out std_logic;
	HS			:in std_logic;

	P31_RMODE	:in std_logic;
	P31_MMODE	:in std_logic;
	P32_ROM4SEL	:in std_logic_vector(1 downto 0);
	P32_TMODE	:in std_logic;
	P35_GAM		:in std_logic;

	clk			:in std_logic;
	rstn		:in std_logic;
	ce			:in std_logic := '1'
);
end component;

component T80a_ce
    generic(
        Mode : integer := 0 -- 0 => Z80, 1 => Fast Z80, 2 => 8080, 3 => GB
    );
    port(
        RESET_n     : in std_logic;
        CLK_n       : in std_logic;
        WAIT_n      : in std_logic;
        INT_n       : in std_logic;
        NMI_n       : in std_logic;
        BUSRQ_n     : in std_logic;
        M1_n        : out std_logic;
        MREQ_n      : out std_logic;
        IORQ_n      : out std_logic;
        RD_n        : out std_logic;
        WR_n        : out std_logic;
        RFSH_n      : out std_logic;
        HALT_n      : out std_logic;
        BUSAK_n     : out std_logic;
        A           : out std_logic_vector(15 downto 0);
        D           : inout std_logic_vector(7 downto 0);
        DOUT        : out std_logic_vector(7 downto 0);
        CE_R        : in std_logic;
        CE_F        : in std_logic
    );
end component;

component RAMCLR
generic(
	ADRWIDTH	:integer	:=18;
	ENDADR		:std_logic_vector(19 downto 0)	:=x"10000"
);
port(
	RAM_ADR		:out std_logic_vector(ADRWIDTH-1 downto 0);
	RAM_WDAT	:out std_logic_vector(7 downto 0);
	RAM_OE		:out std_logic;
	RAM_WR		:out std_logic;
	RAM_BUSY	:in std_logic;
	
	done		:out std_logic;

	clk			:in std_logic;
	rstn		:in std_logic
);
end component;

component TEXTRAM
	GENERIC
	(
		DWIDTH		: integer := 8;
		AWIDTH		: integer := 12
	);
	PORT
	(
		address_a		: IN STD_LOGIC_VECTOR (AWIDTH-1 DOWNTO 0);
		address_b		: IN STD_LOGIC_VECTOR (AWIDTH-1 DOWNTO 0);
		clock		: IN STD_LOGIC  := '1';
		data_a		: IN STD_LOGIC_VECTOR (DWIDTH-1 DOWNTO 0);
		data_b		: IN STD_LOGIC_VECTOR (DWIDTH-1 DOWNTO 0);
		wren_a		: IN STD_LOGIC  := '0';
		wren_b		: IN STD_LOGIC  := '0';
		q_a		: OUT STD_LOGIC_VECTOR (DWIDTH-1 DOWNTO 0);
		q_b		: OUT STD_LOGIC_VECTOR (DWIDTH-1 DOWNTO 0);
		ce_a		: IN STD_LOGIC  := '1';
		ce_b		: IN STD_LOGIC  := '1'
	);
END component;

component CRTCP
port(
	IORQn		:in std_logic;
	WRn			:in std_logic;
	ADR			:in std_logic_vector(7 downto 0);
	WDAT		:in std_logic_vector(7 downto 0);
	PALEN		:in std_logic	:='1';
	
	TRAM_ADR	:out std_logic_vector(13 downto 0);
	TRAM_DAT	:in std_logic_vector(8 downto 0);
	
	GRAMADR		:out std_logic_vector(13 downto 0);
	GRAMRD		:out std_logic;
	GRAMWAIT	:in std_logic;
	GRAMDAT0	:in std_logic_vector(7 downto 0);
	GRAMDAT1	:in std_logic_vector(7 downto 0);
	GRAMDAT2	:in std_logic_vector(7 downto 0);
	
	ROUT		:out std_logic_vector(2 downto 0);
	GOUT		:out std_logic_vector(2 downto 0);
	BOUT		:out std_logic_vector(2 downto 0);
	VIDEN		:out std_logic;
	
	HSYNC		:out std_logic;
	VSYNC		:out std_logic;
	
	HMODE		:in std_logic;		-- 1:80chars 0:40chars
	VMODE		:in std_logic;		-- 1:25lines 0:20lines
	PMODE		:in std_logic;		-- 1:512 colors 0:8 colors
	TXTMODE		:in std_logic;
	
	GRAPHEN		:in std_logic;
	LOWRES		:in std_logic;
	GCOLOR		:in std_logic;

	MONOEN		:in std_logic_vector(2 downto 0);
	TXTEN		:in std_logic;
	CRTCEN		:in std_logic;
	REVERSE		:in std_logic;

	CURL		:in std_logic_vector(5 downto 0);
	CURC		:in std_logic_vector(6 downto 0);
	CURE		:in std_logic;
	CURM		:in std_logic;
	CBLINK		:in std_logic;

	VRTC		:out std_logic;
	HRTC		:out std_logic;
	CURVMODE	:out std_logic;

	FRAMWADR	:in std_logic_Vector(12 downto 0);
	FRAMWDAT	:in std_logic_vector(7 downto 0);
	FRAMWR	:in std_logic;
	FRAM8WR	:in std_logic	:='0';

	gclk		:out std_logic;
	CE3			:out std_logic;
	cpuclk		:in std_logic;
	cpuce		:in std_logic := '1';
	clk			:in std_logic;
	rstn		:in std_logic;

	VT24		:in std_logic	:='0';
	VT15		:in std_logic	:='0';
	TXT16		:in std_logic	:='1';
	CTYPE		:in std_logic_vector(1 downto 0)	:="11";
	SETL		:in std_logic_vector(5 downto 0)	:=(others=>'0');
	SETR		:in std_logic_vector(4 downto 0)	:=(others=>'0');
	SETV		:in std_logic_vector(2 downto 0)	:=(others=>'0');
	SETVR		:in std_logic_vector(8 downto 0)	:=(others=>'0');
	SETH		:in std_logic_vector(6 downto 0)	:="1001110";
	SETZ		:in std_logic_vector(4 downto 0)	:="11000";
	SETOK		:in std_logic	:='0';
	TSET		:out std_logic_vector(18 downto 0);
	TLINE		:out std_logic_vector(6 downto 0)
);
end component;

component CRTCREGS
generic(
	DATADR	:std_logic_vector(7 downto 0)	:=x"50";
	CMDADR	:std_logic_vector(7 downto 0)	:=x"51"
);
port(
	ADR		:in std_logic_vector(7 downto 0);
	IORQn	:in std_logic;
	WRn		:in std_logic;
	RDn		:in std_logic;
	DATIN	:in std_logic_vector(7 downto 0);
	DATOUT	:out std_logic_vector(7 downto 0);
	DATOE	:out std_logic;

	CURL	:out std_logic_vector(5 downto 0);
	CURC	:out std_logic_vector(6 downto 0);
	CURE	:out std_logic;
	CURM	:out std_logic;
	CBLINK	:out std_logic;
	VMODE	:out std_logic;
	CRTCen	:out std_logic;
	REVERSE	:out std_logic;
	DMAMODE	:out std_logic;
	H		:out std_logic_vector(6 downto 0);	--Horizontal characters
	B		:out std_logic_vector(1 downto 0);	--Cursor blink
	L		:out std_logic_vector(5 downto 0);	--Vertical Characters
	S		:out std_logic;						--??
	C		:out std_logic_vector(1 downto 0);	--??
	R		:out std_logic_vector(4 downto 0);	--Character height
	V		:out std_logic_vector(2 downto 0);	--Vertical porch
	Z		:out std_logic_vector(4 downto 0);	--Horizontal porch
	AT1		:out std_logic;						--??
	AT0		:out std_logic;						--Color
	SC		:out std_logic;						--??
	ATTR	:out std_logic_vector(4 downto 0);	--Attribute length

	SETL	:out std_logic_vector(5 downto 0);
	SETR	:out std_logic_vector(4 downto 0);
	SETV	:out std_logic_vector(2 downto 0);
	SETVR	:out std_logic_vector(8 downto 0);
	SETH	:out std_logic_vector(6 downto 0);
	SETZ	:out std_logic_vector(4 downto 0);
	SETOK	:out std_logic;
	CRTRST	:out std_logic;
	CMDTOG	:out std_logic;
	DU		:in std_logic;
	
	mon0	:out std_logic_vector(7 downto 0);
	mon1	:out std_logic_vector(7 downto 0);
	mon2	:out std_logic_vector(7 downto 0);
	mon3	:out std_logic_vector(7 downto 0);
	mon4	:out std_logic_vector(7 downto 0);

	clk		:in std_logic;
	rstn	:in std_logic;
	ce		:in std_logic
);
end component;

component GraphALU
port(
	CS		:in std_logic;
	RDn		:in std_logic;
	RDDAT0	:in std_logic_vector(7 downto 0);
	RDDAT1	:in std_logic_vector(7 downto 0);
	RDDAT2	:in std_logic_vector(7 downto 0);
	
	WRDAT0	:out std_logic_vector(7 downto 0);
	WRDAT1	:out std_logic_vector(7 downto 0);
	WRDAT2	:out std_logic_vector(7 downto 0);
	WEBIT	:out std_logic_vector(2 downto 0);
	
	CPUWD	:in std_logic_vector(7 downto 0);
	CPURD	:out std_logic_vector(7 downto 0);
	
	ALU0	:in std_logic_vector(1 downto 0);
	ALU1	:in std_logic_vector(1 downto 0);
	ALU2	:in std_logic_vector(1 downto 0);
	
	GDM		:in std_logic_vector(1 downto 0);
	
	PLN		:in std_logic_vector(2 downto 0);

	GVAM	:in std_logic;
	GAM		:in std_logic;
	NSEL	:in integer range 0 to 3;

	PKIND	:in std_logic_vector(33 downto 0)	:=(others=>'0');
	LASTDo0	:out std_logic_vector(7 downto 0);
	LASTDo1	:out std_logic_vector(7 downto 0);
	LASTDo2	:out std_logic_vector(7 downto 0);

	clk		:in std_logic;
	rstn	:in std_logic
);
end component;

component trammaps
generic(
	awidth	:integer	:=25
);
port(
	VADR		:in std_logic_vector(15 downto 0);
	
	RAM_ADR		:out std_logic_vector(awidth-1 downto 0)
);
end component;

component IO_RD
generic(
	IOADR	:in std_logic_vector(7 downto 0)	:=x"00"
);
port(
	ADR		:in std_logic_vector(7 downto 0);
	IORQn	:in std_logic;
	RDn		:in std_logic;
	DAT		:out std_logic_vector(7 downto 0);
	OUTE	:out std_logic;
	
	bit7	:in std_logic;
	bit6	:in std_logic;
	bit5	:in std_logic;
	bit4	:in std_logic;
	bit3	:in std_logic;
	bit2	:in std_logic;
	bit1	:in std_logic;
	bit0	:in std_logic
);
end component;

component IO_WRS
generic(
	IOADR	:in std_logic_vector(7 downto 0)	:=x"00"
);
port(
	ADR		:in std_logic_vector(7 downto 0);
	IORQn	:in std_logic;
	WRn		:in std_logic;
	DAT		:in std_logic_vector(7 downto 0);
	
	bit7	:out std_logic;
	bit6	:out std_logic;
	bit5	:out std_logic;
	bit4	:out std_logic;
	bit3	:out std_logic;
	bit2	:out std_logic;
	bit1	:out std_logic;
	bit0	:out std_logic;

	clk		:in std_logic;
	rstn	:in std_logic;
	ce		:in std_logic := '1'
);
end component;

component IO_RWS
generic(
	IOADR	:in std_logic_vector(7 downto 0)	:=x"00"
);
port(
	ADR		:in std_logic_vector(7 downto 0);
	IORQn	:in std_logic;
	RDn		:in std_logic;
	WRn		:in std_logic;
	DATIN	:in std_logic_vector(7 downto 0);
	DATOUT	:out std_logic_vector(7 downto 0);
	DATOE	:out std_logic;
	
	bit7	:out std_logic;
	bit6	:out std_logic;
	bit5	:out std_logic;
	bit4	:out std_logic;
	bit3	:out std_logic;
	bit2	:out std_logic;
	bit1	:out std_logic;
	bit0	:out std_logic;

	clk		:in std_logic;
	rstn	:in std_logic;
	ce		:in std_logic := '1'
);
end component;

component M1WAIT
port(
	M1n		:in std_logic;
	MREQn	:in std_logic;
	OTHERWAIT	:in std_logic;
	en		:in std_logic;

	WAITn	:out std_logic;

	clk		:in std_logic;
	ce_f	:in std_logic;
	rstn	:in std_logic
);
end component;

component MEMWAIT
port(
	SEL		:in std_logic;
	SDWAIT	:in std_logic;
	OTHERWAIT	:in std_logic;
	en		:in std_logic;

	WAITn	:out std_logic;

	clk		:in std_logic;
	ce_f	:in std_logic;
	rstn	:in std_logic
);
end component;

component SUBMEM
generic(
	AWIDTH	:integer	:=25
);
port(
	ADR		:in std_logic_vector(AWIDTH-1 downto 0);
	WR		:in std_logic;
	WDAT	:in std_logic_vector(7 downto 0);
	RDAT	:out std_logic_vector(7 downto 0);

	LDADR	:in std_logic_vector(12 downto 0);
	LDDAT	:in std_logic_vector(7 downto 0);
	LDWR	:in std_logic;

	clk		:in std_logic
);
end component;

component WRPOST
generic(
	AWIDTH	:integer	:=25;
	KW		:integer	:=1
);
port(
	RD		:in std_logic;
	WR		:in std_logic;
	POST	:in std_logic;
	ADR		:in std_logic_vector(AWIDTH-1 downto 0);
	WDAT	:in std_logic_vector(7 downto 0);
	WE		:in std_logic_vector(3 downto 0);
	KIND	:in std_logic_vector(KW-1 downto 0)	:=(others=>'0');
	WAITo	:out std_logic;

	oRD		:out std_logic;
	oWR		:out std_logic;
	oADR	:out std_logic_vector(AWIDTH-1 downto 0);
	oWDAT	:out std_logic_vector(7 downto 0);
	oWE		:out std_logic_vector(3 downto 0);
	oKIND	:out std_logic_vector(KW-1 downto 0);
	WAITi	:in std_logic;

	clk		:in std_logic;
	rstn	:in std_logic
);
end component;

component GVSWAIT
port(
	SEL		:in std_logic;
	OTHERWAIT	:in std_logic;
	FAST	:in std_logic;
	STR		:in std_logic;
	en		:in std_logic;

	WAITn	:out std_logic;

	clk		:in std_logic;
	ce_f	:in std_logic;
	rstn	:in std_logic;

	T24		:in std_logic
);
end component;

component TRAMWAIT
port(
	SEL		:in std_logic;
	RDn		:in std_logic;
	M1n		:in std_logic;
	CPUMD	:in std_logic;
	HS		:in std_logic;

	WAITn	:out std_logic;

	clk		:in std_logic;
	ce_f	:in std_logic;
	rstn	:in std_logic
);
end component;

component KNJWAIT
generic(
	N8		:integer range 0 to 3 := 3
);
port(
	SEL		:in std_logic;
	CPUMD	:in std_logic;

	WAITn	:out std_logic;

	clk		:in std_logic;
	ce_f	:in std_logic;
	rstn	:in std_logic
);
end component;

component GVWAIT
port(
	SEL		:in std_logic;
	M1W		:in std_logic;
	FAST	:in std_logic;
	en		:in std_logic;

	WAITn	:out std_logic;

	clk		:in std_logic;
	ce_f	:in std_logic;
	rstn	:in std_logic;

	VRTC	:in std_logic;
	QWAIT	:in std_logic;
	PH15	:in std_logic;
	PH24	:in std_logic;
	L200	:in std_logic;
	HRET	:in std_logic
);
end component;

component GVWQ
port(
	SEL		:in std_logic;
	WRn		:in std_logic;
	FAST	:in std_logic;
	en		:in std_logic;

	QWAIT	:out std_logic;

	HRTC	:in std_logic;
	VRTC	:in std_logic;

	clk		:in std_logic;
	ce_f	:in std_logic;
	rstn	:in std_logic
);
end component;

component cdc_sync2
port(
	d		:in std_logic;
	q		:out std_logic;

	clk		:in std_logic
);
end component;

component RAMFILL
port(
	CMD		:in std_logic;
	CTYPE	:in std_logic_vector(1 downto 0);
	RAM_WAIT	:in std_logic;

	ADR		:out std_logic_vector(22 downto 0);
	WDAT	:out std_logic_vector(7 downto 0);
	WR		:out std_logic;
	OE		:out std_logic;

	SADR	:out std_logic_vector(13 downto 0);
	SWDAT	:out std_logic_vector(7 downto 0);
	SWR		:out std_logic;

	DONE	:out std_logic;
	RTYPE	:out std_logic_vector(1 downto 0);

	clk		:in std_logic;
	rstn	:in std_logic
);
end component;

component RAMTYPECTL
port(
	OSDTYPE	:in std_logic_vector(1 downto 0);
	LDONE	:in std_logic;
	CPURSTN	:in std_logic;
	FILLDONE	:in std_logic;

	START	:out std_logic;
	CTYPE	:out std_logic_vector(1 downto 0);
	BUSY	:in std_logic;
	ACKD	:in std_logic;

	RELOK	:out std_logic;

	clk		:in std_logic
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
	b_rstn	:in std_logic
);
end component;

component sdrbridge
generic(
	AWIDTH	:integer	:=25;
	ADRREAD	:boolean	:=false
);
port(
	ADR		:in std_logic_vector(AWIDTH-1 downto 0);
	RD		:in std_logic;
	WR		:in std_logic;
	WDAT	:in std_logic_vector(15 downto 0);
	RDAT	:out std_logic_vector(15 downto 0);
	WAITo	:out std_logic;

	REQ		:out std_logic;
	REQADR	:out std_logic_vector(AWIDTH-1 downto 0);
	REQWR	:out std_logic;
	REQWDAT	:out std_logic_vector(15 downto 0);
	ACK		:in std_logic;
	ACKRDAT	:in std_logic_vector(15 downto 0);

	clk		:in std_logic;
	rstn	:in std_logic
);
end component;

component FMWAIT
port(
	SEL		:in std_logic;
	IORQn	:in std_logic;
	RDn		:in std_logic;
	WRn		:in std_logic;
	en		:in std_logic;

	WAITn	:out std_logic;

	clk		:in std_logic;
	ce_f	:in std_logic;
	rstn	:in std_logic
);
end component;

component IOWAIT
port(
	IORQn	:in std_logic;
	RDn		:in std_logic;
	WRn		:in std_logic;
	
	WAITn	:out std_logic;
	
	clk		:in std_logic;
	rstn	:in std_logic
);
end component;

component TDMAREGS
generic(
	ADRTOP	:in std_logic_vector(7 downto 0)	:=x"64";
	ADRLEN	:in std_logic_vector(7 downto 0)	:=x"65";
	ADRCMD	:in std_logic_vector(7 downto 0)	:=x"68"
);
port(
	ADR		:in std_logic_vector(7 downto 0);
	IORQn	:in std_logic;
	WRn		:in std_logic;
	DAT		:in std_logic_vector(7 downto 0);
	
	TRAMTOP	:out std_logic_vector(15 downto 0);
	TRAMLEN	:out std_logic_vector(15 downto 0);
	TDMAEN	:out std_logic;
	
	clk		:in std_logic;
	rstn	:in std_logic;
	ce		:in std_logic := '1';

	RDn		:in std_logic := '1';
	RDAT	:out std_logic_vector(7 downto 0);
	ROE		:out std_logic;

	DMAREQ	:in std_logic_vector(1 downto 0) := "00";
	DMALEN	:in std_logic_vector(7 downto 0) := (others=>'0');
	DMNXA	:out std_logic_vector(15 downto 0);
	DMNXR	:out std_logic_vector(14 downto 0);
	DMRLA	:out std_logic_vector(15 downto 0);
	DMRLR	:out std_logic_vector(14 downto 0);
	DMOK	:out std_logic;
	DMWE	:out std_logic_vector(1 downto 0);
	DMCF	:out std_logic;
	DMPD	:out std_logic;
	DMSPL	:out std_logic;
	DMSPM	:out std_logic_vector(7 downto 0);
	DMSPX	:out std_logic;
	DMSPA	:out std_logic_vector(15 downto 0);
	DMRSA	:out std_logic_vector(15 downto 0);
	DMAROW	:in std_logic_vector(17 downto 0) := (others=>'1')
);
end component;

component TRAMCONV
port(
	TVRMODE		:in std_logic;
	TMODE		:in std_logic;
	SMODE		:in std_logic;
	COLOR		:in std_logic;
	ATTRCOLOR	:in std_logic;
	SPCHR		:in std_logic;
	TEXTEN		:in std_logic;
	ATTRLEN		:in std_logic_vector(4 downto 0);
	TXTLINES	:in std_logic_vector(5 downto 0);

	V1S			:in std_logic;
	VMODE		:in std_logic;
	CPUMD		:in std_logic;
	VT24		:in std_logic;
	VT15		:in std_logic;
	TSET		:in std_logic_vector(18 downto 0);
	SETH		:in std_logic_vector(6 downto 0);
	TLINE		:in std_logic_vector(6 downto 0);
	
	TADR_TOP	:in std_logic_vector(15 downto 0);

	TRAM_ADR	:out std_logic_vector(11 downto 0);
	TRAM_DAT	:in std_logic_vector(7 downto 0);
	
	MRAM_ADR	:out std_logic_vector(15 downto 0);
	MRAM_DAT	:in std_logic_vector(7 downto 0);
	MRAM_RDn	:out std_logic;
	MRAM_WAIT	:in std_logic;
	BUS_USE		:out std_logic;
	
	BUSREQn		:out std_logic;
	BUSACKn		:in std_logic;
	

	TVRAM_ADR	:out std_logic_vector(13 downto 0);
	TVRAM_WDAT	:out std_logic_vector(8 downto 0);
	TVRAM_WR	:out std_logic;
	
	VRET		:in std_logic;
	HRET		:in std_logic;
	DONE		:out std_logic;
	DMAREQ		:out std_logic_vector(1 downto 0);
	DMALEN		:out std_logic_vector(7 downto 0);
	DMAROW		:out std_logic_vector(17 downto 0);
	DMNXA		:in std_logic_vector(15 downto 0);
	DMNXR		:in std_logic_vector(14 downto 0);
	DMRLA		:in std_logic_vector(15 downto 0);
	DMRLR		:in std_logic_vector(14 downto 0);
	DMOK		:in std_logic;
	DMWE		:in std_logic_vector(1 downto 0);
	DMCF		:in std_logic;
	DMPD		:in std_logic;
	DMSPL		:in std_logic;
	DMSPM		:in std_logic_vector(7 downto 0);
	DMSPX		:in std_logic;
	DMSPA		:in std_logic_vector(15 downto 0);
	DMRSA		:in std_logic_vector(15 downto 0);
	
	CPUCE		:in std_logic;
	CRTRST		:in std_logic;
	CRTCON		:in std_logic;
	DMAON		:in std_logic;
	CRTCMD		:in std_logic;
	DU			:out std_logic;
	clk			:in std_logic;
	ce			:in std_logic;
	rstn		:in std_logic
);
end component;

component KBMAP
generic(
	CLKCYC	:integer	:=20000;
	SFTCYC	:integer	:=400
);
port(
	SCANADR	:in std_logic_vector(3 downto 0);
	SCANDAT	:out std_logic_vector(7 downto 0);
	INITDONE:out std_logic;

	KBCLKIN	:in std_logic;
	KBCLKOUT:out std_logic;
	KBDATIN	:in std_logic;
	KBDATOUT:out std_logic;
	
	KBDAT	:out std_logic_vector(7 downto 0);
	KBRX	:out std_logic;
	KBEN	:in std_logic	:='1';
	USLAYOUT:in std_logic	:='0';
	NUMARROW:in std_logic	:='0';
	
	monout	:out std_logic_vector(7 downto 0);

	clk		:in std_logic;
	rstn	:in std_logic
);
end component;

component snackbd
generic(
	SYSCLK	:integer	:=18973
);
port(
	EN		:in std_logic;
	RXD		:in std_logic;

	SCANADR	:in std_logic_vector(3 downto 0);
	SCANDAT	:out std_logic_vector(7 downto 0);

	clk		:in std_logic;
	rstn	:in std_logic
);
end component;

component kbmirror
port(
	ADR		:in std_logic_vector(7 downto 0);
	IORQn	:in std_logic;
	RDn		:in std_logic;
	DAT		:out std_logic_vector(7 downto 0);
	OE		:out std_logic;

	cclk	:in std_logic;
	crstn	:in std_logic;

	SCANADR	:out std_logic_vector(3 downto 0);
	SCANDAT	:in std_logic_vector(7 downto 0);
	INITDONE:in std_logic;

	fclk	:in std_logic;
	frstn	:in std_logic
);
end component;

component ps2mouse
port(
	clk		:in std_logic;
	reset	:in std_logic;

	strobe	:in std_logic;
	data	:out std_logic_vector(5 downto 0);

	ps2_mouse	:in std_logic_vector(24 downto 0);

	HOLD	:in std_logic	:='0';
	REL		:in std_logic	:='0';
	REG		:out std_logic_vector(65 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(65 downto 0)	:=(others=>'0')
);
end component;

component INTCONTS
generic(
	CNTADR	:std_logic_vector(7 downto 0)	:=x"e4";
	MSKADR	:std_logic_vector(7 downto 0)	:=x"e6"
);
port(
	ADR		:in std_logic_vector(7 downto 0);
	IORQn	:in std_logic;
	WRn		:in std_logic;
	RDn		:in std_logic;
	M1n		:in std_logic;
	RFRSHn	:in std_logic;
	DATIN	:in std_logic_vector(7 downto 0);
	DATOUT	:out std_logic_vector(7 downto 0);
	DATOE	:out std_logic;

	INTn	:out std_logic;
	
	INT0n	:in std_logic;
	INT1n	:in std_logic;
	INT2n	:in std_logic;
	INT3n	:in std_logic;
	INT4n	:in std_logic;
	INT5n	:in std_logic;
	INT6n	:in std_logic;
	INT7n	:in std_logic;
	
	cpuclk	:in std_logic;
	ce_r	:in std_logic;
	ce_f	:in std_logic;
	clk		:in std_logic;
	rstn	:in std_logic;
	rstnc	:in std_logic
);
end component;

component rtc4990MiSTer
generic(
	clkfreq	:integer	:=21477270;
	YEAROFF	:std_logic_vector(7 downto 0)	:=x"00"
);
port(
	DCLK	:in std_logic;
	DIN		:in std_logic;
	DOUT	:out std_logic;
	C		:in std_logic_vector(2 downto 0);
	CS		:in std_logic;
	STB		:in std_logic;
	OE		:in std_logic;

	RTCIN	:in std_logic_vector(64 downto 0);

 	sclk	:in std_logic;
	rstn	:in std_logic
);
end component;

component e8255
port(
	CSn		:in std_logic;
	RDn		:in std_logic;
	WRn		:in std_logic;
	ADR		:in std_logic_vector(1 downto 0);
	DATIN	:in std_logic_vector(7 downto 0);
	DATOUT	:out std_logic_vector(7 downto 0);
	DATOE	:out std_logic;
	
	PAi		:in std_logic_vector(7 downto 0);
	PAo		:out std_logic_vector(7 downto 0);
	PAoe	:out std_logic;
	PBi		:in std_logic_vector(7 downto 0);
	PBo		:out std_logic_vector(7 downto 0);
	PBoe	:out std_logic;
	PCHi	:in std_logic_vector(3 downto 0);
	PCHo	:out std_logic_vector(3 downto 0);
	PCHoe	:out std_logic;
	PCLi	:in std_logic_vector(3 downto 0);
	PCLo	:out std_logic_vector(3 downto 0);
	PCLoe	:out std_logic;
	
	clk		:in std_logic;
	rstn	:in std_logic;
	ce		:in std_logic := '1'
);
end component;

component KANJIROM
	generic(
	BASEADR	:std_logic_vector(7 downto 0)	:=x"e8"
);
port(
	ADR		:in std_logic_vector(7 downto 0);
	IORQn	:in std_logic;
	RDn		:in std_logic;
	WRn		:in std_logic;
	WDAT	:in std_logic_vector(7 downto 0);
	
	KNJADR	:out std_logic_vector(16 downto 0);
	KNJRD	:out std_logic;
	
	clk		:in std_logic;
	rstn	:in std_logic;
	ce		:in std_logic := '1'
);
end component;

component e8251
port(
	WRn		:in std_logic;
	RDn		:in std_logic;
	C_Dn	:in std_logic;
	CSn		:in std_logic;
	DATIN	:in std_logic_vector(7 downto 0);
	DATOUT	:out std_logic_vector(7 downto 0);
	DATOE	:out std_logic;
	
	TXD		:out std_logic;
	RxD		:in std_logic;
	
	DSRn	:in std_logic;
	DTRn	:out std_logic;
	RTSn	:out std_logic;
	CTSn	:in std_logic;
	
	TxRDY	:out std_logic;
	TxEMP	:out std_logic;
	RxRDY	:out std_logic;
	
	MODE_BAUD	:out std_logic_vector(1 downto 0);
	MODE_CLEN	:out std_logic_vector(1 downto 0);
	MODE_PEN	:out std_logic;
	MODE_PEV	:out std_logic;
	MODE_STOP	:out std_logic_vector(1 downto 0);
	
	TxCn	:in std_logic;
	RxCn	:in std_logic;
	
	clk		:in std_logic;
	rstn	:in std_logic
);
end component;

component mainport
port(
	IORQn	:in std_logic;
	RDn		:in std_logic;
	WRn		:in std_logic;
	M1n		:in std_logic;
	ADR		:in std_logic_vector(7 downto 0);
	WDAT	:in std_logic_vector(7 downto 0);
	RDAT	:out std_logic_vector(7 downto 0);
	OE		:out std_logic;
	WAITn	:out std_logic;
	FMSEL	:in std_logic	:='0';
	SB2C	:in std_logic	:='0';

	cclk	:in std_logic;
	crstn	:in std_logic;

	COM_CSn	:out std_logic;
	COM_RDn	:out std_logic;
	COM_WRn	:out std_logic;
	COM_C_Dn:out std_logic;
	COM_WDAT:out std_logic_vector(7 downto 0);
	COM_RDAT:in std_logic_vector(7 downto 0);

	FM_WDAT	:out std_logic_vector(7 downto 0);
	FM_CEN	:in std_logic	:='0';
	FM1_WRn	:out std_logic;
	FM1_RDn	:out std_logic;
	FM1_ADR	:out std_logic;
	FM1_RDAT:in std_logic_vector(7 downto 0)	:=(others=>'1');
	FM2_CSn	:out std_logic;
	FM2_WRn	:out std_logic;
	FM2_RDn	:out std_logic;
	FM2_ADR	:out std_logic_vector(1 downto 0);
	FM2_RDAT:in std_logic_vector(7 downto 0)	:=(others=>'1');

	fclk	:in std_logic;
	frstn	:in std_logic
);
end component;

component addsat
generic(
	datwidth	:integer	:=16
);
port(
	INA		:in std_logic_vector(datwidth-1 downto 0);
	INB		:in std_logic_vector(datwidth-1 downto 0);
	
	OUTQ	:out std_logic_vector(datwidth-1 downto 0);
	OFLOW	:out std_logic;
	UFLOW	:out std_logic
);
end component;

component average
generic(
	datwidth	:integer	:=16
);
port(
	INA		:in std_logic_vector(datwidth-1 downto 0);
	INB		:in std_logic_vector(datwidth-1 downto 0);
	
	OUTQ	:out std_logic_vector(datwidth-1 downto 0)
);
end component;

component SFTCLK
generic(
	SYS_CLK	:integer	:=20000;
	OUT_CLK	:integer	:=1600;
	selWIDTH :integer	:=2
);
port(
	sel		:in std_logic_vector(selWIDTH-1 downto 0);
	SFT		:out std_logic;

	clk		:in std_logic;
	rstn	:in std_logic
);
end component;

component sftgen
generic(
	maxlen	:integer	:=100
);
port(
	len		:in integer range 0 to maxlen;
	sft		:out std_logic;
	
	clk		:in std_logic;
	rstn	:in std_logic
);
end component;

component SUBunitsMiSTer
generic(
	sysclk	:integer	:=21477;		--in kHz
	memclk	:integer	:=80000;			--in kHz
	awidth	:integer	:=25
);
port(
	RAMADR			:out std_logic_vector(awidth-1 downto 0);
	RAMRDAT			:in std_logic_vector(7 downto 0);
	RAMWDAT			:out std_logic_vector(7 downto 0);
	RAMWR			:out std_logic;
	RAMRD			:out std_logic;
	RAMWAIT			:in std_logic;
	
	SUBIO_PAI		:in std_logic_vector(7 downto 0);
	SUBIO_PAO		:out std_logic_vector(7 downto 0);
	SUBIO_PBI		:in std_logic_vector(7 downto 0);
	SUBIO_PBO		:out std_logic_vector(7 downto 0);
	SUBIO_PCHI		:in std_logic_vector(3 downto 0);
	SUBIO_PCHO		:out std_logic_vector(3 downto 0);
	SUBIO_PCLI		:in std_logic_vector(3 downto 0);
	SUBIO_PCLO		:out std_logic_vector(3 downto 0);
	
	-- dmon0			:out std_logic_vector(7 downto 0);
	-- dmon1			:out std_logic_vector(7 downto 0);
	-- dmon2			:out std_logic_vector(7 downto 0);
	-- dmon3			:out std_logic_vector(7 downto 0);
	-- dmon4			:out std_logic_vector(7 downto 0);
	-- dmon5			:out std_logic_vector(7 downto 0);
	-- dmon6			:out std_logic_vector(7 downto 0);
	-- dmon7			:out std_logic_vector(7 downto 0);
	
	FD_SYNC		:in std_logic_Vector(1 downto 0);
	
	MTSAVEON		:in std_logic;
	
	mist_mounted	:in std_logic_vector(3 downto 0);	--SRAM & HDD & FDD1 &FDD0
	mist_readonly	:in std_logic_vector(3 downto 0);
	mist_imgsize	:in std_logic_vector(63 downto 0);

	mist_lba		:out std_logic_vector(31 downto 0);
	mist_rd			:out std_logic_vector(3 downto 0);
	mist_wr			:out std_logic_vector(3 downto 0);
	mist_ack		:in std_logic_vector(3 downto 0);

	mist_buffaddr	:in std_logic_vector(8 downto 0);
	mist_buffdout	:in std_logic_vector(7 downto 0);
	mist_buffdin	:out std_logic_vector(7 downto 0);
	mist_buffwr		:in std_logic;
	
	FDE_ADDR		:out std_logic_vector(22 downto 0);
	FDE_RD			:out std_logic;
	FDE_WR			:out std_logic;
	FDE_WDAT		:out std_logic_vector(15 downto 0);
	FDE_RDAT		:in std_logic_vector(15 downto 0);
	FDE_RAMWAIT		:in std_logic;
	
	FEC_ADDR		:out std_logic_vector(22 downto 0);
	FEC_RD			:out std_logic;
	FEC_WR			:out std_logic;
	FEC_WDAT		:out std_logic_vector(15 downto 0);
	FEC_RDAT		:in std_logic_vector(15 downto 0);
	FEC_RAMWAIT		:in std_logic;
	
	mondat	:out std_logic_vector(7 downto 0);
	
	EMUINITDONE		:out std_logic;
	EMULOADING		:out std_logic;
	EMUBUSY			:out std_logic;
	FDCBUSY			:out std_logic;
	MAMODE			:in std_logic;
	CPUCLK			:in std_logic;
	CE_R			:in std_logic;
	CE_F			:in std_logic;
	clk21m			:in std_logic;
	ramclk			:in std_logic;
	pclk			:in std_logic;
	vclk			:in std_logic;
	srstn			:in std_logic;
	rstn			:in std_logic
);
end component;

component  OPN
generic(
	res		:integer	:=9
);
port(
	DIN		:in std_logic_vector(7 downto 0);
	DOUT	:out std_logic_vector(7 downto 0);
	DOE		:out std_logic;
	CSn		:in std_logic;
	ADR0	:in std_logic;
	RDn		:in std_logic;
	WRn		:in std_logic;
	INTn	:out std_logic;
	
	snd		:out std_logic_vector(res-1 downto 0);
	
	PAOUT	:out std_logic_vector(7 downto 0);
	PAIN	:in std_logic_vector(7 downto 0);
	PAOE	:out std_logic;
	
	PBOUT	:out std_logic_vector(7 downto 0);
	PBIN	:in std_logic_vector(7 downto 0);
	PBOE	:out std_logic;

	clk		:in std_logic;
	cpuclk	:in std_logic;
	sft		:in std_logic;
	rstn	:in std_logic;
	cpuce	:in std_logic := '1';
	rstnc	:in std_logic
);
end component;

component OPNA
generic(
	res		:integer	:=16
);
port(
	DIN		:in std_logic_vector(7 downto 0);
	DOUT	:out std_logic_vector(7 downto 0);
	DOE		:out std_logic;
	CSn		:in std_logic;
	ADR		:in std_logic_vector(1 downto 0);
	RDn		:in std_logic;
	WRn		:in std_logic;
	INTn	:out std_logic;
	
	sndL		:out std_logic_vector(res-1 downto 0);
	sndR		:out std_logic_vector(res-1 downto 0);
	sndPSG		:out std_logic_vector(res-1 downto 0);
	
	PAOUT	:out std_logic_vector(7 downto 0);
	PAIN	:in std_logic_vector(7 downto 0);
	PAOE	:out std_logic;
	
	PBOUT	:out std_logic_vector(7 downto 0);
	PBIN	:in std_logic_vector(7 downto 0);
	PBOE	:out std_logic;
	
	RAMADDR	:out std_logic_vector(17 downto 0);
	RAMRD	:out std_logic;
	RAMWR	:out std_logic;
	RAMRDAT	:in std_logic_vector(7 downto 0);
	RAMWDAT	:out std_logic_vector(7 downto 0);
	RAMWAIT	:in std_logic;

	clk		:in std_logic;
	cpuclk	:in std_logic;
	sft		:in std_logic;
	rstn	:in std_logic;
	cpuce	:in std_logic := '1';
	rstnc	:in std_logic
);
end component;

component JT03 
	generic(
		rd_hold		:integer	:=0;
		rd_refresh	:integer	:=0;
		bus_hold	:integer	:=0;
		bus_hold5	:integer	:=0
	);
	port(
		rst		:in std_logic;
		clk		:in std_logic;
		cen		:in std_logic;
		din		:in std_logic_vector(7 downto 0);
		addr	:in std_logic;
		cs_n	:in std_logic;
		wr_n	:in std_logic;
		rd_n	:in std_logic	:='1';
		ss_hold	:in std_logic	:='0';
		ss_adr	:in std_logic_vector(5 downto 0)	:=(others=>'0');
		ss_wr	:in std_logic	:='0';
		ss_wdata	:in std_logic_vector(63 downto 0)	:=(others=>'0');
		ss_rdata	:out std_logic_vector(63 downto 0);
		ss_busy_chip	:out std_logic;
		ss_cur_ch	:out std_logic_vector(2 downto 0);
		ss_cur_op	:out std_logic_vector(1 downto 0);
		ss_sch	:out std_logic;
		
		dout	:out std_logic_vector(7 downto 0);
		irq_n	:out std_logic;

		IOA_in	:in std_logic_vector(7 downto 0);
		IOB_in	:in std_logic_vector(7 downto 0);
		IOA_out	:out std_logic_vector(7 downto 0);
		IOB_out	:out std_logic_vector(7 downto 0);
		IOA_oe	:out std_logic;
		IOB_oe	:out std_logic;

		psg_A	:out std_logic_vector(9 downto 0);
		psg_B	:out std_logic_vector(9 downto 0);
		psg_C	:out std_logic_vector(9 downto 0);
		fm_snd	:out std_logic_vector(15 downto 0);

		psg_snd	:out std_logic_vector(11 downto 0);
		snd		:out std_logic_vector(15 downto 0);
		snd_sample	:out std_logic;

		debug_view	:out std_logic_vector(7 downto 0)
	);
end component;

component JTOPNA
	generic(
		rd_hold		:integer	:=0;
		rd_refresh	:integer	:=0;
		bus_hold	:integer	:=0;
		read_bus_hi	:integer	:=0
	);
	port(
		rst		:in std_logic;
		clk		:in std_logic;
		cen		:in std_logic;
		din		:in std_logic_vector(7 downto 0);
		addr	:in std_logic_vector(1 downto 0);
		cs_n	:in std_logic;
		wr_n	:in std_logic;
		rd_n	:in std_logic;
		ss_hold	:in std_logic	:='0';
		ss_adr	:in std_logic_vector(5 downto 0)	:=(others=>'0');
		ss_wr	:in std_logic	:='0';
		ss_wdata	:in std_logic_vector(63 downto 0)	:=(others=>'0');
		ss_rdata	:out std_logic_vector(63 downto 0);
		ss_busy_chip	:out std_logic;
		ss_cur_ch	:out std_logic_vector(2 downto 0);
		ss_cur_op	:out std_logic_vector(1 downto 0);
		ss_sch	:out std_logic;
		
		dout	:out std_logic_vector(7 downto 0);
		irq_n	:out std_logic;

		IOA_in	:in std_logic_vector(7 downto 0);
		IOB_in	:in std_logic_vector(7 downto 0);
		IOA_out	:out std_logic_vector(7 downto 0);
		IOB_out	:out std_logic_vector(7 downto 0);
		IOA_oe	:out std_logic;
		IOB_oe	:out std_logic;

		adpcm_addr	:out std_logic_vector(17 downto 0);
		adpcm_roe	:out std_logic;
		adpcm_din 	:in std_logic_vector(7 downto 0);
		adpcm_wr	:out std_logic;
		adpcm_dout	:out std_logic_vector(7 downto 0);
		adpcm_wait	:in std_logic;

		fm_snd_right	:out std_logic_vector(15 downto 0);
		fm_snd_left		:out std_logic_vector(15 downto 0);
		psg_snd	:out std_logic_vector(11 downto 0)
	);
end component;

component DDS_OPN
    generic(
        add_val	:integer	:=624;
        max_val :integer    :=3125
    );
	port(
		rst, clk : in std_logic;
		enable : out std_logic
	);
end component;

component DIGIFILTER
	generic(
		TIME	:integer	:=2;
		DEF		:std_logic	:='0'
	);
	port(
		D	:in std_logic;
		Q	:out std_logic;

		clk	:in std_logic;
		rstn :in std_logic
	);
end component;

component singspk
port(
	sing	:in std_logic;
	beepen	:in std_logic;
	beep	:in std_logic;
	sndout	:out std_logic_vector(15 downto 0);

	clk		:in std_logic;
	rstn	:in std_logic
);
end component;

component  beeposc
generic(
	beepcyc	:integer	:=10000;		--Hz
	sysclk	:integer	:=20000			--kHz
);
port(
	sndout	:out std_logic;
	
	clk		:in std_logic;
	rstn	:in std_logic
);
end component;

component CPUCLK
generic(
	divmain	:integer	:=5;
	divsub	:integer	:=10
);
port(
	clkin	:in std_logic;
	clksel	:in std_logic;
	mainout	:out std_logic;
	subout	:out std_logic;
	rstn	:in std_logic
);
end component;

component SPI_IF
port(
	MODE	:in std_logic_vector(1 downto 0);
	WRDAT	:in std_logic_vector(7 downto 0);
	RDDAT	:out std_logic_vector(7 downto 0);
	TX		:in std_logic;
	BUSY	:out std_logic;
	
	SCLK	:out std_logic;
	SDI		:in std_logic;
	SDO		:out std_logic;
	
	SFT		:in std_logic;
	clk		:in std_logic;
	rstn	:in std_logic
);
end component;

component UNCHCHATA
	generic(
		MASKTIME	:integer	:=200;	--usec
		SYS_CLK		:integer	:=20	--MHz
	);
	port(
		SRC		:in std_logic;
		DST		:out std_logic;
		
		clk		:in std_logic;
		rstn	:in std_logic;
		ce		:in std_logic := '1'
	);
end component;

component  clkdiv
generic(
	dwidth	:integer	:=8
);
port(
	div		:in std_logic_vector(dwidth-1 downto 0);
	
	cout	:out std_logic;
	
	clk		:in std_logic;
	rstn	:in std_logic
);
end component;

signal	cVer		:std_logic;
signal	cHS			:std_logic;
signal	cN			:std_logic;
signal	cBT			:std_logic;
signal	c20L		:std_logic;
signal	c40C		:std_logic;
signal	cDisk		:std_logic;
signal	cInDev		:std_logic;
signal	cKbUS		:std_logic;
signal	cNumArrow	:std_logic;
signal	cSB2		:std_logic;
signal	cSBN		:std_logic;	-- Normal(SR): no YM2608
signal	VTm,VTm2	:std_logic_vector(1 downto 0)	:="00";	-- the video timing from cfg_r
signal	cfg_a		:std_logic_vector(10 downto 0);	-- OSD settings on clk21m
signal	cfg_r		:std_logic_vector(10 downto 0);	-- the same settings on rclk, all from one transfer
signal	cSB2r,cSBNr	:std_logic;	-- cSB2 and cSBN from cfg_r
signal	cfg_busy	:std_logic;	-- a transfer of the settings is under way
signal	cfg_done	:std_logic;	-- that transfer has been taken on rclk
signal	cfg_vt		:std_logic_vector(1 downto 0);	-- the video timing it carries
signal	VT24		:std_logic	:='0';	-- 24kHz or 15kHz timing, taken at reset
signal	VT15		:std_logic	:='0';	-- 15kHz timing, taken at reset
signal	T24			:std_logic;	-- 24kHz timing
signal	CRTC_C		:std_logic_vector(1 downto 0);
signal	CRTC_SETL	:std_logic_vector(5 downto 0);
signal	CRTC_SETR	:std_logic_vector(4 downto 0);
signal	CRTC_SETV	:std_logic_vector(2 downto 0);
signal	CRTC_SETVR	:std_logic_vector(8 downto 0);
signal	CRTC_SETH	:std_logic_vector(6 downto 0);
signal	CRTC_SETZ	:std_logic_vector(4 downto 0);
signal	CRTC_SETOK	:std_logic;
signal	CRTC_RST	:std_logic;
signal	CRTC_CMDT	:std_logic;
signal	TCNV_DU		:std_logic;
signal	CRTC_TSET	:std_logic_vector(18 downto 0);
signal	CRTC_TLINE	:std_logic_vector(6 downto 0);
signal	TCROSS_ce	:std_logic;

signal	SDI			:std_logic;
signal	CPUADR		:std_logic_vector(15 downto 0);
signal	RAMADR		:std_logic_vector(RAMAWIDTH-1 downto 0);
signal	RAM_WR		:std_logic;
signal	RAM_RD		:std_logic;
signal	RAM_WDAT	:std_logic_vector(7 downto 0);
signal	IDAT_RAM	:std_logic_vector(7 downto 0);
signal	CPUDAT		:std_logic_vector(7 downto 0);
--CPU write data, separated from the bidirectional CPUDAT path for timing.
signal	CPUDAT_W	:std_logic_vector(7 downto 0);
signal	RD_n		:std_logic;
signal	WR_n		:std_logic;
signal	MREQ_n		:std_logic;
signal	IORQ_n		:std_logic;
signal	WAIT_n		:std_logic;
signal	INT_n		:std_logic;
signal	NMI_n		:std_logic;
signal	M1_n		:std_logic;
signal	CPU_rstn	:std_logic;
signal	CPU_relcnt	:integer range 0 to SYSCLK*100;
signal	CPU_clk		:std_logic;
signal	BUSRQ_n		:std_logic;
signal	BUSRQ_nf	:std_logic;
signal	BUSACK_n	:std_logic;
signal	RAM_WAIT	:std_logic;
--The SDRAM port side of WRPOST.
signal	RAMADRo		:std_logic_vector(RAMAWIDTH-1 downto 0);
signal	RAM_WRo		:std_logic;
signal	RAM_RDo		:std_logic;
signal	RAM_WDATo	:std_logic_vector(7 downto 0);
signal	RAM_WAITi	:std_logic;
signal	VRAMWEo		:std_logic_vector(3 downto 0);
signal	RAM_POST	:std_logic;
signal	PWSEL		:std_logic;
-- signal	LOADER_rstn :std_logic;
signal	CLR_ADR		:std_logic_vector(22 downto 0);
signal	CLR_WDAT	:std_logic_vector(7 downto 0);
signal	CLR_WR		:std_logic;
signal	CLR_OE		:std_logic;
signal	FILLDONE,FILLDONE21	:std_logic;
signal	FILL_CMD	:std_logic;
signal	FILL_CTYPE	:std_logic_vector(1 downto 0);
signal	FILL_RTYPE	:std_logic_vector(1 downto 0);
signal	FILL_SADR	:std_logic_vector(13 downto 0);
signal	FILL_SWDAT	:std_logic_vector(7 downto 0);
signal	FILL_SWR	:std_logic;
signal	RTC_START,RTC_BUSY,RTC_ACKD,RTC_RELOK	:std_logic;
signal	RTC_CTYPE	:std_logic_vector(1 downto 0);
signal	SUBM_ADR	:std_logic_vector(RAMAWIDTH-1 downto 0);
signal	SUBM_WDAT	:std_logic_vector(7 downto 0);
signal	SUBM_WR		:std_logic;
-- signal	CLR_rstn	:std_logic;
signal	gclk		:std_logic;
signal	vid_ce3		:std_logic;
signal	clkcount	:integer range 0 to 5000000;
signal	slowclk		:std_logic;
signal	MAP_RADR	:std_logic_vector(RAMAWIDTH-1 downto 0);
signal	VMAP_RADR	:std_logic_vector(RAMAWIDTH-1 downto 0);
signal	IDAT_MAP	:std_logic_vector(7 downto 0);
signal	MAP_OE		:std_logic;
signal	RAM_CE		:std_logic;
signal	TRAM_ADR	:std_logic_vector(11 downto 0);
signal	TRAM_CE		:std_logic;
signal	IDAT_TRAM	:std_logic_vector(7 downto 0);
signal	TVRAM_ADR	:std_logic_vector(13 downto 0);
signal	TVRAM_CE	:std_logic;
signal	IDAT_TVRAM	:std_logic_vector(7 downto 0);
signal	TVRAM_QA	:std_logic_vector(8 downto 0);
signal	CRTC_TADR	:std_logic_vector(13 downto 0);
signal	CRTC_TDAT	:std_logic_vector(8 downto 0);
signal	IDAT_CRTR	:std_logic_vector(7 downto 0);
signal	CRTR_OE		:std_logic;
signal	IDAT_KB		:std_logic_vector(7 downto 0);
signal	KB_OE		:std_logic;
signal	KB_SCANADR	:std_logic_vector(3 downto 0);
signal	KB_SCANDAT	:std_logic_vector(7 downto 0);
signal	KB_INITDONE	:std_logic;
signal	KB_PS2DAT	:std_logic_vector(7 downto 0);
signal	KB_SNACDAT	:std_logic_vector(7 downto 0);
signal	IDAT_ALU	:std_logic_vector(7 downto 0);
signal	ALU_OE		:std_logic;
signal	IDAT_IOR30	:std_logic_vector(7 downto 0);
signal	IOR30_OE	:std_logic;
signal	IDAT_IOR31	:std_logic_vector(7 downto 0);
signal	IOR31_OE	:std_logic;
signal	IDAT_IOR32	:std_logic_vector(7 downto 0);
signal	IOR32_OE	:std_logic;
signal	IDAT_IOR33	:std_logic_vector(7 downto 0);
signal	IOR33_OE	:std_logic;
signal	IDAT_IOR40	:std_logic_vector(7 downto 0);
signal	IOR40_OE	:std_logic;
signal	IDAT_IOR6e	:std_logic_vector(7 downto 0);
signal	IOR6e_OE	:std_logic;
signal	IDAT_DMA	:std_logic_vector(7 downto 0);
signal	TDMA_REQ	:std_logic_vector(1 downto 0);
signal	TDMA_LEN	:std_logic_vector(7 downto 0);
signal	TDMA_ROW	:std_logic_vector(17 downto 0);
signal	TDMA_NXA	:std_logic_vector(15 downto 0);
signal	TDMA_NXR	:std_logic_vector(14 downto 0);
signal	TDMA_RLA	:std_logic_vector(15 downto 0);
signal	TDMA_RLR	:std_logic_vector(14 downto 0);
signal	TDMA_OK		:std_logic;
signal	TDMA_WE		:std_logic_vector(1 downto 0);
signal	TDMA_CF,TDMA_PD	:std_logic;
signal	TDMA_SPL	:std_logic;
signal	TDMA_SPM	:std_logic_vector(7 downto 0);
signal	TDMA_SPX	:std_logic;
signal	TDMA_SPA,TDMA_RSA	:std_logic_vector(15 downto 0);
signal	DMA_OE		:std_logic;
signal	IDAT_IOR71	:std_logic_vector(7 downto 0);
signal	IOR71_OE	:std_logic;
signal	IDAT_PPIFD	:std_logic_vector(7 downto 0);
signal	PPIFD_OE	:std_logic;
signal	IDAT_PSG	:std_logic_vector(7 downto 0);
signal	PSG_OE		:std_logic;
signal	IDAT_SB1	:std_logic_vector(7 downto 0);
signal	IDAT_SB2	:std_logic_vector(7 downto 0);
signal	IDAT_COM	:std_logic_vector(7 downto 0);
signal	COM_CSn		:std_logic;
signal	COM_RDn		:std_logic;
signal	COM_WRn		:std_logic;
signal	COM_C_Dn	:std_logic;
signal	COM_WDAT	:std_logic_vector(7 downto 0);
signal	IDAT_SLOW	:std_logic_vector(7 downto 0);
signal	SLOW_OE		:std_logic;
signal	SLOW_WAITn	:std_logic;
signal	IO_WAIT		:std_logic;
signal	FMWSEL		:std_logic;
signal	sb2c		:std_logic;
signal	sbnc		:std_logic;
signal	sb2m		:std_logic;
signal	N88VER		:std_logic;
signal	MP_FMSEL	:std_logic;
signal	FM_WDAT		:std_logic_vector(7 downto 0);
signal	SB1_ADR		:std_logic;
signal	SB2_WRn		:std_logic;
signal	SB2_RDn		:std_logic;
signal	M1_WAITn	:std_logic;
signal	V1S4M		:std_logic;
signal	TRAM_WAITn	:std_logic;
signal	KNJ_WAITn	:std_logic;
signal	JIS_WAITn	:std_logic;
signal	KNJWSEL		:std_logic;
signal	TRWSEL		:std_logic;
signal	WAIT_nb		:std_logic;
signal	WAIT_other	:std_logic;
signal	GV_WAITn	:std_logic;
signal	GVSEL		:std_logic;
signal	JISYO_RD	:std_logic;
signal	GVEN		:std_logic;
signal	GVRET		:std_logic;
signal	GV_other	:std_logic;
signal	GV_M1W		:std_logic;
signal	GVQEN		:std_logic;
signal	GVQWAIT		:std_logic;
signal	MEM_WAITn	:std_logic;
signal	MEMSEL		:std_logic;
signal	MEMEN		:std_logic;
signal	M1_HOLD		:std_logic;
signal	G_PLANESEL	:std_logic;
signal	GVSTR		:std_logic;
signal	GVSTRsel	:std_logic;	-- GVSTR without the vertical retrace
signal	GVS_WAITn	:std_logic;
signal	BUSSEL		:std_logic;
signal	BUSSELr		:std_logic	:='0';
signal	BUSRQ_nc	:std_logic;	-- BUSRQ_n with the window
signal	GVSEN		:std_logic;
signal	IDAT_INTC	:std_logic_vector(7 downto 0);
signal	INTC_OE		:std_logic;
signal	HRTC		:std_logic;
signal	VRTC		:std_logic;
signal	HRTCr		:std_logic;
signal	pHRTC		:std_logic	:='0';
signal	GVWCNT		:integer range 0 to 2047	:=0;
signal	GVWLEN,GVWSHL	:integer range 0 to 2047;
signal	GVWIN		:std_logic	:='0';	-- the window is open
signal	GVWSHB		:std_logic	:='0';	-- the horizontal retrace is short: open all the time
signal	GVWALT		:std_logic	:='0';	-- 31kHz: a line without a window is next
signal	GVARM,GVHLD	:std_logic	:='0';	-- the window holds from the next bus cycle on, and holds now
signal	VRTCr		:std_logic;
signal	CRTC_VMODE	:std_logic;
signal	cV1S		:std_logic;
signal	CDI			:std_logic;
signal	DCD			:std_logic;
signal	CDIo		:std_logic;
signal	CDIf		:std_logic;
signal	CCK			:std_logic;
signal	CSTB		:std_logic;
signal	CCK21		:std_logic;
signal	CSTB21		:std_logic;
signal	C_RTC		:std_logic_vector(2 downto 0);
signal	C_DO		:std_logic;
signal	CD0			:std_logic;
signal	TRAMTOP		:std_logic_vector(15 downto 0);
signal	TRAMLEN		:std_logic_vector(15 downto 0);
signal	TDMAEN		:std_logic;
signal	PMODE		:std_logic;
signal	TMODE		:std_logic;
signal  SMODE		:std_logic;
signal	ATTRCOLOR	:std_logic;
signal	SPCHR		:std_logic;
signal	REVERSE		:std_logic;
signal	TXTLINES	:std_logic_vector(5 downto 0);
signal	TVRMODE		:std_logic;
signal	TVRAM_WDAT	:std_logic_vector(8 downto 0);
signal	TVRAM_MADR	:std_logic_vector(11 downto 0);
signal	TVRAM_WE	:std_logic;
signal	ATTRLEN		:std_logic_vector(4 downto 0);
signal	TXTWINEN	:std_logic;
signal	VRTCi		:std_logic;
signal	PPIFD_CSn	:std_logic;
signal	PSG_CEn		:std_logic;
signal	SB1_WRn		:std_logic;
signal	SB1_RDn		:std_logic;
signal	SB2_CEn		:std_logic;

signal	TCNV_TDAT	:std_logic_vector(7 downto 0);
signal	TCNV_TADR	:std_logic_vector(11 downto 0);
signal	TCNV_RDAT	:std_logic_vector(7 downto 0);
signal	TCNV_RADR	:std_logic_vector(15 downto 0);
signal	TCNV_RDn	:std_logic;
signal	TCNV_BURQn	:std_logic;
signal	TCNV_BUSACKn:std_logic;
signal	TCNV_WADR	:std_logic_vector(13 downto 0);
signal	TCNV_WDAT	:std_logic_vector(8 downto 0);
signal	TCNV_WE		:std_logic;
signal	TCNV_BUSUSE	:std_logic;
signal	RAM_RDV2	:std_logic;
signal	tcnvcnt		:integer range 0 to 14;
signal	tcnv_ce		:std_logic;
signal	TCNV_V1S,TCNV_CPUMD	:std_logic;
signal	COLORn		:std_logic;
signal	ODAT_TCNV	:std_logic_vector(7 downto 0);
signal	pclk		:std_logic;

signal	CURL		:std_logic_vector(5 downto 0);
signal	CURC		:std_logic_vector(6 downto 0);
signal	CURE		:std_logic;
signal	CURM		:std_logic;
signal	CBLINK		:std_logic;
signal	TEXTDS		:std_logic;
signal	CRTCen		:std_logic;

signal	G_RAMSEL	:std_logic;
signal	ALU_RE		:std_logic;
signal	GRDAT0		:std_logic_vector(7 downto 0);
signal	GRDAT1		:std_logic_vector(7 downto 0);
signal	GRDAT2		:std_logic_vector(7 downto 0);
signal	GWDAT0		:std_logic_vector(7 downto 0);
signal	GWDAT1		:std_logic_vector(7 downto 0);
signal	GWDAT2		:std_logic_vector(7 downto 0);
signal	GWEBIT		:std_logic_vector(2 downto 0);
signal	ALU0		:std_logic_vector(1 downto 0);
signal	ALU1		:std_logic_vector(1 downto 0);
signal	ALU2		:std_logic_vector(1 downto 0);
signal	GDM			:std_logic_vector(1 downto 0);
signal	PLN			:std_logic_vector(2 downto 0);
signal	GVAM		:std_logic;
signal	GVDW		:std_logic;	-- this request is a graphic VRAM write that is posted
signal	GVDP		:std_logic;	-- a graphic VRAM write here may be posted
signal	GVKIND		:std_logic_vector(33 downto 0);	-- WRPOST KIND: GVDW, GraphALU state (see GraphALU)
signal	GVKINDp		:std_logic_vector(33 downto 0);	-- GVKIND of the posted write at the port
signal	LASTD0,LASTD1,LASTD2	:std_logic_vector(7 downto 0);	-- GraphALU last read
signal	NG_RAMSEL	:integer range 0 to 3;
signal	GR_RSEL		:integer range 0 to 3;
signal	GWME		:std_logic;
signal	GRAM_M_OE	:std_logic;
signal	GAM			:std_logic;
signal	ALUCWD		:std_logic_vector(7 downto 0);
signal	GxDS		:std_logic_vector(2 downto 0);

signal	KBCLKIN		:std_logic;
signal	KBCLKOUT	:std_logic;
signal	KBDATIN		:std_logic;
signal	KBDATOUT	:std_logic;

signal	RTI			:std_logic;

signal	GRAMADR		:std_logic_vector(13 downto 0);
signal	GRAMADRW		:std_logic_vector(RAMAWIDTH-1 downto 0);
signal	GRAMRD		:std_logic;
signal	GRAMWAIT	:std_logic;
signal	GRAMDAT0	:std_logic_vector(7 downto 0);
signal	GRAMDAT1	:std_logic_vector(7 downto 0);
signal	GRAMDAT2	:std_logic_vector(7 downto 0);

signal	GRAPHEN		:std_logic;
signal	L200		:std_logic;
signal	TXT16		:std_logic;	-- 31h bit 5: 1 = 16-line glyphs repeat in tall rows, 0 = a line counter blanks 4 of every 20 lines (24kHz)
signal	LOWRES		:std_logic;
signal	GCOLOR		:std_logic;

signal	INT0n		:std_logic;
signal	INT1n		:std_logic;
signal	INT2n		:std_logic;
signal	INT3n		:std_logic;
signal	INT4n		:std_logic;
signal	INT5n		:std_logic;
signal	INT6n		:std_logic;
signal	INT7n		:std_logic;

signal	SUBADR		:std_logic_vector(RAMAWIDTH-1 downto 0);
signal	SUBRDAT		:std_logic_vector(7 downto 0);
signal	SUBWDAT		:std_logic_vector(7 downto 0);
signal	SUBWR		:std_logic;
signal	SUBRD		:std_logic;
signal	SUBWAIT		:std_logic;
signal	SUBCLK		:std_logic;

signal	KANJI1ADR	:std_logic_vector(16 downto 0);
signal	KANJI1RD	:std_logic;

signal	KANJI2ADR	:std_logic_vector(16 downto 0);
signal	KANJI2RD	:std_logic;

signal	cpuclkb,subclkb	:std_logic;
signal	subce_r,subce_f	:std_logic;
signal	cpuce_r,cpuce_f	:std_logic;
-- CPU_rstn with its release synchronised to rclk, for the CPU side on rclk
signal	CPU_rstnrm,CPU_rstnr	:std_logic;

signal	srstn		:std_logic;
--srstn comes from the rclk domain. Synchronise its deassertion to clk21m;
--assertion remains asynchronous.
signal	srstn21m	:std_logic;
signal	srstn21		:std_logic;

signal	SUB_TXM2S	:std_logic_vector(7 downto 0);
signal	SUB_TXS2M	:std_logic_vector(7 downto 0);
signal	SUB_RXM2S	:std_logic_vector(7 downto 0);
signal	SUB_RXS2M	:std_logic_vector(7 downto 0);
signal	SUB_HTM2S	:std_logic_vector(3 downto 0);
signal	SUB_HTS2M	:std_logic_vector(3 downto 0);
signal	SUB_HRM2S	:std_logic_vector(3 downto 0);
signal	SUB_HRS2M	:std_logic_vector(3 downto 0);
signal	SUB_S2Mdl	:std_logic_vector(24*8-1 downto 0);
signal	SUB_TXS2Md	:std_logic_vector(7 downto 0);
signal	SUB_RXS2Md	:std_logic_vector(7 downto 0);
signal	SUB_HTS2Md	:std_logic_vector(3 downto 0);
signal	SUB_HRS2Md	:std_logic_vector(3 downto 0);

signal	IORQ_np		:std_logic;
signal	MREQ_np		:std_logic;
signal	WR_np		:std_logic;
signal	RD_np		:std_logic;
signal	CPUADRp		:std_logic_vector(15 downto 0);
signal	REFRSHn		:std_logic;
signal	HMODE		:std_logic;
signal	VMODE		:std_logic;
signal	srstna	:std_logic;
signal	rstcnt	:integer range 0 to 100;
signal	CPUCT	:std_logic_vector(1 downto 0);
signal	SUBCT	:std_logic_vector(1 downto 0);
signal	COLCOUNT	:integer range 0 to 15;
signal	MONSFT		:std_logic_vector(7 downto 0);
signal	VRAMWE		:std_logic_vector(3 downto 0);

signal	pStr	:std_logic;
signal	pStr21	:std_logic;
signal	pJoy	:std_logic_vector(5 downto 0);
signal	mdata	:std_logic_vector(5 downto 0);

signal	SEG0	:std_logic_vector(3 downto 0);
signal	SEG1	:std_logic_vector(3 downto 0);
signal	SEG2	:std_logic_vector(3 downto 0);
signal	SEG3	:std_logic_vector(3 downto 0);
signal	SEG4	:std_logic_vector(3 downto 0);
signal	SEG5	:std_logic_vector(3 downto 0);

signal RMODE	:std_logic;
signal MMODE	:std_logic;
signal EROMSEL1	:std_logic;
signal EROMSEL0 :std_logic;
-- signal	TCNVDONE	:std_logic;

signal	beepsig	:std_logic;
signal	beepen	:std_logic;
signal	BEEPsnd	:std_logic_vector(15 downto 0);
signal	sing	:std_logic;
signal	GHSM	:std_logic;
signal	GHSMv	:std_logic;

signal	OPNsft		:std_logic;
signal	cen_opn		:std_logic;
signal	cen_opna	:std_logic;
signal	cen_4m		:std_logic;
signal	INTn_OPN	:std_logic;
signal	INTn_FM2	:std_logic	:='1';
signal	INTn_SB1	:std_logic;
signal	INTn_SB2	:std_logic;
signal	SINTM		:std_logic;
signal	S2INTM		:std_logic;
signal	SINTMf		:std_logic;
signal	S2INTMf		:std_logic;
signal	INT4f		:std_logic;
signal	INTLf		:std_logic_vector(2 downto 0);
signal	INTLr		:std_logic_vector(2 downto 0);

signal	TXTen		:std_logic;
signal	TenSw		:std_logic;
signal	CPUMD		:std_logic;
signal	sndFM	:std_logic_vector(15 downto 0);
signal	sndFML,sndFMR	:std_logic_vector(15 downto 0);
signal	sndPSG	:std_logic_vector(15 downto 0);
signal	sndPSG2	:std_logic_vector(15 downto 0);
signal	sndFMLb,sndFMRb,sndPSG2b	:std_logic_vector(15 downto 0);	-- the YM2608's output, 0 with Normal(SR)
signal	monosnd	:std_logic_vector(15 downto 0);
signal	sndL,sndR	:std_logic_vector(15 downto 0);
signal	sndLw,sndRw,sndCw	:std_logic_vector(17 downto 0);	-- sndCw: the part L and R share
signal	snddatL,usnddatL	:std_logic_vector(15 downto 0);
signal	snddatR,usnddatR	:std_logic_vector(15 downto 0);
signal	SB2_ADR		:std_logic_vector(1 downto 0);

signal	INT_COMRX	:std_logic;
signal	COM_clk		:std_logic;

signal	BS			:std_logic_vector(1 downto 0);
constant COM_BAUD	:integer	:=9600;
constant COM_DIV	:integer	:=(SYSCLK*1000/COM_BAUD/32)-1;
--Cassette rates. The 8251 is fed a clock 16 times the bit rate, and clkdiv halves it.
constant CMT_DIV_600	:integer	:=(SYSCLK*1000/600/32)-1;
constant CMT_DIV_1200	:integer	:=(SYSCLK*1000/1200/32)-1;
signal	COM_vDIV	:std_logic_vector(10 downto 0);
signal	COM_MODE_BAUD	:std_logic_vector(1 downto 0);
signal	COM_MODE_CLEN	:std_logic_vector(1 downto 0);
signal	COM_MODE_PEN	:std_logic;
signal	COM_MODE_PEV	:std_logic;
signal	COM_MODE_STOP	:std_logic_vector(1 downto 0);
signal	MTON		:std_logic;
signal	CDS			:std_logic;

signal	MODE		:std_logic_vector(1 downto 0);
constant MOD_N		:std_logic_vector(1 downto 0)	:="00";
constant MOD_V1S	:std_logic_vector(1 downto 0)	:="01";
constant MOD_V1H	:std_logic_vector(1 downto 0)	:="10";
constant MOD_V2		:std_logic_vector(1 downto 0)	:="11";

signal	MTSAVE		:std_logic;
signal	TRAM_TDAT	:std_logic_vector(8 downto 0);
signal	CRTC_CURL	:std_logic_vector(5 downto 0);
signal	CRTC_CURC	:std_logic_vector(6 downto 0);
signal	CRTC_CURE	:std_logic;

--Font data
signal	FRAMADDR		:std_logic_vector(12 downto 0);
signal	FRAMWDAT		:std_logic_vector(7 downto 0);
signal	FRAMWR		:std_logic;
signal	FRAM8WR		:std_logic;
signal	SUBROMWR	:std_logic;
signal	LOADER_OEf,LOADER_OEr	:std_logic;
signal	LOADER_WRr,LOADER_WRd	:std_logic;
signal	LOADER_WE	:std_logic;
signal	RAM_WAITf	:std_logic;
signal	RAM_WAITr	:std_logic;

--DISK emulation
signal	EMUINITDONE	:std_logic;
signal	EMULOADING	:std_logic;
-- signal	KBRX		:std_logic;

signal	FDE_ADDR	:std_logic_vector(22 downto 0);
signal	FDE_ADDRW	:std_logic_vector(RAMAWIDTH-1 downto 0);
signal	FDE_WR		:std_logic;
signal	FDE_WDAT	:std_logic_vector(15 downto 0);
signal	FDE_RDAT	:std_logic_vector(15 downto 0);
signal	FDE_RAMWAIT	:std_logic;
	
signal	FEC_ADDR	:std_logic_vector(22 downto 0);
signal	FEC_ADDRW	:std_logic_vector(RAMAWIDTH-1 downto 0);
signal	FEC_RD		:std_logic;
signal	FEC_WR		:std_logic;
signal	FEC_WDAT	:std_logic_vector(15 downto 0);
signal	FEC_RDAT	:std_logic_vector(15 downto 0);
signal	FEC_RAMWAIT	:std_logic;

--Disk emulation <-> SDRAM controller: sdrbridge on clk21m, the request and
--acknowledge toggles through synchronizers, the rest held by the sender.
signal	FDE_REQ,FDE_REQr,FDE_ACK,FDE_ACKf	:std_logic;
signal	FDE_RADR	:std_logic_vector(RAMAWIDTH-1 downto 0);
signal	FDE_RWR		:std_logic;
signal	FDE_RWDAT	:std_logic_vector(15 downto 0);
signal	FDE_RRDAT	:std_logic_vector(15 downto 0);
signal	FEC_REQ,FEC_REQr,FEC_ACK,FEC_ACKf	:std_logic;
signal	FEC_RADR	:std_logic_vector(RAMAWIDTH-1 downto 0);
signal	FEC_RWR		:std_logic;
signal	FEC_RWDAT	:std_logic_vector(15 downto 0);
signal	FEC_RRDAT	:std_logic_vector(15 downto 0);

--OPNA
signal	PCMADDR	:std_logic_vector(17 downto 0);
signal	PCMADDRW	:std_logic_vector(RAMAWIDTH-1 downto 0);
signal	PCMRD		:std_logic;
signal	PCMWR		:std_logic;
signal	PCMRDAT	:std_logic_vector(7 downto 0);
signal	PCMWDAT	:std_logic_vector(7 downto 0);
signal	PCMRWAIT	:std_logic;
--ADPCM RAM <-> SDRAM controller: sdrbridge on clk21m, as for the disk emulation.
signal	SND_REQ,SND_REQr,SND_ACK,SND_ACKf	:std_logic;
signal	SND_RADR	:std_logic_vector(RAMAWIDTH-1 downto 0);
signal	SND_RWR		:std_logic;
signal	SND_RWDAT	:std_logic_vector(15 downto 0);
signal	SND_RRDAT	:std_logic_vector(15 downto 0);
signal	SND_RDAT	:std_logic_vector(15 downto 0);

--video signal
signal	vidR3	:std_logic_vector(2 downto 0);
signal	vidG3	:std_logic_vector(2 downto 0);
signal	vidB3	:std_logic_vector(2 downto 0);
signal	vidR8	:std_logic_vector(7 downto 0);
signal	vidG8	:std_logic_vector(7 downto 0);
signal	vidB8	:std_logic_vector(7 downto 0);
signal	vidHS	:std_logic;
signal	vidVS	:std_logic;
signal	vidEN	:std_logic;
signal	VID_HRTC	:std_logic;
signal	VID_VRTC	:std_logic;
signal	hdmiclk	:std_logic;

signal	subdat	:std_logic_vector(7 downto 0);
begin

	--The OSD settings come from hps_io on clk21m and are used on rclk on every clock.
	--They cross in one handshake, sent again and again, so all of them change on the
	--same rclk edge and a change on the OSD is never taken half done.
	cfg_a<=pCoreConfig(4 downto 1) & pDip(9) & pDip(6 downto 4) & pDip(2 downto 0);
	CFGX	:cdc_hs generic map(11,1) port map(
		a_start	=>'1',
		a_data	=>cfg_a,
		a_busy	=>cfg_busy,
		a_done	=>cfg_done,
		a_rdata	=>open,
		a_clk	=>clk21m,
		a_rstn	=>srstn21,

		b_valid	=>open,
		b_data	=>cfg_r,
		b_rdata	=>"0",
		b_clk	=>rclk,
		b_rstn	=>srstn
	);

	MODE <=	cfg_r(1 downto 0);

	cHS	<=	'1' when MODE=MOD_V1H else
			'1' when MODE=MOD_V2 else
			'0';
	
	cVer <=	'1' when MODE=MOD_V1S else
			'1' when MODE=MOD_V1H else
			'1' when MODE=MOD_N else
			'0';
	cN <=	'0' when MODE=MOD_N else
			'1';
	--V1S hardware: V1S, and N (N-BASIC runs on it with NEW ON 1).
	cV1S <=	'1' when MODE=MOD_V1S else
			'1' when MODE=MOD_N else
			'0';

	cBT		<=cfg_r(2);
	c40C	<=cfg_r(3);
	c20L	<=cfg_r(4);
	cDisk	<=cfg_r(5);

	MTSAVE	<=pDip(3);

	CPUMD<=cfg_r(6);
	cSB2r<=cfg_r(7);
	cSBNr<=not(cfg_r(7) or cfg_r(8));

	process(clk21m) begin
		if (clk21m' event and clk21m='1') then
			cInDev	<=pCoreConfig(0);
			cKbUS	<=pCoreConfig(5);
			cNumArrow<=pNumArrow;
			cSB2	<=pCoreConfig(1);
			cSBN	<=not(pCoreConfig(1) or pCoreConfig(2));
		end if;
	end process;

	--The video timing changes only at reset. Both bits are sampled together and taken
	--only when two samples agree, so a change of the OSD option is never taken half done.
	process(rclk)begin
		if(rclk' event and rclk='1')then
			VTm<=cfg_r(10 downto 9);
			VTm2<=VTm;
			if(CPU_rstnr='0' and VTm=VTm2)then
				VT24<=VTm(1) or VTm(0);
				VT15<=VTm(1);
			end if;
		end if;
	end process;
	pVideo24k<=VT24;
	T24<=VT24 and not VT15;

	srstna<=plllocked;	--LOADER_DONE and 
	
	process(rclk,srstna)begin
		if(srstna='0')then
			rstcnt<=100;
			srstn<='0';
		elsif(rclk' event and rclk='0')then
			if(rstcnt=0)then
				srstn<='1';
			else
				rstcnt<=rstcnt-1;
			end if;
		end if;
	end process;

	process(clk21m,srstn)begin
		if(srstn='0')then
			srstn21m<='0';
			srstn21<='0';
		elsif(clk21m' event and clk21m='1')then
			srstn21m<='1';
			srstn21<=srstn21m;
		end if;
	end process;
	
	CPU	:T80a_ce generic map(0)
	port map(
		RESET_n	=>CPU_rstnr,
		CLK_n	=>rclk,
--		CLK_n	=>slowclk,
--		CLK_n	=>pPsw(0),
		WAIT_n	=>WAIT_n,
		INT_n	=>INT_n,
		NMI_n	=>NMI_n,
		BUSRQ_n	=>BUSRQ_nc,
		M1_n	=>M1_n,
		MREQ_n	=>MREQ_np,
		IORQ_n	=>IORQ_np,
		RD_n	=>RD_np,
		WR_n	=>WR_np,
		RFSH_n	=>REFRSHn,
		HALT_n	=>open,
		BUSAK_n	=>BUSACK_n,
		A		=>CPUADRp,
		D		=>CPUDAT,
		DOUT	=>CPUDAT_W,
		CE_R	=>cpuce_r,
		CE_F	=>cpuce_f
	);

	IORQ_n	<=IORQ_np	when BUSACK_n='1' else '1';
	MREQ_n	<=MREQ_np	when BUSACK_n='1' else '1';
	RD_n	<=RD_np		when BUSACK_n='1' else '1';
	WR_n	<=WR_np		when BUSACK_n='1' else '1';
	CPUADR	<=CPUADRp	when BUSACK_n='1' else (others=>'0');
	


	--HRTC/VRTC are combinational outputs of the rclk domain (synccont2.vhd). TRAMCONV
	--takes them from these registers, which it needed when it ran on clk21m; they keep
	--the step at which it sees them. The added latency is one rclk period.
	process(rclk)begin
		if(rclk' event and rclk='1')then
			HRTCr<=HRTC;
			VRTCr<=VRTC;
		end if;
	end process;
	--Port 40h below keeps the raw VRTC; this path gains one rclk cycle of latency.
	VRTCi<=not VRTCr;

	-- The interrupt controller runs on rclk with the CPU. The 8251, the 600Hz timer and
	-- the sound chips run on clk21m, so each of their lines crosses as one bit. The two
	-- sound lines are combined with their masks on clk21m first: synchronized apart, the
	-- two could swap on the same clk21m edge and give a false falling edge. The lines
	-- are registered on clk21m before they cross, as the combined line can glitch.
	SINTMs	:cdc_sync2 port map(SINTM,SINTMf,clk21m);
	S2INTMs	:cdc_sync2 port map(S2INTM,S2INTMf,clk21m);
	INT4f<=(INTn_OPN or SINTMf) and (INTn_FM2 or S2INTMf);
	process(clk21m)begin
		if(clk21m' event and clk21m='1')then
			INTLf<=INT4f & RTI & INT_COMRX;
		end if;
	end process;
	INT0s	:cdc_sync2 port map(INTLf(0),INTLr(0),rclk);
	INT2s	:cdc_sync2 port map(INTLf(1),INTLr(1),rclk);
	INT4s	:cdc_sync2 port map(INTLf(2),INTLr(2),rclk);

	INT0n<=not INTLr(0);
	INT1n<=VRTCi;
	INT2n<=INTLr(1);
	INT3n<='1';
	INT4n<=INTLr(2);
	INT5n<='1';
	INT6n<='1';
	INT7n<='1';

	INT	:INTCONTS generic map(x"e4",x"e6")
	port map(
	ADR			=>CPUADR(7 downto 0),
	IORQn		=>IORQ_n,
	WRn			=>WR_n,
	RDn			=>RD_n,
	M1n			=>M1_n,
	RFRSHn		=>REFRSHn,
	DATIN		=>CPUDAT_W,
	DATOUT		=>IDAT_INTC,
	DATOE		=>INTC_OE,

	INTn		=>INT_n,
	
	INT0n		=>INT0n,
	INT1n		=>INT1n,
	INT2n		=>INT2n,
	INT3n		=>INT3n,
	INT4n		=>INT4n,
	INT5n		=>INT5n,
	INT6n		=>INT6n,
	INT7n		=>INT7n,
	
	cpuclk		=>rclk,
	ce_r		=>cpuce_r,
	ce_f		=>cpuce_f,
	clk			=>rclk,
	rstn		=>CPU_rstnr,
	rstnc		=>CPU_rstnr
	);
	
	MMAP	:memorymaps generic map(RAMAWIDTH) port map(
	CPU_ADR		=>CPUADR,
	CPU_MREQn	=>MREQ_n,
	CPU_IORQn	=>IORQ_n,
	CPU_RDn		=>RD_n,
	CPU_WRn		=>WR_n,
	CPU_WDAT	=>CPUDAT_W,
	CPU_RDAT	=>IDAT_MAP,
	CPU_OE		=>MAP_OE,
	
	KNJ1_ADR	=>KANJI1ADR,
	KNJ1_RD		=>KANJI1RD,
	
	KNJ2_ADR	=>KANJI2ADR,
	KNJ2_RD		=>KANJI2RD,

	RAM_ADR		=>MAP_RADR,
	RAM_CE		=>RAM_CE,
	
	TRAM_ADR	=>TRAM_ADR,
	TRAM_CE		=>TRAM_CE,
	
	TVRAM_ADR	=>TVRAM_MADR,
	TVRAM_CE	=>TVRAM_CE,
	
	TXTWINEN	=>TXTWINEN,
	
	G_EXTMODE	=>GVAM,
	G_RAMSEL	=>NG_RAMSEL,
	G_PLANESEL	=>G_PLANESEL,
	ALUOE		=>ALU_OE,
	ALUME		=>GRAM_M_OE,
	ALURE		=>ALU_RE,
	GADR_MSEL	=>GWME,
	
	EXTTYPE		=>FILL_RTYPE,
	JISYO_EN	=>JISYO_EN,
	JISYO_RD	=>JISYO_RD,
	HS			=>cHS,

	P31_RMODE	=>RMODE,
	P31_MMODE	=>MMODE,
	P32_ROM4SEL(1)	=>EROMSEL1,
	P32_ROM4SEL(0)	=>EROMSEL0,
	P32_TMODE	=>TMODE,
	P35_GAM		=>GAM,

	clk			=>rclk,
	rstn		=>CPU_rstnr,
	ce			=>cpuce_r
);



--	pLed<=TRAM_CE & TVRAM_CE & RAM_CE & IORQ_n & CPUADR(15 downto 12);
	
	-- The loader runs on clk21m and holds the address and data until the write is
	-- acknowledged (ioctl_wait), so only the write and the select cross to rclk, one
	-- bit each. LOADER_OE is an AND of two clk21m registers: register it before it crosses.
	process(clk21m)begin
		if(clk21m' event and clk21m='1')then
			LOADER_OEf<=LOADER_OE;
		end if;
	end process;
	LDROEs	:cdc_sync2 port map(LOADER_OEf,LOADER_OEr,rclk);
	LDRWRs	:cdc_sync2 port map(LOADER_WR,LOADER_WRr,rclk);
	-- The font RAMs take one write per byte, on the clock the write arrives.
	process(rclk)begin
		if(rclk' event and rclk='1')then
			LOADER_WRd<=LOADER_WRr;
		end if;
	end process;
	LOADER_WE<=LOADER_WRr and not LOADER_WRd;

	RAMADR<=
			ADDR_N88(RAMAWIDTH-1 downto 23) & CLR_ADR when CLR_OE='1' else
			ADDR_N88(RAMAWIDTH-1 downto 20) & LOADER_ADR when LOADER_OEr='1' else
			VMAP_RADR when TCNV_BUSUSE='1' else
			MAP_RADR;
	RAM_WDAT<=	CLR_WDAT when CLR_OE='1' else 
				LOADER_WDAT when LOADER_OEr='1' else
				 CPUDAT_W;
	RAM_WR<=	CLR_WR when CLR_OE='1' else
				LOADER_WRr when LOADER_OEr='1' else
				(RAM_CE and (not WR_n));
	RAM_RD<='0' when (LOADER_OEr='1' or CLR_OE='1') else
			not TCNV_RDn when TCNV_BUSUSE='1' else
			'1' when KANJI1RD='1' or KANJI2RD='1' else
			(RAM_CE and (not RD_n));
			
	NMI_n<='1';
	
	FRAMADDR<=LOADER_ADR(12 downto 0);
	FRAMWDAT<=LOADER_WDAT;
	FRAMWR<=	LOADER_WE when LOADER_OEr='1' and LOADER_ADR(19 downto 13)=ADDR_FONT(19 downto 13) else '0';
	--8x8 font for 24kHz and 15kHz timing, from the kanji ROM. Loaded whatever the timing.
	FRAM8WR<=	LOADER_WE when LOADER_OEr='1' and LOADER_ADR(19 downto 11)=ADDR_FONT8(19 downto 11) else '0';
	--Sub CPU ROM, kept in block RAM with the sub CPU RAM (SUBMEM).
	SUBROMWR<=	LOADER_WE when LOADER_OEr='1' and LOADER_ADR(19 downto 13)=ADDR_SUBROM(19 downto 13) else '0';

	GALU	:GraphALU
port map(
	CS		=>ALU_RE,
	RDn		=>RD_n,
	RDDAT0	=>GRDAT0,
	RDDAT1	=>GRDAT1,
	RDDAT2	=>GRDAT2,
	
	WRDAT0	=>GWDAT0,
	WRDAT1	=>GWDAT1,
	WRDAT2	=>GWDAT2,
	WEBIT	=>GWEBIT,
	
	CPUWD	=>ALUCWD,
	CPURD	=>IDAT_ALU,
	
	ALU0	=>ALU0,
	ALU1	=>ALU1,
	ALU2	=>ALU2,
	
	GDM		=>GDM,
	
	PLN		=>PLN,

	GVAM	=>GVAM,
	GAM		=>GAM,
	NSEL	=>NG_RAMSEL,

	PKIND	=>GVKINDp,
	LASTDo0	=>LASTD0,
	LASTDo1	=>LASTD1,
	LASTDo2	=>LASTD2,

	clk		=>rclk,
	rstn	=>CPU_rstnr
);
	

	CPU_clk<=cpuclkb;
	SUBCLK<=subclkb;
	
	VRAMWE<=	"1000" when CLR_OE='1' else
				"1000" when TXTWINEN='1' else
				GWME & GWEBIT;

	GR_RSEL<=	3 when TCNV_BUSUSE='1' else NG_RAMSEL;

	GRAMADRW<=ADDR_GVRAM(RAMAWIDTH-1 downto 15) & GRAMADR & '0';
	FDE_ADDRW<=ADDR_FDEMU(RAMAWIDTH-1 downto 23) & FDE_ADDR(22 downto 0);
	FEC_ADDRW<=ADDR_FDEMU(RAMAWIDTH-1 downto 23) & FEC_ADDR(22 downto 0);

	FDEB	:sdrbridge generic map(RAMAWIDTH,true) port map(
		ADR		=>FDE_ADDRW,
		RD		=>'0',
		WR		=>FDE_WR,
		WDAT	=>FDE_WDAT,
		RDAT	=>FDE_RDAT,
		WAITo	=>FDE_RAMWAIT,

		REQ		=>FDE_REQ,
		REQADR	=>FDE_RADR,
		REQWR	=>FDE_RWR,
		REQWDAT	=>FDE_RWDAT,
		ACK		=>FDE_ACKf,
		ACKRDAT	=>FDE_RRDAT,

		clk		=>clk21m,
		rstn	=>srstn21
	);
	FDEREQs	:cdc_sync2 port map(FDE_REQ,FDE_REQr,rclk);
	FDEACKs	:cdc_sync2 port map(FDE_ACK,FDE_ACKf,clk21m);

	FECB	:sdrbridge generic map(RAMAWIDTH,false) port map(
		ADR		=>FEC_ADDRW,
		RD		=>FEC_RD,
		WR		=>FEC_WR,
		WDAT	=>FEC_WDAT,
		RDAT	=>FEC_RDAT,
		WAITo	=>FEC_RAMWAIT,

		REQ		=>FEC_REQ,
		REQADR	=>FEC_RADR,
		REQWR	=>FEC_RWR,
		REQWDAT	=>FEC_RWDAT,
		ACK		=>FEC_ACKf,
		ACKRDAT	=>FEC_RRDAT,

		clk		=>clk21m,
		rstn	=>srstn21
	);
	FECREQs	:cdc_sync2 port map(FEC_REQ,FEC_REQr,rclk);
	FECACKs	:cdc_sync2 port map(FEC_ACK,FEC_ACKf,clk21m);
	PCMADDRW<=ADDR_ADPCM(RAMAWIDTH-1 downto 18) & PCMADDR;

	SNDB	:sdrbridge generic map(RAMAWIDTH,false) port map(
		ADR		=>PCMADDRW,
		RD		=>PCMRD,
		WR		=>PCMWR,
		WDAT	=>x"00" & PCMWDAT,
		RDAT	=>SND_RDAT,
		WAITo	=>PCMRWAIT,

		REQ		=>SND_REQ,
		REQADR	=>SND_RADR,
		REQWR	=>SND_RWR,
		REQWDAT	=>SND_RWDAT,
		ACK		=>SND_ACKf,
		ACKRDAT	=>SND_RRDAT,

		clk		=>clk21m,
		rstn	=>srstn21
	);
	PCMRDAT<=SND_RDAT(7 downto 0);
	SND_RRDAT(15 downto 8)<=(others=>'0');
	SNDREQs	:cdc_sync2 port map(SND_REQ,SND_REQr,rclk);
	SNDACKs	:cdc_sync2 port map(SND_ACK,SND_ACKf,clk21m);

	RAM	:SDRAMCde0cvDEMU2 generic map(RAMCAWIDTH,RAMAWIDTH,ramclk/1000,64000/8192)
	port map(
		PMEMCKE			=>pMemCke,
		PMEMCS_N		=>pMemCs_n,
		PMEMRAS_N		=>pMemRas_n,
		PMEMCAS_N		=>pMemCas_n,
		PMEMWE_N		=>pMemWe_n,
		PMEMUDQ			=>pMemUdq,
		PMEMLDQ			=>pMemLdq,
		PMEMBA1			=>pMemBa1,
		PMEMBA0			=>pMemBa0,
		PMEMADR			=>pMemAdr,
		PMEMDAT			=>pMemDat,

		CPUADR			=>RAMADRo,
		CPURDAT			=>IDAT_RAM,
		CPUWDAT			=>RAM_WDATo,
		CPUWR			=>RAM_WRo,
		CPURD			=>RAM_RDo,
		CPURDV2			=>RAM_RDV2,
		CPUWAIT			=>RAM_WAITi,
		CPUCLK			=>cpuclkb,
		-- CPURSTn			=>CLR_rstn,
		MRAMDAT			=>TCNV_RDAT,
		
		-- The sub CPU memory is in SUBMEM: no sub CPU requests reach the controller.
		SUBADR			=>SUBADR,
		SUBRDAT			=>open,
		SUBWDAT			=>SUBWDAT,
		SUBWR			=>'0',
		SUBRD			=>'0',
		SUBWAIT			=>open,
		SUBCLK			=>subclkb,
		SUBCE_R			=>subce_r,
		SUBCE_F			=>subce_f,
		CPUCE_R			=>cpuce_r,
		CPUCE_F			=>cpuce_f,

		ALURD0			=>GRDAT0,
		ALURD1			=>GRDAT1,
		ALURD2			=>GRDAT2,
		VRAMRSEL		=>GR_RSEL,

		ALUCWD			=>ALUCWD,
		ALUWD0			=>GWDAT0,
		ALUWD1			=>GWDAT1,
		ALUWD2			=>GWDAT2,
		VRAMWE			=>VRAMWEo,
		
		VIDADR			=>GRAMADRW,
		VIDDAT0			=>GRAMDAT0,
		VIDDAT1			=>GRAMDAT1,
		VIDDAT2			=>GRAMDAT2,
		VIDRD			=>GRAMRD,
		VIDWAIT			=>GRAMWAIT,
		
		FDEADR			=>FDE_RADR,
		FDEREQ			=>FDE_REQr,
		FDEWR			=>FDE_RWR,
		FDERDAT			=>FDE_RRDAT,
		FDEWDAT			=>FDE_RWDAT,
		FDEACK			=>FDE_ACK,
		
		FECADR			=>FEC_RADR,
		FECREQ			=>FEC_REQr,
		FECWR			=>FEC_RWR,
		FECRDAT			=>FEC_RRDAT,
		FECWDAT			=>FEC_RWDAT,
		FECACK			=>FEC_ACK,
		
		SNDADR			=>SND_RADR,
		SNDREQ			=>SND_REQr,
		SNDWR				=>SND_RWR,
		SNDRDAT			=>SND_RRDAT(7 downto 0),
		SNDWDAT			=>SND_RWDAT(7 downto 0),
		SNDACK			=>SND_ACK,
		SNDH_Ln			=>'0',

		monout			=>open,
		
		CLOCKM			=>CPUMD,

		memclk			=>rclk,
		rstn			=>srstn
	);

	-- The RAM is filled after the boot ROM download, as a real machine of the RAM
	-- type in the OSD has it at power on, and again at a reset after the type was
	-- changed. RAMTYPECTL decides on clk21m and sends the type with the fill command;
	-- the CPUs are held in reset until the fill is done.
	RTC	:RAMTYPECTL port map(
		OSDTYPE	=>RAMTYPE,
		LDONE	=>LOADER_DONE,
		CPURSTN	=>CPU_rstn,
		FILLDONE	=>FILLDONE21,

		START	=>RTC_START,
		CTYPE	=>RTC_CTYPE,
		BUSY	=>RTC_BUSY,
		ACKD	=>RTC_ACKD,

		RELOK	=>RTC_RELOK,

		clk		=>clk21m
	);
	FILLCMD	:cdc_hs generic map(2,1) port map(
		a_start	=>RTC_START,
		a_data	=>RTC_CTYPE,
		a_busy	=>RTC_BUSY,
		a_done	=>RTC_ACKD,
		a_rdata	=>open,
		a_clk	=>clk21m,
		a_rstn	=>srstn21,

		b_valid	=>FILL_CMD,
		b_data	=>FILL_CTYPE,
		b_rdata	=>"0",
		b_clk	=>rclk,
		b_rstn	=>srstn
	);
	FILL	:RAMFILL port map(
		CMD		=>FILL_CMD,
		CTYPE	=>FILL_CTYPE,
		RAM_WAIT	=>RAM_WAIT,

		ADR		=>CLR_ADR,
		WDAT	=>CLR_WDAT,
		WR		=>CLR_WR,
		OE		=>CLR_OE,

		SADR	=>FILL_SADR,
		SWDAT	=>FILL_SWDAT,
		SWR		=>FILL_SWR,

		DONE	=>FILLDONE,
		RTYPE	=>FILL_RTYPE,

		clk		=>rclk,
		rstn	=>srstn
	);
	FILLDONEs	:cdc_sync2 port map(FILLDONE,FILLDONE21,clk21m);

	-- CPU writes outside graphic VRAM are posted: a real FH has no wait state on
	-- them at 4MHz and one at 8MHz (MEMWAIT), with the SDRAM write done later.
	-- Direct graphic VRAM writes are posted too (GVDP): a real FH waits on them
	-- as long as on a read. In V1H, V2 and the V1S high-speed mode only at 4MHz,
	-- where the FH waits no state on them in the retrace or with the graphic
	-- screen off; the 8MHz counts of GVWAIT were measured with the write held by
	-- SDRAM. Writes through the ALU are posted in V2 at 4MHz, where a real FH
	-- and MA write them as fast as direct writes (WRPOST keeps the ALU state).
	GVDP<='1' when GVAM='0' and (GVSEN='1' or CPUMD='0') else
		'1' when GVAM='1' and CPUMD='0' and MODE=MOD_V2 else
		'0';
	RAM_POST<='1' when CLR_OE='0' and LOADER_OEr='0' and TCNV_BUSUSE='0' and (GVSEL='0' or GVDP='1') else '0';
	-- A posted graphic VRAM write is written with the GraphALU state latched in
	-- WRPOST with it (GVAM, GDM, ALU0-2 and the last read), so a later OUT to
	-- the ALU registers, a read or a CPU reset does not change what it writes.
	-- A direct write writes the CPU byte on the planes latched in WRPOST.
	GVDW<=GVSEL and GVDP;
	GVKIND<=GVDW & GVAM & GDM & ALU2 & ALU1 & ALU0 & LASTD2 & LASTD1 & LASTD0;
	-- Text DMA reads keep to window 1, so the text timing does not change.
	RAM_RDV2<=not TCNV_BUSUSE;
	WRP	:WRPOST generic map(RAMAWIDTH,34) port map(
		RD		=>RAM_RD,
		WR		=>RAM_WR,
		POST	=>RAM_POST,
		ADR		=>RAMADR,
		WDAT	=>RAM_WDAT,
		WE		=>VRAMWE,
		KIND	=>GVKIND,
		WAITo	=>RAM_WAIT,

		oRD		=>RAM_RDo,
		oWR		=>RAM_WRo,
		oADR	=>RAMADRo,
		oWDAT	=>RAM_WDATo,
		oWE		=>VRAMWEo,
		oKIND	=>GVKINDp,
		WAITi	=>RAM_WAITi,

		clk		=>rclk,
		rstn	=>srstn
	);
	-- loader_rstn<=CLR_rstn;
	
	-- The loader waits for the acknowledge on clk21m. RAM_WAIT is combinational:
	-- register it on rclk before it crosses so a glitch can't be taken as the end.
	process(rclk)begin
		if(rclk' event and rclk='1')then
			RAM_WAITr<=RAM_WAIT;
		end if;
	end process;
	LDRACKs	:cdc_sync2 port map(RAM_WAITr,RAM_WAITf,clk21m);
	LOADER_ACK<=not RAM_WAITf;
	
--	CPU_rstn<=rstn and LOADER_DONE and EMUINITDONE;
	-- Once released, the CPUs stay out of reset until the next reset: RTC_RELOK goes
	-- low when only the OSD RAM type is changed, which must not reset them.
	-- They are released only when a transfer of the OSD settings has just been taken
	-- on rclk with the video timing set now, so VTm takes that timing before the
	-- release. cfg_vt is the timing CFGX takes when it starts a transfer.
	-- They wait 100ms with no disk image loading first, so an image mounted at
	-- start-up is in the drive before the boot reads it.
	process(clk21m)begin
		if(clk21m' event and clk21m='1')then
			if(cfg_busy='0')then
				cfg_vt<=cfg_a(10 downto 9);
			end if;
		end if;
	end process;
	process(clk21m,rstn,srstna)begin
		if(rstn='0' or srstna='0')then
			CPU_rstn<='0';
			CPU_relcnt<=0;
		elsif(clk21m' event and clk21m='1')then
			if(LOADER_DONE='1' and EMUINITDONE='1' and RTC_RELOK='1' and EMULOADING='0')then
				if(CPU_relcnt/=SYSCLK*100)then
					CPU_relcnt<=CPU_relcnt+1;
				elsif(cfg_done='1' and cfg_vt=cfg_a(10 downto 9))then
					CPU_rstn<='1';
				end if;
			else
				CPU_relcnt<=0;
			end if;
		end if;
	end process;

	-- CPU_rstn is released in the clk21m domain. Release it again on rclk for
	-- the CPU side, which runs on rclk.
	process(rclk,CPU_rstn)begin
		if(CPU_rstn='0')then
			CPU_rstnrm<='0';
			CPU_rstnr<='0';
		elsif(rclk' event and rclk='1')then
			CPU_rstnrm<='1';
			CPU_rstnr<=CPU_rstnrm;
		end if;
	end process;

	--In 24kHz and 15kHz timing the dot enable is 3 to 6 clocks apart, so the text RAM
	--ports used by the CPU and by TRAMCONV take every clock instead.
	TCROSS_ce<='1' when VT24='1' else vid_ce3;

	--TRAMCONV runs on rclk and takes a step 4 times in 15 clocks: 20.24MHz. Its step
	--counts are set for this step rate.
	process(rclk)begin
		if(rclk' event and rclk='1')then
			if(tcnvcnt=14)then
				tcnvcnt<=0;
			else
				tcnvcnt<=tcnvcnt+1;
			end if;
			if(tcnvcnt=3 or tcnvcnt=7 or tcnvcnt=11 or tcnvcnt=14)then
				tcnv_ce<='1';
			else
				tcnv_ce<='0';
			end if;
		end if;
	end process;

	--not cHS equals cV1S in all four modes, so one bit gives both TMODE and V1S.
	TCNV_V1S<=cV1S;
	TCNV_CPUMD<=CPUMD;

	TRAM	:TEXTRAM port map(
		address_a		=>TRAM_ADR,
		address_b		=>TCNV_TADR,
		clock			=>rclk,
		ce_a			=>TCROSS_ce,
		ce_b			=>'1',	--read by TRAMCONV only, one step (3 or 4 clocks) later
		data_a			=>CPUDAT_W,
		data_b			=>(others=>'0'),
		wren_a			=>TRAM_CE and (not WR_n),
		wren_b			=>'0',
		q_a				=>IDAT_TRAM,
		q_b				=>TCNV_TDAT
	);
	

	T2V	:TRAMCONV
	port map(
	TVRMODE		=>TVRMODE,
	TMODE		=>TCNV_V1S,
	SMODE		=>SMODE,
	COLOR		=>not COLORn,
	ATTRCOLOR	=>ATTRCOLOR,
	SPCHR		=>SPCHR,
	TEXTEN		=>CRTCen and TDMAEN,
	ATTRLEN		=>ATTRLEN,
	TXTLINES	=>TXTLINES,

	V1S			=>TCNV_V1S,
	VMODE		=>CRTC_VMODE,
	CPUMD		=>TCNV_CPUMD,
	VT24		=>VT24,
	VT15		=>VT15,
	TSET		=>CRTC_TSET,
	SETH		=>CRTC_SETH,
	TLINE		=>CRTC_TLINE,
	
	TADR_TOP	=>TRAMTOP,

	TRAM_ADR	=>TCNV_TADR,
	TRAM_DAT	=>TCNV_TDAT,
	
	MRAM_ADR	=>TCNV_RADR,
	MRAM_DAT	=>TCNV_RDAT,
	MRAM_RDn	=>TCNV_RDn,
	MRAM_WAIT	=>RAM_WAIT,
	BUS_USE		=>TCNV_BUSUSE,
	
	BUSREQn		=>BUSRQ_nf,
	BUSACKn		=>BUSACK_n,
	

	TVRAM_ADR	=>TCNV_WADR,
	TVRAM_WDAT	=>TCNV_WDAT,
	TVRAM_WR	=>TCNV_WE,
	
	VRET		=>VRTCr,
	HRET		=>HRTCr,
	-- DONE		=>TCNVDONE,
	DMAREQ		=>TDMA_REQ,
	DMALEN		=>TDMA_LEN,
	DMAROW		=>TDMA_ROW,
	DMNXA		=>TDMA_NXA,
	DMNXR		=>TDMA_NXR,
	DMRLA		=>TDMA_RLA,
	DMRLR		=>TDMA_RLR,
	DMOK		=>TDMA_OK,
	DMWE		=>TDMA_WE,
	DMCF		=>TDMA_CF,
	DMPD		=>TDMA_PD,
	DMSPL		=>TDMA_SPL,
	DMSPM		=>TDMA_SPM,
	DMSPX		=>TDMA_SPX,
	DMSPA		=>TDMA_SPA,
	DMRSA		=>TDMA_RSA,
	
	CPUCE		=>cpuce_r,
	CRTRST		=>CRTC_RST,
	CRTCON		=>CRTCen,
	DMAON		=>TDMAEN,
	CRTCMD		=>CRTC_CMDT,
	DU			=>TCNV_DU,
	clk			=>rclk,
	ce			=>tcnv_ce,
	rstn		=>CPU_rstnr
);
	-- Two clocks to the CPU, as when TRAMCONV ran on clk21m.
	BRQs	:cdc_sync2 port map(BUSRQ_nf,BUSRQ_n,rclk);

	-- V1S and N keep F000h- in main RAM (see memorymaps), so TRAMCONV always
	-- writes the text VRAM there.
	TVRAM_WDAT	<='0' & CPUDAT_W			when cHS='1' and TMODE='0' and TVRMODE='1' else TCNV_WDAT;
	TVRAM_ADR	<="00" & TVRAM_MADR		when cHS='1' and TMODE='0' and TVRMODE='1' else TCNV_WADR;
	TVRAM_WE	<=TVRAM_CE and (not WR_n)	when cHS='1' and TMODE='0' and TVRMODE='1' else TCNV_WE;

tmap	:trammaps generic map(RAMAWIDTH) port map(
	VADR		=>TCNV_RADR,
	
	RAM_ADR		=>VMAP_RADR
);

	TVRAM	:TEXTRAM generic map(9,14) port map(
		address_a		=>TVRAM_ADR,
		address_b		=>CRTC_TADR,
		clock			=>rclk,
		ce_a			=>TCROSS_ce,
		ce_b			=>vid_ce3,
		data_a			=>TVRAM_WDAT,
		data_b			=>(others=>'0'),
		wren_a			=>TVRAM_WE,
		wren_b			=>'0',
		q_a				=>TVRAM_QA,
		q_b				=>TRAM_TDAT
	);
	IDAT_TVRAM<=TVRAM_QA(7 downto 0);
	
	CREG	:CRTCREGS
generic map(
	DATADR	=>x"50",
	CMDADR	=>x"51"
)
port map(
	ADR		=>CPUADR(7 downto 0),
	IORQn	=>IORQ_n,
	WRn		=>WR_n,
	RDn		=>RD_n,
	DATIN	=>CPUDAT_W,
	DATOUT	=>IDAT_CRTR,
	DATOE	=>CRTR_OE,

	CURL	=>CURL,
	CURC	=>CURC,
	CURE	=>CURE,
	CURM	=>CURM,
	CBLINK	=>CBLINK,
	VMODE	=>VMODE,
	CRTCen	=>CRTCen,
	REVERSE	=>REVERSE,
	L		=>TXTLINES,
	S		=>SMODE,
	C		=>CRTC_C,
	AT0		=>ATTRCOLOR,
	SC		=>SPCHR,
	
	ATTR	=>ATTRLEN,

	SETL	=>CRTC_SETL,
	SETR	=>CRTC_SETR,
	SETV	=>CRTC_SETV,
	SETVR	=>CRTC_SETVR,
	SETH	=>CRTC_SETH,
	SETZ	=>CRTC_SETZ,
	SETOK	=>CRTC_SETOK,
	CRTRST	=>CRTC_RST,
	CMDTOG	=>CRTC_CMDT,
	DU		=>TCNV_DU,

	clk		=>rclk,
	rstn	=>CPU_rstnr,
	ce		=>cpuce_f
);


	WAIT_nb<=	(not RAM_WAIT) and JIS_WAITn when RAM_CE='1' else
				TRAM_WAITn when TRAM_CE='1' else
				(not RAM_WAIT) and KNJ_WAITn when KANJI1RD='1' or KANJI2RD='1' else
				IO_WAIT and SLOW_WAITn;
	WAIT_n<=WAIT_nb and M1_WAITn and MEM_WAITn and GV_WAITn and GVS_WAITn;

	
	process(clk21m,srstn21)begin
		if(srstn21='0')then
			KBCLKIN<='1';
			KBDATIN<='1';
		elsif(clk21m' event and clk21m='1')then
			KBCLKIN<=pPs2Clkin;
			KBDATIN<=pPs2Datin;

		end if;
	end process;
	
	pPs2Clkout<=KBCLKOUT;
	pPs2Datout<=KBDATOUT;

	KB	:KBMAP generic map(SYSCLK,100) port map(
	SCANADR	=>KB_SCANADR,
	SCANDAT	=>KB_PS2DAT,
	INITDONE=>KB_INITDONE,

	KBCLKIN	=>KBCLKIN,
	KBCLKOUT=>KBCLKOUT,
	KBDATIN	=>KBDATIN,
	KBDATOUT=>KBDATOUT,

	KBDAT	=>open,
	-- KBRX	=>KBRX,
	KBEN	=>'1',
	USLAYOUT=>cKbUS,
	NUMARROW=>cNumArrow,

	monout	=>open,
	
	clk		=>clk21m,
	rstn	=>CPU_rstn
);

	SKB	:snackbd generic map(SYSCLK) port map(
	EN		=>pSnacKbEn,
	RXD		=>pSnacKbRxd,

	SCANADR	=>KB_SCANADR,
	SCANDAT	=>KB_SNACDAT,

	clk		=>clk21m,
	rstn	=>srstn21
);

	--a key is down when it is down on either keyboard
	KB_SCANDAT<=KB_PS2DAT and KB_SNACDAT;

	KBM	:kbmirror port map(
		ADR		=>CPUADR(7 downto 0),
		IORQn	=>IORQ_n,
		RDn		=>RD_n,
		DAT		=>IDAT_KB,
		OE		=>KB_OE,

		cclk	=>rclk,
		crstn	=>CPU_rstnr,

		SCANADR	=>KB_SCANADR,
		SCANDAT	=>KB_SCANDAT,
		INITDONE=>KB_INITDONE,

		fclk	=>clk21m,
		frstn	=>CPU_rstn
	);
	
	-- With the Sound Board set to OnBoard, N88-BASIC reads as version 1.9, as on the MA. Some software
	-- reads this digit at 79D7h to choose between ports 44h and A8h. The setting is the one
	-- held for the access, as for the sound ports.
	process(rclk)begin
		if(rclk' event and rclk='1')then
			if(MREQ_n='1')then
				sb2m<=cSB2r;
			end if;
		end if;
	end process;
	N88VER<='1' when sb2m='1' and MAP_RADR=ADDR_N88(RAMAWIDTH-1 downto 16) & x"79D7" else '0';

	CPUDAT<=
				IDAT_RAM	when GRAM_M_OE='1' else
				IDAT_ALU	when ALU_OE='1' else
				x"39"		when (N88VER='1' and RAM_CE='1' and RD_n='0') else
				IDAT_RAM	when (RAM_CE='1' and RD_n='0') else
				IDAT_TRAM	when (TRAM_CE='1' and RD_n='0') else
				IDAT_TVRAM	when (TVRAM_CE='1' and RD_n='0') else
				IDAT_MAP	when MAP_OE='1' else
				IDAT_CRTR	when CRTR_OE='1' else
				IDAT_KB		when KB_OE='1' else
				IDAT_IOR30	when IOR30_OE='1' else
				IDAT_IOR31	when IOR31_OE='1' else
				IDAT_IOR32	when IOR32_OE='1' else
				IDAT_IOR40	when IOR40_OE='1' else
				IDAT_IOR6e	when IOR6e_OE='1' else
				IDAT_DMA	when DMA_OE='1' else
				IDAT_PPIFD	when PPIFD_OE='1' else
				IDAT_RAM	when KANJI1RD='1' else
				IDAT_RAM	when KANJI2RD='1' else
				IDAT_PSG	when PSG_OE='1' else
				IDAT_SLOW	when SLOW_OE='1' else
				IDAT_INTC	when INTC_OE='1' else
				(others=>'1') when IORQ_n='0' and RD_n='0' else
				(others=>'Z');
	
--	pMonDBus<=CPUDAT;

	IOW10	:IO_WRS generic map(x"10")port map(CPUADR(7 downto 0),IORQ_n,WR_n,CPUDAT_W,open,open,open,open,C_DO,C_RTC(2),C_RTC(1),C_RTC(0),rclk,CPU_rstnr,cpuce_r);
	IOR30	:IO_RD generic map(x"30")port map(CPUADR(7 downto 0),IORQ_n,RD_n,IDAT_IOR30,IOR30_OE,'1','1','0','1',c20L,c40C,cBT,cN);
	IOW30	:IO_WRS generic map(x"30")port map(CPUADR(7 downto 0),IORQ_n,WR_n,CPUDAT_W,open,open,BS(1),BS(0),MTON,CDS,COLORn,HMODE,rclk,CPU_rstnr,cpuce_r);
	--Port 30h bits for the tape path outside.
	cmt_mton<=MTON;
	cmt_bs<=BS;
	cmt_cds<=CDS;
	DCDs	:cdc_sync2 port map(cmt_dcd,DCD,rclk);
	IOR31	:IO_RD generic map(x"31")port map(CPUADR(7 downto 0),IORQ_n,RD_n,IDAT_IOR31,IOR31_OE,cVer,cHS,'1','1','1','0','0','1');
	IOW31	:IO_WRS generic map(x"31")port map(CPUADR(7 downto 0),IORQ_n,WR_n,CPUDAT_W,open,open,TXT16,GCOLOR,GRAPHEN,RMODE,MMODE,L200,rclk,CPU_rstnr,cpuce_r);
	IO32	:IO_RWS generic map(x"32")port map(CPUADR(7 downto 0),IORQ_n,RD_n,WR_n,CPUDAT_W,IDAT_IOR32,IOR32_OE,SINTM,open,PMODE,TMODE,open,open,EROMSEL1,EROMSEL0,rclk,CPU_rstnr,cpuce_r);
	IO33	:IO_RWS generic map(x"33")port map(CPUADR(7 downto 0),IORQ_n,RD_n,WR_n,CPUDAT_W,IDAT_IOR33,IOR33_OE,open,open,open,open,open,open,open,open,rclk,CPU_rstnr,cpuce_r);
	IOW34	:IO_WRS generic map(x"34")port map(CPUADR(7 downto 0),IORQ_n,WR_n,CPUDAT_W,open,ALU2(1),ALU1(1),ALU0(1),open,ALU2(0),ALU1(0),ALU0(0),rclk,CPU_rstnr,cpuce_r);
	IOW35	:IO_WRS generic map(x"35")port map(CPUADR(7 downto 0),IORQ_n,WR_n,CPUDAT_W,GAM,open,GDM(1),GDM(0),open,PLN(2),PLN(1),PLN(0),rclk,CPU_rstnr,cpuce_r);
	--A PC-8801FH has no port 38h, so writes to it are ignored.
	TVRMODE<='0';
	IOR40	:IO_RD generic map(x"40")port map(CPUADR(7 downto 0),IORQ_n,RD_n,IDAT_IOR40,IOR40_OE,'1','1',VRTC,CDI,cDisk,DCD,VT15,'1');
	IOW40	:IO_WRS generic map(x"40")port map(CPUADR(7 downto 0),IORQ_n,WR_n,CPUDAT_W,sing,pStr,beepen,GHSM,open,CCK,CSTB,open,rclk,CPU_rstnr,cpuce_r);
	IOR6e	:IO_RD generic map(x"6e")port map(CPUADR(7 downto 0),IORQ_n,RD_n,IDAT_IOR6e,IOR6e_OE,not CPUMD,'0','0','1','0','0','0','0');
	IOW53	:IO_WRS generic map(x"53")port map(CPUADR(7 downto 0),IORQ_n,WR_n,CPUDAT_W,open,open,open,open,GxDS(2),GxDS(1),GxDS(0),TEXTDS,rclk,CPU_rstnr,cpuce_r);
	IOWaa	:IO_WRS generic map(x"aa")port map(CPUADR(7 downto 0),IORQ_n,WR_n,CPUDAT_W,S2INTM,open,open,open,open,open,open,open,rclk,CPU_rstnr,cpuce_r);
	TDREG	:TDMAREGS generic map(x"64",x"65",x"68") port map(CPUADR(7 downto 0),IORQ_n,WR_n,CPUDAT_W,TRAMTOP,TRAMLEN,TDMAEN,rclk,CPU_rstnr,cpuce_r,RD_n,IDAT_DMA,DMA_OE,TDMA_REQ,TDMA_LEN,TDMA_NXA,TDMA_NXR,TDMA_RLA,TDMA_RLR,TDMA_OK,TDMA_WE,TDMA_CF,TDMA_PD,TDMA_SPL,TDMA_SPM,TDMA_SPX,TDMA_SPA,TDMA_RSA,TDMA_ROW);
	pStrA<=pStr;
	pStrB<=pStr;
	
	LOWRES<=L200 or GCOLOR;
	
	-- The main CPU sees the lines from the sub CPU's 8255 eight rclk cycles
	-- (about 105 ns) late. At 8MHz this matches the handshake timing measured
	-- on a FH (5 to 12 cycles do); at 4MHz the timing does not change.
	process(rclk)begin
		if(rclk' event and rclk='1')then
			SUB_S2Mdl<=SUB_S2Mdl(24*7-1 downto 0) & SUB_RXS2M & SUB_TXS2M & SUB_HTS2M & SUB_HRS2M;
		end if;
	end process;
	SUB_RXS2Md<=SUB_S2Mdl(24*8-1 downto 24*8-8);
	SUB_TXS2Md<=SUB_S2Mdl(24*8-9 downto 24*8-16);
	SUB_HTS2Md<=SUB_S2Mdl(24*8-17 downto 24*8-20);
	SUB_HRS2Md<=SUB_S2Mdl(24*8-21 downto 24*8-24);

	PPIFD_CSn<='0' when IORQ_n='0' and CPUADR(7 downto 2)="111111" else '1';
	PPIFD	:e8255 port map(
		CSn		=>PPIFD_CSn,
		RDn		=>RD_n,
		WRn		=>WR_n,
		ADR		=>CPUADR(1 downto 0),
		DATIN	=>CPUDAT_W,
		DATOUT	=>IDAT_PPIFD,
		DATOE	=>PPIFD_OE,
		
		PAi		=>SUB_RXS2Md,
		PAo		=>SUB_RXM2S,
		PAoe		=>open,
		PBi		=>SUB_TXS2Md,
		PBo		=>SUB_TXM2S,
		PBoe		=>open,
		PCHi		=>SUB_HTS2Md,
		PCHo		=>SUB_HTM2S,
		PCHoe		=>open,
		PCLi		=>SUB_HRS2Md,
		PCLo		=>SUB_HRM2S,
		PCLoe		=>open,
		
		clk		=>rclk,
		rstn	=>CPU_rstnr,
		ce		=>cpuce_r
	);

	KNJ1	:KANJIROM generic map(x"e8") port map(
		ADR		=>CPUADR(7 downto 0),
		IORQn	=>IORQ_n,
		RDn		=>RD_n,
		WRn		=>WR_n,
		WDAT	=>CPUDAT_W,
		
		KNJADR	=>KANJI1ADR,
		KNJRD	=>KANJI1RD,
		
		clk		=>rclk,
		rstn	=>CPU_rstnr,
		ce		=>cpuce_r
	);

	KNJ2	:KANJIROM generic map(x"ec") port map(
		ADR		=>CPUADR(7 downto 0),
		IORQn	=>IORQ_n,
		RDn		=>RD_n,
		WRn		=>WR_n,
		WDAT	=>CPUDAT_W,
		
		KNJADR	=>KANJI2ADR,
		KNJRD	=>KANJI2RD,
		
		clk		=>rclk,
		rstn	=>CPU_rstnr,
		ce		=>cpuce_r
	);


--	IOWA	:IOWAIT port map(IORQ_n,RD_n,WR_n,IO_WAIT,cpu_clk,srstn);
	-- One wait state on IN and OUT at the sound ports at 8MHz. A real FH and MA wait on IN at
	-- 44h-47h and on OUT at 44h and 46h, whatever is fitted there. OUT at 45h and 47h is taken
	-- to be the same, and so are A8h,A9h,ACh,ADh while Sound Board II is an add-on, as the
	-- onboard OPNA on the MA. With no board, those ports have no wait. The settings are the
	-- ones held for the access (sb2c, sbnc), as for the port (MP) and the chip it reaches.
	process(rclk)begin
		if(rclk' event and rclk='1')then
			if(IORQ_n='1')then
				sb2c<=cSB2r;
				sbnc<=cSBNr;
			end if;
		end if;
	end process;
	FMWSEL<=	'1' when CPUADR(7 downto 2)="010001" else
				'1' when sb2c='0' and sbnc='0' and CPUADR(7 downto 3)&CPUADR(1)="101010" else
				'0';
	MP_FMSEL<=FMWSEL when USE_OPN=5 else '0';
	FMW		:FMWAIT port map(FMWSEL,IORQ_n,RD_n,WR_n,CPUMD,IO_WAIT,rclk,cpuce_f,CPU_rstnr);
	-- One wait state on every opcode fetch in V1S and N at 4MHz, as measured on a real FH.
	V1S4M<='1' when cV1S='1' and CPUMD='0' else '0';
	WAIT_other<=not WAIT_nb;
	-- Wait states on the high-speed RAM (F000h-, block RAM), as measured on a
	-- real FH. They are put in WAIT_nb as for SDRAM, so the other waits count
	-- them or come after them.
	TRWSEL<='1' when TRAM_CE='1' and (RD_n='0' or WR_n='0') else '0';
	TRW		:TRAMWAIT port map(TRWSEL,RD_n,M1_n,CPUMD,cHS,TRAM_WAITn,rclk,cpuce_f,CPU_rstnr);
	-- Wait states on the kanji ROM ports, as measured on a real FH: 2 at 8MHz.
	KNJWSEL<=KANJI1RD or KANJI2RD;
	KNJW	:KNJWAIT port map(KNJWSEL,CPUMD,KNJ_WAITn,rclk,cpuce_f,CPU_rstnr);
	-- Reads of the dictionary ROM, as measured on a MA2: one wait state more
	-- than a main RAM read at 8MHz (2 in all), none at 4MHz.
	JISW	:KNJWAIT generic map(2) port map(JISYO_RD,CPUMD,JIS_WAITn,rclk,cpuce_f,CPU_rstnr);
	M1W		:M1WAIT port map(M1_n,MREQ_n,WAIT_other,V1S4M,M1_WAITn,rclk,cpuce_f,CPU_rstnr);
	-- Wait states on graphic VRAM reads and writes, as measured on a real FH:
	-- V1H and V2, and V1S when the ALU is in use or in the high-speed mode.
	GVSEL<='1' when RAM_CE='1' and CPUADR(15 downto 14)="11" and GWME='0' and JISYO_RD='0' and (RD_n='0' or WR_n='0') else '0';
	-- 40h bit 4 selects the V1S graphic high-speed mode. On a real FH it removes the
	-- slowdown of a selected graphic VRAM and gives its accesses the V1H/V2 wait.
	-- Only V1S with the graphic screen on, as measured; N keeps the normal mode.
	GHSMv<='1' when MODE=MOD_V1S and GRAPHEN='1' and GHSM='1' else '0';
	GVEN<='1' when cHS='1' else
		'1' when MODE=MOD_V1S and GVAM='1' else
		'1' when GHSMv='1' and GVAM='0' else
		'0';
	GV_other<=not (WAIT_nb and M1_WAITn and MEM_WAITn);
	GV_M1W<=not M1_WAITn;
	-- With the graphic screen off, a real FH gives graphic VRAM accesses the
	-- retrace wait also while the screen is drawn.
	GVRET<=VRTCr or not GRAPHEN;
	-- In 24kHz timing, V1H and V2 hold writes back while the screen is drawn,
	-- as measured on a real FH (GVWQ).
	GVQEN<='1' when T24='1' and cHS='1' and GRAPHEN='1' else '0';
	GVWQ0	:GVWQ port map(GVSEL,WR_n,CPUMD,GVQEN,GVQWAIT,HRTCr,VRTCr,rclk,cpuce_f,CPU_rstnr);
	GVW		:GVWAIT port map(GVSEL,GV_M1W,CPUMD,GVEN,GV_WAITn,rclk,cpuce_f,CPU_rstnr,GVRET,GVQWAIT,VT15,T24,LOWRES,HRTCr);
	-- V1S and N stop the CPU while graphic VRAM is selected for direct access
	-- (5Ch-5Eh) and the graphic screen is being displayed, except in a window
	-- at the head of each line, as measured on a MA2. The CPU is stopped by its
	-- bus request, so it stops at the end of a machine cycle, not inside one. The
	-- bus cycle after the OUT that selects graphic VRAM still goes, unless a byte
	-- of the text DMA comes before it.
	GVSTRsel<='1' when cV1S='1' and G_PLANESEL='1' and GVAM='0' and GRAPHEN='1' and GHSMv='0' else '0';
	GVSTR<=GVSTRsel and not VRTCr;
	BUSSEL<='1' when (MREQ_n='0' or IORQ_n='0') and (RD_n='0' or WR_n='0' or M1_n='0') else '0';	-- (M1_n: an interrupt acknowledge)
	process(rclk)begin
		if(rclk' event and rclk='1')then
			BUSSELr<=BUSSEL;
			if(GVSTRsel='0')then
				GVARM<='0';
			elsif((BUSSEL='1' and BUSSELr='0') or BUSACK_n='0')then
				GVARM<='1';
			end if;
			GVHLD<=GVARM and GVSTR and not GVWIN;
		end if;
	end process;
	BUSRQ_nc<=BUSRQ_n and not GVHLD;
	-- The window, in rclk from the start of HRTC. A line of 31kHz is half a line
	-- of 15kHz, so there the 15kHz window opens on every second line, from the
	-- first displayed one. With a short horizontal retrace a MA2 does not stop
	-- the CPU at all.
	GVWLEN<=404 when T24='1' and CPUMD='0' else 405 when T24='1' else 933 when CPUMD='0' else 932;
	GVWSHL<=534 when T24='1' else 1124 when VT15='1' else 0;
	process(rclk)begin
		if(rclk' event and rclk='1')then
			pHRTC<=HRTCr;
			if(VT24='1' or VRTCr='1')then
				GVWALT<='0';
			elsif(HRTCr='1' and pHRTC='0')then
				GVWALT<=not GVWALT;
			end if;
			if(HRTCr='1' and pHRTC='0' and GVWALT='0')then
				GVWCNT<=0;
			elsif(GVWCNT/=2047)then
				GVWCNT<=GVWCNT+1;
			end if;
			if(HRTCr='0' and pHRTC='1')then
				if(GVWCNT<GVWSHL)then
					GVWSHB<='1';
				else
					GVWSHB<='0';
				end if;
			end if;
			if(GVWCNT<GVWLEN or GVWSHB='1')then
				GVWIN<='1';
			else
				GVWIN<='0';
			end if;
		end if;
	end process;
	-- Gives the 8MHz memory wait of a real FH to posted writes, which SDRAM
	-- does not hold.
	MEMSEL<='1' when MREQ_n='0' and (RD_n='0' or WR_n='0') else '0';
	PWSEL<='1' when RAM_POST='1' and RAM_CE='1' and WR_n='0' else '0';
	MEMEN<=PWSEL and CPUMD;
	M1_HOLD<=not M1_WAITn;
	MEMW	:MEMWAIT port map(MEMSEL,WAIT_other,M1_HOLD,MEMEN,MEM_WAITn,rclk,cpuce_f,CPU_rstnr);
	-- Wait states on graphic VRAM reads and writes in V1S and N with direct
	-- access, as measured on a real FH and a MA2. GVWAIT above covers the ALU.
	GVSEN<='1' when cV1S='1' and GVAM='0' and GHSMv='0' else '0';
	GVSW	:GVSWAIT port map(GVSEL,GV_other,CPUMD,GVSTR,GVSEN,GVS_WAITn,rclk,cpuce_f,CPU_rstnr,T24);
	
	process(rclk,srstn)begin
		if(srstn='0')then
			slowclk<='0';
			clkcount<=500000;
		elsif(rclk' event and rclk='1')then
			if(cpuce_r='1')then
				if(clkcount>0)then
					clkcount<=clkcount-1;
				else
					slowclk<=not slowclk;
					clkcount<=500000;
				end if;
			end if;
		end if;
	end process;

	CRTC_TDAT<=	TRAM_TDAT;
	
	CRT	:CRTCP port map(
	IORQn		=>IORQ_n,
	WRn			=>WR_n,
	ADR			=>CPUADR(7 downto 0),
	WDAT		=>CPUDAT_W,
	PALEN		=>'1',
	
	TRAM_ADR	=>CRTC_TADR,
	TRAM_DAT	=>CRTC_TDAT,
	
	GRAMADR		=>GRAMADR,
	GRAMRD		=>GRAMRD,
	GRAMWAIT	=>GRAMWAIT,
	GRAMDAT0	=>GRAMDAT0,
	GRAMDAT1	=>GRAMDAT1,
	GRAMDAT2	=>GRAMDAT2,
	
	ROUT		=>vidR3,
	GOUT		=>vidG3,
	BOUT		=>vidB3,
	VIDEN		=>vidEN,
	
	HSYNC		=>vidHS,
	VSYNC		=>vidVS,
	
	HMODE		=>HMODE,		-- 1:80chars 0:40chars
	VMODE		=>VMODE,		-- 1:25lines 0:20lines
	PMODE		=>PMODE,		-- 1:512 colors 0:8 colors
	TXTMODE		=>'0',
	
	GRAPHEN		=>GRAPHEN,
	LOWRES		=>LOWRES,
	GCOLOR		=>GCOLOR,
	MONOEN		=>not GxDS,
	TXTEN		=>((not TEXTDS) and TXTen and CRTCen and TDMAEN and not TCNV_DU),
	CRTCEN		=>CRTCen,
	REVERSE		=>REVERSE,
	
	CURL		=>CRTC_CURL,
	CURC		=>CRTC_CURC,
	CURE		=>CRTC_CURE,
	CURM		=>CURM,
	CBLINK		=>CBLINK,
	
	--HRTC		=>VID_HRTC,
	--VRTC		=>VID_VRTC,
	HRTC		=>HRTC,
	VRTC		=>VRTC,
	CURVMODE	=>CRTC_VMODE,
	
	FRAMWADR	=>FRAMADDR,
	FRAMWDAT	=>FRAMWDAT,
	FRAMWR	=>FRAMWR,
	FRAM8WR	=>FRAM8WR,
	
	gclk		=>gclk,
	CE3			=>vid_ce3,
	cpuclk		=>rclk,
	cpuce		=>cpuce_r,
	clk			=>rclk,
	rstn		=>CPU_rstnr,

	VT24		=>VT24,
	VT15		=>VT15,
	TXT16		=>TXT16,
	CTYPE		=>CRTC_C,
	SETL		=>CRTC_SETL,
	SETR		=>CRTC_SETR,
	SETV		=>CRTC_SETV,
	SETVR		=>CRTC_SETVR,
	SETH		=>CRTC_SETH,
	SETZ		=>CRTC_SETZ,
	SETOK		=>CRTC_SETOK,
	TSET		=>CRTC_TSET,
	TLINE		=>CRTC_TLINE
	);

	vidR8<=vidR3 & vidR3 & vidR3(2 downto 1);
	vidG8<=vidG3 & vidG3 & vidG3(2 downto 1);
	vidB8<=vidB3 & vidB3 & vidB3(2 downto 1);
	
	process(rclk,srstn)begin
		if(srstn='0')then
			hdmiclk<='0';
		elsif(rclk' event and rclk='1')then
		 if(vid_ce3='1')then
			hdmiclk<=not hdmiclk;
		 end if;
		end if;
	end process;
	
	pVideoR<=vidR8;
	pVideoG<=vidG8;
	pVideoB<=vidB8;
	pVideoVS<=vidVS;
	pVideoHS<=VidHS;
	pVideoEn<=vidEN;
	pVideoClk<=gclk;
	
	CRTC_CURL<=	CURL;
	CRTC_CURC<=	CURC;
	CRTC_CURE<=	CURE;
	
	-- The RTC finds the edges of STB and CCK on clk21m: bring both in first.
	RTCSTBs	:cdc_sync2 port map(CSTB,CSTB21,clk21m);
	RTCCKs	:cdc_sync2 port map(CCK,CCK21,clk21m);
	U_RTC	:rtc4990MiSTer generic map(SYSCLK_HZ,x"00") port map(
		DCLK	=>CCK21,
		DIN		=>C_DO,
		DOUT	=>CDIo,
		C		=>C_RTC,
		CS		=>'1',
		STB		=>not CSTB21,
		OE		=>'1',

		RTCIN	=>sysrtc,

		sclk	=>clk21m,
		rstn	=>srstn21
	);
	-- DOUT selects among clk21m registers and can glitch when the selection changes,
	-- so register it on clk21m before it crosses to rclk.
	process(clk21m)begin
		if(clk21m' event and clk21m='1')then
			CDIf<=CDIo;
		end if;
	end process;
	CDIs	:cdc_sync2 port map(CDIf,CDI,rclk);

	PCLKG	:unchchata port map(not pjoya(1),pclk,rclk,srstn,cpuce_r);
	
	TIMP600	:sftclk generic map(SYSCLK_HZ,600,1) port map("0",RTI,clk21m,srstn21);
	
	-- The fill writes the sub CPU RAM through the same port while the sub CPU is in
	-- reset (CPU_rstn waits for the fill).
	SUBM_ADR<=ADDR_SUBRAM(RAMAWIDTH-1 downto 16) & "01" & FILL_SADR when FILL_SWR='1' else SUBADR;
	SUBM_WDAT<=FILL_SWDAT when FILL_SWR='1' else SUBWDAT;
	SUBM_WR<=FILL_SWR or SUBWR;
	SUBM	:SUBMEM generic map(RAMAWIDTH) port map(
		ADR		=>SUBM_ADR,
		WR		=>SUBM_WR,
		WDAT	=>SUBM_WDAT,
		RDAT	=>SUBRDAT,

		LDADR	=>LOADER_ADR(12 downto 0),
		LDDAT	=>LOADER_WDAT,
		LDWR	=>SUBROMWR,

		clk		=>rclk
	);
	SUBWAIT<='0';

	SUBU	:SUBunitsMiSTer generic map(SYSCLK,RAMCLK,RAMAWIDTH) port map(
		RAMADR			=>SUBADR,
		RAMRDAT			=>SUBRDAT,
		RAMWDAT			=>SUBWDAT,
		RAMWR			=>SUBWR,
		RAMRD			=>SUBRD,
		RAMWAIT			=>SUBWAIT,
		
		SUBIO_PAI		=>SUB_TXM2S,
		SUBIO_PAO		=>SUB_TXS2M,
		SUBIO_PBI		=>SUB_RXM2S,
		SUBIO_PBO		=>SUB_RXS2M,
		SUBIO_PCHI		=>SUB_HRM2S,
		SUBIO_PCHO		=>SUB_HRS2M,
		SUBIO_PCLI		=>SUB_HTM2S,
		SUBIO_PCLO		=>SUB_HTS2M,
		
		FD_SYNC			=>pFd_sync,
		
		MTSAVEON		=>MTSAVE,
		

	--MiSTer diskimage
		mist_mounted	=>mist_mounted,
		mist_readonly	=>mist_readonly,
		mist_imgsize	=>mist_imgsize,

		mist_lba			=>mist_lba,
		mist_rd			=>mist_rd,
		mist_wr			=>mist_wr,
		mist_ack			=>mist_ack,

		mist_buffaddr	=>mist_buffaddr,
		mist_buffdout	=>mist_buffdout,
		mist_buffdin	=>mist_buffdin,
		mist_buffwr		=>mist_buffwr,
		
		FDE_ADDR		=>FDE_ADDR,
		FDE_RD			=>open,	--FDE reads follow the address in sdrbridge
		FDE_WR			=>FDE_WR,
		FDE_WDAT		=>FDE_WDAT,
		FDE_RDAT		=>FDE_RDAT,
		FDE_RAMWAIT		=>FDE_RAMWAIT,
		
		FEC_ADDR		=>FEC_ADDR,
		FEC_RD			=>FEC_RD,
		FEC_WR			=>FEC_WR,
		FEC_WDAT		=>FEC_WDAT,
		FEC_RDAT		=>FEC_RDAT,
		FEC_RAMWAIT		=>FEC_RAMWAIT,
		
		mondat	=>subdat,

		EMUINITDONE		=>EMUINITDONE,
		EMULOADING		=>EMULOADING,
		EMUBUSY			=>open,
		FDCBUSY			=>pLed,
		CPUCLK			=>SUBCLK,
		CE_R			=>subce_r,
		MAMODE			=>cSB2r,
		CE_F			=>subce_f,
		clk21m			=>clk21m,
		ramclk			=>rclk,
		pclk			=>emuclk,
		vclk			=>gclk,
		srstn			=>srstn21,
		rstn			=>CPU_rstn
	);

	process(rclk)begin
		if(rclk' event and rclk='1')then
			pMonDbus<=subdat;
		end if;
	end process;
	
-- The mouse uses the strobe on clk21m: bring it in first.
MSTBs	:cdc_sync2 port map(pStr,pStr21,clk21m);
busmouse	:ps2mouse port map(
	clk		=> clk21m,
	reset	=> not CPU_rstn,
	strobe	=> pStr21,
	data	=> mdata,
	ps2_mouse	=> ps2_mouse
);

OPNS	:sftgen generic map(2) port map(2,OPNsft,clk21m,srstn21);	--22.222/2=11.111MHz

process(clk21m) begin
	if (clk21m' event and clk21m='1') then
		if (cInDev='0') then
			pJoy <= pJoyA and pJoyB;
		else
			pJoy <= mdata;
		end if;
	end if;
end process;

	selopn	:if USE_OPN=1 generate
		
		PSG_CEn<=IORQ_n when CPUADR(7 downto 1)="0100010" else '1';		--0x44,45

		FMS	:OPN generic map(16) port map(
			DIN		=>CPUDAT_W,
			DOUT	=>IDAT_PSG,
			DOE		=>PSG_OE,
			CSn		=>PSG_CEn,
			ADR0	=>CPUADR(0),
			RDn		=>RD_n,
			WRn		=>WR_n,
			INTn	=>INTn_OPN,
			
			snd		=>snddatL,
			
			PAOUT	=>open,
			PAIN	=>"1111" & pJoy(3 downto 0),
			PAOE	=>open,
			
			PBOUT	=>open,
			PBIN	=>"111111" & pJoy(5 downto 4),
			PBOE	=>open,

			clk		=>clk21m,
			cpuclk	=>rclk,
			sft		=>OPNsft,
			rstn	=>CPU_rstn,
			cpuce	=>cpuce_r,
			rstnc	=>CPU_rstnr
		);
		
		PCMADDR	<=(others=>'0');
		PCMRD		<='0';
		PCMWR		<='0';
		PCMWDAT	<=(others=>'0');
		snddatR<=BEEPSND;
		
	end generate;
	selopna	:if USE_OPN=2 generate

		PSG_CEn<=IORQ_n when CPUADR(7 downto 2)="010001" else '1';		--0x44,45,46,47
	
		FMS	:OPNA generic map(16) port map(
			DIN		=>CPUDAT_W,
			DOUT	=>IDAT_PSG,
			DOE		=>PSG_OE,
			CSn		=>PSG_CEn,
			ADR		=>CPUADR(1 downto 0),
			RDn		=>RD_n,
			WRn		=>WR_n,
			INTn	=>INTn_OPN,
			
			sndL		=>sndL,
			sndR		=>sndR,
			sndPSG	=>sndPSG,
		
			PAOUT	=>open,
			PAIN	=>"1111" & pJoy(3 downto 0),
			PAOE	=>open,
			
			PBOUT	=>open,
			PBIN	=>"111111" & pJoy(5 downto 4),
			PBOE	=>open,

			RAMADDR	=>PCMADDR,
			RAMRD		=>PCMRD,
			RAMWR		=>PCMWR,
			RAMRDAT	=>PCMRDAT,
			RAMWDAT	=>PCMWDAT,
			RAMWAIT	=>PCMRWAIT,

			clk		=>clk21m,
			cpuclk	=>rclk,
			sft		=>OPNsft,
			rstn	=>CPU_rstn,
			cpuce	=>cpuce_r,
			rstnc	=>CPU_rstnr
		);
		
		sndmixL	:average generic map(16) port map(sndL,monosnd,snddatL);
		sndmixR	:average generic map(16) port map(sndR,monosnd,snddatR);
	
		monos	:average generic map(16) port map(sndPSG,BEEPsnd,monosnd);
		
	end generate;
	seljt03	:if USE_OPN=3 generate

		PSG_CEn<=IORQ_n when CPUADR(7 downto 1)="0100010" else '1';		--0x44,45
		PSG_OE<='1' when CPUADR(7 downto 1)="0100010" and IORQ_n='0' and RD_n='0' else '0';
		
		FMDDS: DDS_OPN generic map(624,3125) port map (
			rst		=>not srstna,
			clk		=>clk21m,
			enable	=>cen_opn
		);

		FMS: JT03 port map (
			rst		=>not CPU_rstn,
			clk		=>clk21m,
			cen		=>cen_opn,
			din		=>CPUDAT_W,
			addr	=>CPUADR(0),
			cs_n	=>PSG_CEn,
			wr_n	=>WR_n,

			dout	=>IDAT_PSG,
			irq_n	=>INTn_OPN,

			IOA_in	=>"1111" & pJoy(3 downto 0),
			IOB_in	=>"111111" & pJoy(5 downto 4),
			IOA_out	=>open,
			IOB_out	=>open,
			IOA_oe	=>open,
			IOB_oe	=>open,

			psg_A	=>open,
			psg_B	=>open,
			psg_C	=>open,
			fm_snd	=>sndFM,
			psg_snd	=>sndPSG(14 downto 3),
			snd		=>open,

			snd_sample =>open,
			debug_view	=>open
		);
		
		PCMADDR	<=(others=>'0');
		PCMRD		<='0';
		PCMWR		<='0';
		PCMWDAT	<=(others=>'0');

		sndPSG(15)<='0';
		sndPSG(2 downto 0)<="000";

		sndL <= sndFM + sndPSG;

		sndmix	:average generic map(16) port map(sndL,BEEPsnd,snddatL);
		
		snddatR<=snddatL;
	end generate;
	seljtopna	:if USE_OPN=4 generate

		PSG_CEn<=IORQ_n when CPUADR(7 downto 2)="010001" else '1';		--0x44,45,46,47
		PSG_OE<='1' when CPUADR(7 downto 2)="010001" and IORQ_n='0' and RD_n='0' else '0';

		FMDDS: DDS_OPN generic map(1248,3125) port map (
			rst		=>not srstna,
			clk		=>clk21m,
			enable	=>cen_opn
		);

		FMS: JTOPNA port map (
			rst		=>not CPU_rstn,
			clk		=>clk21m, 
			cen		=>cen_opn,
			din		=>CPUDAT_W,
			addr	=>CPUADR(1 downto 0),
			cs_n	=>PSG_CEn,
			wr_n	=>WR_n,
			rd_n	=>RD_n,

			dout	=>IDAT_PSG,
			irq_n	=>INTn_OPN,

			IOA_in	=>"1111" & pJoy(3 downto 0),
			IOB_in	=>"111111" & pJoy(5 downto 4),
			IOA_out	=>open,
			IOB_out	=>open,
			IOA_oe	=>open,
			IOB_oe	=>open,

			adpcm_addr	=>PCMADDR,
			adpcm_roe	=>PCMRD,
			adpcm_wr	=>PCMWR,
			adpcm_din	=>PCMRDAT,
			adpcm_dout	=>PCMWDAT,
			adpcm_wait	=>PCMRWAIT,

			fm_snd_right	=>sndFMR,
			fm_snd_left		=>sndFML,
			psg_snd		=>sndPSG(13 downto 2)

		);
		
		sndPSG(15 downto 14)<="00";
		sndPSG(1 downto 0)<="00";

		sndL <= sndFML + sndPSG;
		sndR <= sndFMR + sndPSG;

		sndmixL	:average generic map(16) port map(sndL,BEEPsnd,snddatL);
		sndmixR	:average generic map(16) port map(sndR,BEEPsnd,snddatR);
			
	end generate;
	selDualFM	:if USE_OPN=5 generate
		--The CPU reaches both chips through MP, which picks the chip and holds the address and data.
		INTn_OPN<= INTn_SB1 when (cSB2='0') else INTn_SB2;
		INTn_FM2<= INTn_SB2 when (cSB2='0' and cSBN='0') else '1';

		PSG_OE	<= '0';
		IDAT_PSG<= (others=>'1');

		-- 7.9872MHz from clk21m = 2125/112 MHz (18.973214MHz): 1654/3929 is 0.39 ppm slow
		FMDDS: DDS_OPN generic map(1654,3929) port map (
			rst		=>not srstna,
			clk		=>clk21m,
			enable	=>cen_opna
		);

		-- cen divider for OPN
		process(srstna,cSB2,clk21m) begin
			if (srstna='0' or cSB2='1') then
				cen_4m <= '0';
			elsif (clk21m' event and clk21m='1') then
				if (cen_opna='1') then
					cen_4m <= not cen_4m;
				end if;
			end if;
		end process;
		cen_opn <= cen_opna and cen_4m;

		-- 44h status remnant: 125 ms (2371652 clk21m), restarted by a 44h read within 10 ms (189732)
		-- bus remnant: bit 5 fades 60 ms (1138393) and the other bits 4.0 s (75892857) after the last write
		FMSB1: JT03 generic map (rd_hold=>2371652, rd_refresh=>189732, bus_hold=>75892857, bus_hold5=>1138393) port map (
			rst		=>not CPU_rstn,
			clk		=>clk21m,
			cen		=>cen_opn,
			din		=>FM_WDAT,
			addr	=>SB1_ADR,
			cs_n	=>SB1_WRn and SB1_RDn,
			wr_n	=>SB1_WRn,
			rd_n	=>SB1_RDn,

			dout	=>IDAT_SB1,
			irq_n	=>INTn_SB1,

			IOA_in	=>"1111" & pJoy(3 downto 0),
			IOB_in	=>"111111" & pJoy(5 downto 4),
			IOA_out	=>open,
			IOB_out	=>open,
			IOA_oe	=>open,
			IOB_oe	=>open,

			psg_A	=>open,
			psg_B	=>open,
			psg_C	=>open,
			fm_snd	=>sndFM,
			psg_snd	=>sndPSG(14 downto 3),
			snd		=>open,

			snd_sample =>open,
			debug_view	=>open
		);
		sndPSG(15)<='0';
		sndPSG(2 downto 0)<="000";

		-- 44h status remnant: 110 ms (2087054 clk21m)
		-- bus remnant: fades 0.85 s (16127232) after the last write; 47h follows the register selected at 46h
		FMSB2: JTOPNA generic map (rd_hold=>2087054, rd_refresh=>0, bus_hold=>16127232, read_bus_hi=>1) port map (
			rst		=>not CPU_rstn,
			clk		=>clk21m, 
			cen		=>cen_opna,
			din		=>FM_WDAT,
			addr	=>SB2_ADR,
			cs_n	=>SB2_CEn,
			wr_n	=>SB2_WRn,
			rd_n	=>SB2_RDn,

			dout	=>IDAT_SB2,
			irq_n	=>INTn_SB2,

			IOA_in	=>"1111" & pJoy(3 downto 0),
			IOB_in	=>"111111" & pJoy(5 downto 4),
			IOA_out	=>open,
			IOB_out	=>open,
			IOA_oe	=>open,
			IOB_oe	=>open,

			adpcm_addr	=>PCMADDR,
			adpcm_roe	=>PCMRD,
			adpcm_wr	=>PCMWR,
			adpcm_din	=>PCMRDAT,
			adpcm_dout	=>PCMWDAT,
			adpcm_wait	=>PCMRWAIT,

			fm_snd_right	=>sndFMR,
			fm_snd_left		=>sndFML,
			psg_snd		=>sndPSG2(13 downto 2)

		);
		
		sndPSG2(15 downto 14)<="00";
		sndPSG2(1 downto 0)<="00";

		--Sum in 18 bits and saturate to 16 (the 16-bit sum wrapped around)
		sndFMLb <= (others=>'0') when cSBN='1' else sndFML;
		sndFMRb <= (others=>'0') when cSBN='1' else sndFMR;
		sndPSG2b <= (others=>'0') when cSBN='1' else sndPSG2;
		sndCw <= (sndFM(15)&sndFM(15)&sndFM) + ("00"&sndPSG) + ("00"&sndPSG2b);
		sndLw <= sndCw + (sndFMLb(15)&sndFMLb(15)&sndFMLb);
		sndRw <= sndCw + (sndFMRb(15)&sndFMRb(15)&sndFMRb);
		sndL <= x"7fff" when sndLw(17)='0' and sndLw(16 downto 15)/="00" else x"8000" when sndLw(17)='1' and sndLw(16 downto 15)/="11" else sndLw(15 downto 0);
		sndR <= x"7fff" when sndRw(17)='0' and sndRw(16 downto 15)/="00" else x"8000" when sndRw(17)='1' and sndRw(16 downto 15)/="11" else sndRw(15 downto 0);

		sndmixL	:average generic map(16) port map(sndL,BEEPsnd,snddatL);
		sndmixR	:average generic map(16) port map(sndR,BEEPsnd,snddatR);
			
	end generate;

	pJoyA<=(others=>'Z');
	pJoyB<=(others=>'Z');
	
	beep	:beeposc generic map(2400,SYSCLK) port map(beepsig,clk21m,rstn);
	
	sings	:singspk port map(sing,beepen,beepsig,BEEPsnd,clk21m,rstn);

	pSndL<=snddatL;
	pSndR<=snddatR;

	MP	:mainport port map(
		IORQn	=>IORQ_n,
		RDn		=>RD_n,
		WRn		=>WR_n,
		M1n		=>M1_n,
		ADR		=>CPUADR(7 downto 0),
		WDAT	=>CPUDAT_W,
		RDAT	=>IDAT_SLOW,
		OE		=>SLOW_OE,
		WAITn	=>SLOW_WAITn,
		FMSEL	=>MP_FMSEL,
		SB2C	=>sb2c,

		cclk	=>rclk,
		crstn	=>CPU_rstnr,

		COM_CSn	=>COM_CSn,
		COM_RDn	=>COM_RDn,
		COM_WRn	=>COM_WRn,
		COM_C_Dn=>COM_C_Dn,
		COM_WDAT=>COM_WDAT,
		COM_RDAT=>IDAT_COM,

		FM_WDAT	=>FM_WDAT,
		FM_CEN	=>cen_opna,
		FM1_WRn	=>SB1_WRn,
		FM1_RDn	=>SB1_RDn,
		FM1_ADR	=>SB1_ADR,
		FM1_RDAT=>IDAT_SB1,
		FM2_CSn	=>SB2_CEn,
		FM2_WRn	=>SB2_WRn,
		FM2_RDn	=>SB2_RDn,
		FM2_ADR	=>SB2_ADR,
		FM2_RDAT=>IDAT_SB2,

		fclk	=>clk21m,
		frstn	=>CPU_rstn
	);

	--A tape rate applies only under the x16 factor those rates are worked out for.
	COM_vDIV<=	conv_std_logic_vector(CMT_DIV_600,11)  when cmt_clk_sel="01" and COM_MODE_BAUD="10" else
				conv_std_logic_vector(CMT_DIV_1200,11) when cmt_clk_sel="10" and COM_MODE_BAUD="10" else
				conv_std_logic_vector(COM_DIV,11);
	COMB	:clkdiv generic map(11) port map(COM_vDIV,COM_clk,clk21m,srstn21);
	cmt_mode<=COM_MODE_BAUD & COM_MODE_CLEN & COM_MODE_PEN & COM_MODE_PEV & COM_MODE_STOP;
	
	USART	:e8251 port map(
		WRn		=>COM_WRn,
		RDn		=>COM_RDn,
		C_Dn	=>COM_C_Dn,
		CSn		=>COM_CSn,
		DATIN	=>COM_WDAT,
		DATOUT	=>IDAT_COM,
		DATOE	=>open,
		
		TXD		=>pCOM_TxD,
		RxD		=>pCOM_RxD,
		
		DSRn	=>'0',
		DTRn	=>open,
		RTSn	=>pCOM_RTS,
		CTSn	=>pCOM_CTS and BS(1),
		
		TxRDY	=>open,
		TxEMP	=>open,
		RxRDY	=>INT_COMRX,
		
		MODE_BAUD	=>COM_MODE_BAUD,
		MODE_CLEN	=>COM_MODE_CLEN,
		MODE_PEN	=>COM_MODE_PEN,
		MODE_PEV	=>COM_MODE_PEV,
		MODE_STOP	=>COM_MODE_STOP,
		
		TxCn	=>COM_clk,
		RxCn	=>COM_clk,
		
		clk		=>clk21m,
		rstn	=>CPU_rstn
	);

	process(clk21m,srstn21)begin
		if(srstn21='0')then
			TXTen<='1';
			TenSW<='0';
		elsif(clk21m' event and clk21m='1')then
			if(pPsw(1)='0' and TenSW='1')then
				TXTen<=not TXTen;
			end if;
			TenSW<=pPsw(1);
		end if;
	end process;


	end MAIN;
