LIBRARY	IEEE;
USE	IEEE.STD_LOGIC_1164.ALL;
USE	IEEE.NUMERIC_STD.ALL;
USE	IEEE.STD_LOGIC_UNSIGNED.ALL;
use work.FDC_sectinfo.all;
use work.FDC_timing.all;

entity SUBunitsMiSTer is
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
	mist_held		:in std_logic_vector(1 downto 0)	:="00";	-- as in diskemu_mister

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
	MAMODE			:in std_logic;	-- '1': no opcode fetch wait, as on the MA
	CPUCLK			:in std_logic;
	-- High for one ramclk cycle where CPUCLK rises / falls. The sub CPU side
	-- runs on ramclk and advances only on these cycles.
	CE_R			:in std_logic;
	CE_F			:in std_logic;
	clk21m			:in std_logic;
	ramclk			:in std_logic;
	pclk			:in std_logic;
	vclk			:in std_logic;
	srstn			:in std_logic;
	rstn			:in std_logic;

	-- Savestates. SS_HOLD freezes the sub CPU side; the CPU itself, IOf8r and INTC stop with CE_R and CE_F,
	-- which the SDRAM controller stops while its HOLD is '1': the two must be the same signal.
	-- SS_HOLD reaches registers on ramclk and on clk21m, so it changes only on an edge they share. The
	-- DIRSets come only while it is '1', each on the clock of its part.
	-- the sub CPU (REG and REGX of T80a_ce, REGX in the upper 104 bits, and its register file
	-- through RFA, RFRD, RFWE, RFDI, RFDO); its clock enables hold it
	SS_BND			:out std_logic;
	SS_REG			:out std_logic_vector(187 downto 0);
	SS_DIRSet		:in std_logic	:='0';
	SS_DIR			:in std_logic_vector(187 downto 0)	:=(others=>'0');
	SS_RFA			:in std_logic_vector(2 downto 0)	:="000";
	SS_RFRD			:in std_logic	:='0';
	SS_RFWE			:in std_logic	:='0';
	SS_RFDI			:in std_logic_vector(15 downto 0)	:=(others=>'0');
	SS_RFDO			:out std_logic_vector(15 downto 0);
	-- the sub CPU's 8255 (e8255's REG, DIRSet, DIR; HOLD while frozen)
	SS_HOLD			:in std_logic	:='0';
	SS_PPI_REG		:out std_logic_vector(60 downto 0);
	SS_PPI_DIRSet	:in std_logic	:='0';
	SS_PPI_DIR		:in std_logic_vector(60 downto 0)	:=(others=>'0');
	-- the rest of the sub CPU side on ramclk: M1WAIT, the latches at F4h and F8h, the F8h read
	-- detector and the interrupt acknowledge (M1WAIT 0, IOf4 1-9, IOf8 10-18, IOf8r 19-20, INTC 21),
	-- and the FDC port's cclk side (FDP 22-67)
	SS_RS_REG		:out std_logic_vector(67 downto 0);
	SS_RS_DIRSet	:in std_logic	:='0';
	SS_RS_DIR		:in std_logic_vector(67 downto 0)	:=(others=>'0');
	-- the small parts on clk21m: SPIN0 (0-23), SPIN1 (24-47), FDCBUSY (48), MTS0 (49-76), MTS1 (77-104),
	-- the half-ms tick of FDT (105-129), the synchronizers RV0s, RV1s, MON0Ss, MON1Ss (130-137) and
	-- FECC (138-155), and the FDC port's fclk side (FDP 156-197)
	SS_CS_REG		:out std_logic_vector(197 downto 0);
	SS_CS_DIRSet	:in std_logic	:='0';
	SS_CS_DIR		:in std_logic_vector(197 downto 0)	:=(others=>'0');
	-- the FDC (FDCs and its parts, on clk21m; the layout is FDCs' REG)
	SS_FD_REG		:out std_logic_vector(1955 downto 0);
	SS_FD_DIRSet	:in std_logic	:='0';
	SS_FD_DIR		:in std_logic_vector(1955 downto 0)	:=(others=>'0');
	SS_FD_IDLE		:out std_logic;	-- no command executing, no drive seeking and nothing of a write left
									-- for an image (FDCs' SSIDLE and diskemu_mister's SSWRIDLE)
	-- the disk emulator (diskemu_mister and its parts, on clk21m; the layout is diskemu_mister's REG),
	-- and whether it may be saved now (SSIDLE: no image being loaded or written back)
	SS_DE_REG		:out std_logic_vector(4126 downto 0);
	SS_DE_DIRSet	:in std_logic	:='0';
	SS_DE_DIR		:in std_logic_vector(4126 downto 0)	:=(others=>'0');
	SS_DE_IDLE		:out std_logic;
	SS_DE_DK		:out std_logic_vector(7 downto 0);	-- the drives (diskemu_mister's SSDK)
	SS_DE_SIG		:out std_logic_vector(31 downto 0)	-- the disks in them (diskemu_mister's SSSIG)
);
end SUBunitsMiSTer;

architecture MAIN of SUBunitsMiSTer is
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
        CE_F        : in std_logic;
        BND         : out std_logic;
        REG         : out std_logic_vector(83 downto 0);
        REGX        : out std_logic_vector(103 downto 0);
        DIRSet      : in std_logic := '0';
        DIR         : in std_logic_vector(83 downto 0) := (others => '0');
        DIRX        : in std_logic_vector(103 downto 0) := (others => '0');
        RFA         : in std_logic_vector(2 downto 0) := "000";
        RFRD        : in std_logic := '0';
        RFWE        : in std_logic := '0';
        RFDI        : in std_logic_vector(15 downto 0) := (others => '0');
        RFDO        : out std_logic_vector(15 downto 0)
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
	rstn	:in std_logic;
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(0 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(0 downto 0)	:=(others=>'0')
);
end component;

component mmapsub
generic(
	awidth	:integer	:=25
);
port(
	CPU_ADR		:in std_logic_vector(15 downto 0);
	CPU_MREQn	:in std_logic;
	CPU_WRn		:in std_logic;
	
	RAM_ADR		:out std_logic_vector(awidth-1 downto 0);
	RAM_CE		:out std_logic;
	
	clk			:in std_logic;
	rstn		:in std_logic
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
	ce		:in std_logic := '1';
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(8 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(8 downto 0)	:=(others=>'0')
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
	rstn	:in std_logic
);
end component;

component IO_DETAC
generic(
	IOADR	:in std_logic_vector(7 downto 0)	:=x"00"
);
port(
	ADR		:in std_logic_vector(7 downto 0);
	IORQn	:in std_logic;
	ACn		:in std_logic;

	det		:out std_logic;

	clk		:in std_logic;
	rstn	:in std_logic;
	ce		:in std_logic := '1';
	REG		:out std_logic_vector(1 downto 0);
	DIRSet	:in std_logic := '0';
	DIR		:in std_logic_vector(1 downto 0) := "00"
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
	ce		:in std_logic := '1';

	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(60 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(60 downto 0)	:=(others=>'0')
);
end component;

component INTSUB
port(
	IORQn	:in std_logic;
	MREQn	:in std_logic;
	RDn		:in std_logic;
	WRn		:in std_logic;
	M1n		:in std_logic;
	DATOUT	:out std_logic_vector(7 downto 0);
	DATOE	:out std_logic;

	
	cpuclk	:in std_logic;
	rstn	:in std_logic;
	ce		:in std_logic := '1';
	REG		:out std_logic_vector(0 downto 0);
	DIRSet	:in std_logic := '0';
	DIR		:in std_logic_vector(0 downto 0) := "0"
);
end component;

component FDtiming
generic(
	sysclk	:integer	:=21477		--in kHz
);
port(
	drv0sel		:in std_logic;		--0:300rpm 1:360rpm
	drv1sel		:in std_logic;
	drv0sele	:in std_logic;		--1:speed selectable
	drv1sele	:in std_logic;

	drv0hd		:in std_logic;
	drv0hdi		:in std_logic;		--IBM 1.44MB format
	drv1hd		:in std_logic;
	drv1hdi		:in std_logic;		--IBM 1.44MB format
	
	drv0hds		:out std_logic;
	drv1hds		:out std_logic;
	
	drv0int		:out integer range 0 to (BR_300_D*sysclk/1000000);
	drv1int		:out integer range 0 to (BR_300_D*sysclk/1000000);
	drv0f		:out integer range 0 to (BR_300_D*sysclk*16+31250)/62500;
	drv0m		:out integer range 0 to (BR_300_D*sysclk*16+31250)/62500;
	drv1f		:out integer range 0 to (BR_300_D*sysclk*16+31250)/62500;
	drv1m		:out integer range 0 to (BR_300_D*sysclk*16+31250)/62500;
	
	hmssft		:out std_logic;
	
	clk			:in std_logic;
	rstn		:in std_logic;
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(24 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(24 downto 0)	:=(others=>'0')
);
end component;

component  FDCs
generic(
	maxtrack	:integer	:=85;
	maxbwidth	:integer	:=88;
	maxfwidth	:integer	:=88*256;
	fracin		:boolean	:=false;
	rdytout		:integer	:=800;
	preseek		:std_logic	:='0';
	sysclk		:integer	:=20;
	oneclk		:boolean	:=false;
	ndrive		:integer	:=4
);
port(
	RDn		:in std_logic;
	WRn		:in std_logic;
	CSn		:in std_logic;
	A0		:in std_logic;
	WDAT	:in std_logic_vector(7 downto 0);
	RDAT	:out std_logic_vector(7 downto 0);
	DATOE	:out std_logic;
	DACKn	:in std_logic;
	DRQ		:out std_logic;
	TC		:in std_logic;
	INTn	:out std_logic;
	INTEV	:out std_logic;
	WAITIN	:in std_logic	:='0';

	WREN	:out std_logic;		--pin24
	WRBIT	:out std_logic;		--pin22
	RDBIT	:in std_logic;		--pin30
	STEP	:out std_logic;		--pin20
	SDIR	:out std_logic;		--pin18
	WPRT	:in std_logic;		--pin28
	track0	:in std_logic;		--pin26
	index	:in std_logic;		--pin8
	side	:out std_logic;		--pin32
	usel	:out std_logic_vector(1 downto 0);
	READY	:in std_logic;		--pin34
	readyv	:in std_logic_vector(3 downto 0);
	TWOSIDE	:in std_logic_vector(3 downto 0);
	
	int0	:in integer range 0 to maxbwidth;
	int1	:in integer range 0 to maxbwidth;
	int2	:in integer range 0 to maxbwidth;
	int3	:in integer range 0 to maxbwidth;
	intf0	:in integer range 0 to maxfwidth	:=0;
	intf1	:in integer range 0 to maxfwidth	:=0;
	intf2	:in integer range 0 to maxfwidth	:=0;
	intf3	:in integer range 0 to maxfwidth	:=0;
	intm0	:in integer range 0 to maxfwidth	:=0;
	intm1	:in integer range 0 to maxfwidth	:=0;
	intm2	:in integer range 0 to maxfwidth	:=0;
	intm3	:in integer range 0 to maxfwidth	:=0;
	
	td0		:in std_logic;
	td1		:in std_logic;
	td2		:in std_logic;
	td3		:in std_logic;
	
	hmssft	:in std_logic;		--0.5msec
	
	busy	:out std_logic;
	mfm		:out std_logic;
	
	ismode	:in std_logic	:='1';
	
	sclk	:in std_logic;
	fclk	:in std_logic;
	rstn	:in std_logic;
	sce		:in std_logic := '1';
	rstns	:in std_logic;
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(1955 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(1955 downto 0)	:=(others=>'0');
	SSIDLE	:out std_logic
);
end component;

component cdc_sync2
port(
	d		:in std_logic;
	q		:out std_logic;

	clk		:in std_logic;
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(1 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(1 downto 0)	:="00"
);
end component;

component fdcport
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
	crstn	:in std_logic;

	fCSn	:out std_logic;
	fRDn	:out std_logic;
	fWRn	:out std_logic;
	fA0		:out std_logic;
	fWDAT	:out std_logic_vector(7 downto 0);
	fRDAT	:in std_logic_vector(7 downto 0);
	fTC		:out std_logic;
	fINTEV	:in std_logic;

	fclk	:in std_logic;
	frstn	:in std_logic;
	HOLD	:in std_logic	:='0';
	REGC	:out std_logic_vector(45 downto 0);
	DIRSetC	:in std_logic	:='0';
	DIRC	:in std_logic_vector(45 downto 0)	:=(others=>'0');
	REGF	:out std_logic_vector(41 downto 0);
	DIRSetF	:in std_logic	:='0';
	DIRF	:in std_logic_vector(41 downto 0)	:=(others=>'0')
);
end component;

component FDC
generic(
	maxtrack	:integer	:=85;
	maxbwidth	:integer	:=88;
	sysclk		:integer	:=20
);
port(
	RDn		:in std_logic;
	WRn		:in std_logic;
	CSn		:in std_logic;
	A0		:in std_logic;
	WDAT	:in std_logic_vector(7 downto 0);
	RDAT	:out std_logic_vector(7 downto 0);
	DATOE	:out std_logic;
	DACKn	:in std_logic;
	DRQ		:out std_logic;
	TC		:in std_logic;
	INTn	:out std_logic;

	WREN	:out std_logic;		--pin24
	WRBIT	:out std_logic;		--pin22
	RDBIT	:in std_logic;		--pin30
	STEP	:out std_logic;		--pin20
	SDIR	:out std_logic;		--pin18
	WPRT	:in std_logic;		--pin28
	track0	:in std_logic;		--pin26
	index	:in std_logic;		--pin8
	side	:out std_logic;		--pin32
	usel	:out std_logic_vector(1 downto 0);
	READY	:in std_logic;		--pin34
	
	int0	:in integer range 0 to maxbwidth;
	int1	:in integer range 0 to maxbwidth;
	int2	:in integer range 0 to maxbwidth;
	int3	:in integer range 0 to maxbwidth;
	
	td0		:in std_logic;
	td1		:in std_logic;
	td2		:in std_logic;
	td3		:in std_logic;
	hmssft	:in std_logic;		--0.5msec
	
	busy	:out std_logic;
	mfm		:out std_logic;
	
	mon0	:out std_logic_vector(7 downto 0);
	mon1	:out std_logic_vector(7 downto 0);
	mon2	:out std_logic_vector(7 downto 0);
	mon3	:out std_logic_vector(7 downto 0);
	mon4	:out std_logic_vector(7 downto 0);
	mon5	:out std_logic_vector(7 downto 0);
	mon6	:out std_logic_vector(7 downto 0);
	mon7	:out std_logic_vector(7 downto 0);

	clk		:in std_logic;
	rstn	:in std_logic
);
end component;

component dc2ry
generic(
	delay	:integer	:=100
);
port(
	USEL	:in std_logic_vector(1 downto 0);
	BUSY	:in std_logic;
	DSKCHGn	:in std_logic;
	RDBITn	:in std_logic;
	INDEXn	:in std_logic;
	
	READYn	:out std_logic;
	READYV	:out std_logic_vector(3 downto 0);
	
	clk		:in std_logic;
	rstn	:in std_logic
);
end component;

component MTsave
generic(
	SYS_CLK	:integer	:=20;
	DELAY	:integer	:=4000
);
port(
	MTIN	:in std_logic;
	EN		:in std_logic;
	READY	:in std_logic;
	MTOUT	:out std_logic;
	
	SAVEON	:in std_logic;
	
	clk		:in std_logic;
	rstn	:in std_logic;
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(27 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(27 downto 0)	:=(others=>'0')
);
end component;

component intchk
generic(
	interval	:integer	:=100;
	chk			:integer	:=10
);
port(
	en			:out std_logic;
	clk			:in std_logic;
	rstn		:in std_logic
);
end component;

component diskemu_mister is
generic(
	fclkfreq		:integer	:=30000;
	sclkfreq		:integer	:=10000;
	fdwait	:integer	:=10;
	sramuse	:boolean	:=true;
	sasiuse	:boolean	:=true
);
port(

--SASI
	sasi_din	:in std_logic_vector(7 downto 0)	:=(others=>'0');
	sasi_dout	:out std_logic_vector(7 downto 0);
	sasi_sel	:in std_logic						:='0';
	sasi_bsy	:out std_logic;
	sasi_req	:out std_logic;
	sasi_ack	:in std_logic						:='0';
	sasi_io		:out std_logic;
	sasi_cd		:out std_logic;
	sasi_msg	:out std_logic;
	sasi_rst	:in std_logic						:='0';

--FDD
	fdc_useln	:in std_logic_vector(1 downto 0)	:=(others=>'1');
	fdc_motorn	:in std_logic_vector(1 downto 0)	:=(others=>'1');
	fdc_readyn	:out std_logic;
	fdc_wrenn	:in std_logic						:='1';
	fdc_wrbitn	:in std_logic						:='1';
	fdc_rdbitn	:out std_logic;
	fdc_stepn	:in std_logic						:='1';
	fdc_sdirn	:in std_logic						:='1';
	fdc_track0n	:out std_logic;
	fdc_indexn	:out std_logic;
	fdc_siden	:in std_logic						:='1';
	fdc_wprotn	:out std_logic;
	fdc_eject	:in std_logic_vector(1 downto 0)	:=(others=>'0');
	fdc_indisk	:out std_logic_vector(1 downto 0)	:=(others=>'0');
	fdc_trackwid:in std_logic						:='1';	--1:2HD/2DD 0:2D
	fdc_dencity	:in std_logic						:='1';	--1:2HD 0:2DD/2D
	fdc_rpm		:in std_logic						:='0';	--1:360rpm 0:300rpm
	fdc_mfm		:in std_logic						:='1';
	
--FD emulator
	fde_tracklen:out std_logic_vector(13 downto 0);
	fde_ramaddr	:out std_logic_vector(22 downto 0);
	fde_ramrdat	:in std_logic_vector(15 downto 0);
	fde_ramwdat	:out std_logic_vector(15 downto 0);
	fde_ramwr	:out std_logic;
	fde_ramwait	:in std_logic;
	fec_ramaddrh :out std_logic_vector(14 downto 0);
	fec_ramaddrl :in std_logic_vector(7 downto 0);
	fec_ramwe	:in std_logic;
	fec_ramrdat	:out std_logic_vector(15 downto 0);
	fec_ramwdat	:in std_logic_vector(15 downto 0);
	fec_ramrd	:out std_logic;
	fec_ramwr	:out std_logic;
	fec_rambusy	:in std_logic;

	fec_fdsync	:in std_logic_Vector(1 downto 0);
--SRAM
	sram_cs		:in std_logic						:='0';
	sram_addr	:in std_logic_vector(12 downto 0)	:=(others=>'0');
	sram_rdat	:out std_logic_vector(15 downto 0);
	sram_wdat	:in std_logic_vector(15 downto 0)	:=(others=>'0');
	sram_rd		:in std_logic						:='0';
	sram_wr		:in std_logic_vector(1 downto 0)	:="00";
	sram_wp		:in std_logic						:='0';
	
	sram_ld		:in std_logic;
	sram_st		:in std_logic;

--MiSTer diskimage
	mist_mounted	:in std_logic_vector(3 downto 0);	--SRAM & HDD & FDD1 &FDD0
	mist_readonly	:in std_logic_vector(3 downto 0);
	mist_imgsize	:in std_logic_vector(63 downto 0);
	mist_held		:in std_logic_vector(1 downto 0)	:="00";	-- as in diskemu_mister

	mist_lba		:out std_logic_vector(31 downto 0);
	mist_rd			:out std_logic_vector(3 downto 0);
	mist_wr			:out std_logic_vector(3 downto 0);
	mist_ack		:in std_logic_vector(3 downto 0);

	mist_buffaddr	:in std_logic_vector(8 downto 0);
	mist_buffdout	:in std_logic_vector(7 downto 0);
	mist_buffdin	:out std_logic_vector(7 downto 0);
	mist_buffwr		:in std_logic;
	
--common
	initdone	:out std_logic;
	fdloading	:out std_logic;	-- an image is waiting to be loaded or being loaded
	busy		:out std_logic;
	fclk		:in std_logic;
	sclk		:in std_logic;
	rclk		:in std_logic;
	rstn		:in std_logic;

	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(4127-1 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(4127-1 downto 0)	:=(others=>'0');
	SSIDLE	:out std_logic;
	SSWRIDLE	:out std_logic;
	SSDK	:out std_logic_vector(7 downto 0);
	SSSIG	:out std_logic_vector(31 downto 0)
);
end component;

component FECcont
generic(
	SDRAWIDTH	:integer	:=22
);
port(
	HIGHADDR	:in std_logic_vector(15 downto 0);
	BUFADDR		:out std_logic_vector(7 downto 0);
	RD			:in std_logic;
	WR			:in std_logic;
	RDDAT		:out std_logic_vector(15 downto 0);
	WRDAT		:in std_logic_vector(15 downto 0);
	BUFRD		:out std_logic;
	BUFWR		:out std_logic;
	BUFWAIT		:in std_logic;
	BUSY		:out std_logic;
	
	SDR_ADDR	:out std_logic_vector(SDRAWIDTH-1 downto 0);
	SDR_RD		:out std_logic;
	SDR_WR		:out std_logic;
	SDR_RDAT	:in std_logic_vector(15 downto 0);
	SDR_WDAT	:out std_logic_vector(15 downto 0);
	SDR_WAIT	:in std_logic;
	
	clk			:in std_logic;
	rstn		:in std_logic;
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(17 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(17 downto 0)	:=(others=>'0')
);
end component;

signal	CPUrstn	:std_logic;
signal	SS_REGX,SS_DIRX	:std_logic_vector(103 downto 0);	-- REGX and DIRX of the CPU (NMI, below)
-- CPUrstn with its release synchronised to ramclk, for the logic on ramclk
signal	CPUrstnrm	:std_logic;
signal	CPUrstnr	:std_logic;
signal	EMUINITDONEb	:std_logic;
signal	IDAT	:std_logic_vector(7 downto 0);
signal	CPUDAT	:std_logic_vector(7 downto 0);
signal	CPUDAT_W	:std_logic_vector(7 downto 0);
-- signal	IDAT_IO12	:std_logic_vector(7 downto 0);
-- signal	IO12_OE		:std_logic;
signal	IDAT_PPI	:std_logic_vector(7 downto 0);
signal	PPI_OE		:std_logic;
signal	IDAT_FDC	:std_logic_vector(7 downto 0);
signal	FDC_OE		:std_logic;
signal	IDAT_INT	:std_logic_vector(7 downto 0);
signal	INT_OE		:std_logic;
signal	ADR			:std_logic_Vector(15 downto 0);
signal	MREQn		:std_logic;
signal	IORQn		:std_logic;
signal	M1n			:std_logic;
signal	RDn			:std_logic;
signal	WRn			:std_logic;
signal	RAMCE		:std_logic;
signal	INTn		:std_logic;
signal	FDC_WAITn	:std_logic;
signal	M1_WAITn	:std_logic;
signal	M1_other	:std_logic;
signal	M1_en		:std_logic;
signal	fFDC_CSn	:std_logic;
signal	fFDC_RDn	:std_logic;
signal	fFDC_WRn	:std_logic;
signal	fFDC_A0		:std_logic;
signal	fFDC_WDAT	:std_logic_vector(7 downto 0);
signal	fFDC_RDAT	:std_logic_vector(7 downto 0);
signal	fFDC_TC		:std_logic;
signal	fFDC_INTEV	:std_logic;
signal	TD1,TD0		:std_logic;
signal	RV1,RV0		:std_logic;
signal	RV1f,RV0f	:std_logic;
signal	MON1,MON0	:std_logic;
signal	TC			:std_logic;
signal	FDC_CEn		:std_logic;
signal	FD_USEL		:std_logic_vector(1 downto 0);
-- signal	FD_HDS		:std_logic_vector(1 downto 0);
signal	FD_hmssft	:std_logic;
signal	FD_int0		:integer range 0 to (BR_300_D*sysclk/1000000);
signal	FD_int1		:integer range 0 to (BR_300_D*sysclk/1000000);
signal	FD_f0,FD_m0,FD_f1,FD_m1	:integer range 0 to (BR_300_D*sysclk*16+31250)/62500;
signal	PPI_CSn		:std_logic;
signal	PSEN		:std_logic;
signal	FDC_BUSY	:std_logic;
signal	FDCBUSYb	:std_logic;	-- FDCBUSY, read back by the save and restore
signal	MONEN		:std_logic;
-- signal	FDDEN		:std_logic;
signal	EN1,EN0		:std_logic;
signal	MON1S,MON0S	:std_logic;
signal	MON1Sf,MON0Sf	:std_logic;

signal	FDC_USELn	:std_logic_vector(3 downto 0);
signal	FDC_MOTORn	:std_logic_vector(3 downto 0);
signal	FDC_WRENn	:std_logic;
signal	FDC_WRBITn	:std_logic;
signal	FDC_RDBITn	:std_logic;
signal	FDC_STEPn	:std_logic;
signal	FDC_SDIRn	:std_logic;
signal	FDC_TRACK0n	:std_logic;
signal	FDC_INDEXn	:std_logic;
signal	FDC_SIDEn	:std_logic;
signal	FDC_WPROTn	:std_logic;
signal	FDC_MFM		:std_logic;
signal	FDC_INDISK	:std_logic_vector(1 downto 0);
signal	FDC_TS		:std_logic_vector(1 downto 0);
constant SPINUP	:integer	:=sysclk*470;	--0.47 s, measured on a PC-8801MA
signal	SPIN0,SPIN1	:integer range 0 to SPINUP;
signal	FDC_READY	:std_logic;
signal	FDE_EMUEN	:std_logic_vector(1 downto 0);
signal	TDSEL		:std_logic;
signal	RVSEL		:std_logic;

signal	fec_ramaddrh :std_logic_vector(14 downto 0);
signal	fec_ramaddrl :std_logic_vector(7 downto 0);
signal	fec_ramwe	:std_logic;
signal	fec_ramrdat	:std_logic_vector(15 downto 0);
signal	fec_ramwdat	:std_logic_vector(15 downto 0);
signal	fec_ramrd	:std_logic;
signal	fec_ramwr	:std_logic;
signal	fec_rambusy	:std_logic;
signal	fde_ramwr	:std_logic;
signal	fde_cpyen	:std_logic;

signal	fd_idle,de_wridle	:std_logic;	-- SS_FD_IDLE: the FDC's part and the disk emulator's
begin

	CPUrstn<=rstn and EMUINITDONEb;

	-- CPUrstn is released in the clk21m domain. Release it again on ramclk.
	process(ramclk,CPUrstn)begin
		if(CPUrstn='0')then
			CPUrstnrm<='0';
			CPUrstnr<='0';
		elsif(ramclk' event and ramclk='1')then
			CPUrstnrm<='1';
			CPUrstnr<=CPUrstnrm;
		end if;
	end process;

	mondat<=CPUDAT;
	cpu:T80a_ce generic map(0)port map(
       RESET_n		=>CPUrstnr,
        CLK_n		=>ramclk,
        WAIT_n		=>not RAMWAIT and FDC_WAITn and M1_WAITn,
        INT_n       =>INTn,
--        INT_n       =>'1',
        NMI_n       =>'1',
        BUSRQ_n     =>'1',
        M1_n        =>M1n,
        MREQ_n      =>MREQn,
        IORQ_n      =>IORQn,
        RD_n        =>RDn,
        WR_n        =>WRn,
        RFSH_n      =>open,
        HALT_n      =>open,
        BUSAK_n     =>open,
        A           =>ADR,
        D           =>CPUDAT,
        DOUT        =>CPUDAT_W,
        CE_R        =>CE_R,
        CE_F        =>CE_F,
        BND         =>SS_BND,
        REG         =>SS_REG(83 downto 0),
        REGX        =>SS_REGX,
        DIRSet      =>SS_DIRSet,
        DIR         =>SS_DIR(83 downto 0),
        DIRX        =>SS_DIRX,
        RFA         =>SS_RFA,
        RFRD        =>SS_RFRD,
        RFWE        =>SS_RFWE,
        RFDI        =>SS_RFDI,
        RFDO        =>SS_RFDO
	);
	-- NMI_n is '1' here, so OldNMI_n, NMI_s and NMICycle (REGX 47-45) are 1, 0 and 0 whenever SS_BND is '1'
	SS_REG(187 downto 84)<=SS_REGX(103 downto 48) & "100" & SS_REGX(44 downto 0);
	SS_DIRX<=SS_DIR(187 downto 132) & "100" & SS_DIR(128 downto 84);

	-- A FH's sub CPU takes one wait state in every opcode fetch. An MA's does not,
	-- so the wait is left out with the OnBoard sound board (MAMODE).
	M1_other<=RAMWAIT or not FDC_WAITn;
	M1_en<=not MAMODE;
	M1W		:M1WAIT port map(M1n,MREQn,M1_other,M1_en,M1_WAITn,ramclk,CE_F,CPUrstnr,
		SS_HOLD,SS_RS_REG(0 downto 0),SS_RS_DIRSet,SS_RS_DIR(0 downto 0));

	mmap	:mmapsub generic map(awidth) port map(
		CPU_ADR		=>ADR,
		CPU_MREQn	=>MREQn,
		CPU_WRn		=>WRn,
	
		RAM_ADR		=>RAMADR,
		RAM_CE		=>RAMCE,
		
		clk			=>ramclk,
		rstn		=>CPUrstnr
	);
	
	CPUDAT<=	IDAT_INT	when INT_OE='1'  else
				RAMRDAT when RAMCE='1' and RDn='0' else
				-- IDAT_IO12	when IO12_OE='1' else
				IDAT_PPI	when PPI_OE='1' else
				IDAT_FDC	when FDC_OE='1'  else
				--Nothing else answers an I/O read. The bus floats high, as on a real PC-8801FH.
				(others=>'1') when IORQn='0' and RDn='0' else
				(others=>'Z');
	
	RAMWDAT<=CPUDAT_W;
	RAMWR<=RAMCE and not WRn;
	RAMRD<=RAMCE and not RDn;
	
--	IO12	:IO_RWS generic map(x"12") port map(ADR(7 downto 0),IORQn,RDn,WRn,CPUDAT,IDAT_IO12,IO12_OE,monout(7),monout(6),monout(5),monout(4),monout(3),monout(2),monout(1),monout(0),CPUCLK,CPUrstn);
	IOf4	:IO_WRS generic map(x"f4") port map(ADR(7 downto 0),IORQn,WRn,CPUDAT_W,open,open,open,open,TD1,TD0,RV1,RV0,ramclk,CPUrstnr,CE_R,
		SS_HOLD,SS_RS_REG(9 downto 1),SS_RS_DIRSet,SS_RS_DIR(9 downto 1));
	--The FDC and the disk emulation set the bit length from the density bits on clk21m.
	--Bring each bit over on its own, so a change can't reach some of their registers a clock early.
	RV0s	:cdc_sync2 port map(RV0,RV0f,clk21m,SS_HOLD,SS_CS_REG(131 downto 130),SS_CS_DIRSet,SS_CS_DIR(131 downto 130));
	RV1s	:cdc_sync2 port map(RV1,RV1f,clk21m,SS_HOLD,SS_CS_REG(133 downto 132),SS_CS_DIRSet,SS_CS_DIR(133 downto 132));
	IOf8	:IO_WRS generic map(x"f8") port map(ADR(7 downto 0),IORQn,WRn,CPUDAT_W,open,open,open,open,PSEN,open,MON1S,MON0S,ramclk,CPUrstnr,CE_R,
		SS_HOLD,SS_RS_REG(18 downto 10),SS_RS_DIRSet,SS_RS_DIR(18 downto 10));
	IOf8r	:IO_DETAC generic map(x"f8") port map(ADR(7 downto 0),IORQn,RDn,TC,ramclk,CPUrstnr,CE_R,
		SS_RS_REG(20 downto 19),SS_RS_DIRSet,SS_RS_DIR(20 downto 19));
	
	TDSEL<=TD0 when FD_USEL="00" else TD1 when FD_USEL="01" else '0';
	RVSEL<=RV0f when FD_USEL="00" else RV1f when FD_USEL="01" else '0';
	
	FDC_MOTORn<="11" & not MON1 & not MON0;
	FDC_CEn<='0' when IORQn='0' and ADR(7 downto 1)="1111101" else '1';
	PPI_CSn<='0' when IORQn='0' and ADR(7 downto 2)="111111" else '1';
	PPI	:e8255 port map(
		CSn		=>PPI_CSn,
		RDn		=>RDn,
		WRn		=>WRn,
		ADR		=>ADR(1 downto 0),
		DATIN	=>CPUDAT_W,
		DATOUT	=>IDAT_PPI,
		DATOE	=>PPI_OE,
		
		PAi		=>SUBIO_PAI,
		PAo		=>SUBIO_PAO,
		PAoe		=>open,
		PBi		=>SUBIO_PBI,
		PBo		=>SUBIO_PBO,
		PBoe		=>open,
		PCHi		=>SUBIO_PCHI,
		PCHo		=>SUBIO_PCHO,
		PCHoe		=>open,
		PCLi		=>SUBIO_PCLI,
		PCLo		=>SUBIO_PCLO,
		PCLoe		=>open,
		
		clk		=>ramclk,
		rstn	=>CPUrstnr,
		ce		=>CE_R,

		HOLD	=>SS_HOLD,
		REG		=>SS_PPI_REG,
		DIRSet	=>SS_PPI_DIRSet,
		DIR		=>SS_PPI_DIR
	);
	
	INTC	:INTSUB port map(IORQn,MREQn,RDn,WRn,M1n,IDAT_INT,INT_OE,ramclk,CPUrstnr,CE_R,
		SS_RS_REG(21 downto 21),SS_RS_DIRSet,SS_RS_DIR(21 downto 21));
	
	FDT	:FDtiming generic map(sysclk) port map(
		drv0sel		=>'0',
		drv1sel		=>'0',
		drv0sele		=>'0',
		drv1sele		=>'0',
	
		drv0hd		=>RV0f,
		drv0hdi		=>'1',		--IBM 1.44MB format
		drv1hd		=>RV1f,
		drv1hdi		=>'1',		--IBM 1.44MB format
		
		--drv0hds		=>FD_HDS(0),
		--drv1hds		=>FD_HDS(1),
		
		drv0int		=>FD_int0,
		drv1int		=>FD_int1,
		drv0f		=>FD_f0,
		drv0m		=>FD_m0,
		drv1f		=>FD_f1,
		drv1m		=>FD_m1,
		
		hmssft		=>FD_hmssft,
		
		clk			=>clk21m,
		rstn		=>CPUrstn,
		HOLD		=>SS_HOLD,
		REG			=>SS_CS_REG(129 downto 105),
		DIRSet		=>SS_CS_DIRSet,
		DIR			=>SS_CS_DIR(129 downto 105)
	);
	
	--The FDC runs on clk21m only; fdcport carries the CPU's accesses over.
	FDP	:fdcport port map(
		CSn		=>FDC_CEn,
		RDn		=>RDn,
		WRn		=>WRn,
		A0		=>ADR(0),
		WDAT	=>CPUDAT_W,
		RDAT	=>IDAT_FDC,
		DATOE	=>FDC_OE,
		WAITn	=>FDC_WAITn,
		INTn	=>INTn,
		TC		=>TC,

		cclk	=>ramclk,
		ce		=>CE_R,
		crstn	=>CPUrstnr,

		fCSn	=>fFDC_CSn,
		fRDn	=>fFDC_RDn,
		fWRn	=>fFDC_WRn,
		fA0		=>fFDC_A0,
		fWDAT	=>fFDC_WDAT,
		fRDAT	=>fFDC_RDAT,
		fTC		=>fFDC_TC,
		fINTEV	=>fFDC_INTEV,

		fclk	=>clk21m,
		frstn	=>CPUrstn,

		HOLD	=>SS_HOLD,
		REGC	=>SS_RS_REG(67 downto 22),
		DIRSetC	=>SS_RS_DIRSet,
		DIRC	=>SS_RS_DIR(67 downto 22),
		REGF	=>SS_CS_REG(197 downto 156),
		DIRSetF	=>SS_CS_DIRSet,
		DIRF	=>SS_CS_DIR(197 downto 156)
	);

	FD	:FDCs generic map(
	maxtrack	=>85,
	maxbwidth	=>(BR_300_D*sysclk/1000000),
	maxfwidth	=>(BR_300_D*sysclk*16+31250)/62500,
	fracin		=>true,
	sysclk		=>sysclk/1000,
	oneclk		=>true,
	ndrive		=>2			-- readyv is "1100" below: drives 2 and 3 are never ready
)
port map(
	RDn		=>fFDC_RDn,
	WRn		=>fFDC_WRn,
	CSn		=>fFDC_CSn,
	A0		=>fFDC_A0,
	WDAT	=>fFDC_WDAT,
	RDAT	=>fFDC_RDAT,
	DATOE	=>open,
	DACKn	=>'1',
	DRQ		=>open,
	TC		=>fFDC_TC,
	INTn	=>open,
	INTEV	=>fFDC_INTEV,

	WREN	=>FDC_WRENn,
	WRBIT	=>FDC_WRBITn,
	RDBIT	=>FDC_RDBITn,
	STEP	=>FDC_STEPn,
	SDIR	=>FDC_SDIRn,
	WPRT	=>FDC_WPROTn,
	track0	=>FDC_TRACK0n,
	index	=>FDC_INDEXn,
	side	=>FDC_SIDEn,
	usel	=>FD_USEL,
	READY	=>FDC_READY,	-- The actual chip is active high, but here it's active low.
	readyv	=>"1100",
	TWOSIDE	=>"00" & FDC_TS,
	
	int0	=>FD_int0,
	int1	=>FD_int1,
	int2	=>FD_int0,
	int3	=>FD_int1,
	intf0	=>FD_f0,
	intf1	=>FD_f1,
	intf2	=>FD_f0,
	intf3	=>FD_f1,
	intm0	=>FD_m0,
	intm1	=>FD_m1,
	intm2	=>FD_m0,
	intm3	=>FD_m1,
	
	td0		=>TD0,
	td1		=>TD1,
	td2		=>'0',
	td3		=>'0',
	
	hmssft	=>FD_hmssft,
	
	busy	=>FDC_BUSY,
	mfm		=>FDC_MFM,
	
	sclk	=>clk21m,
	fclk	=>clk21m,
	rstn	=>CPUrstn,
	sce		=>'1',
	rstns	=>CPUrstn,
		HOLD=>SS_HOLD,REG=>SS_FD_REG,DIRSet=>SS_FD_DIRSet,DIR=>SS_FD_DIR,SSIDLE=>fd_idle
	);
	SS_FD_IDLE<=fd_idle and de_wridle;
	FDC_READY<=		FD_USEL(1);

	DSKE	:diskemu_mister generic map(
		fclkfreq		=>sysclk,
		sclkfreq		=>sysclk,
		fdwait	=>20,
		sramuse	=>false,
		sasiuse	=>false
	)port map(
	--SASI
		sasi_din		=>(others=>'0'),
		sasi_dout	=>open,
		sasi_sel		=>'0',
		sasi_bsy		=>open,
		sasi_req		=>open,
		sasi_ack		=>'0',
		sasi_io		=>open,
		sasi_cd		=>open,
		sasi_msg		=>open,
		sasi_rst		=>'0',
		
	--FDD
		fdc_useln	=>FDC_USELn(1 downto 0),
		fdc_motorn	=>FDC_MOTORn(1 downto 0),
		fdc_readyn	=>open,
		fdc_wrenn	=>FDC_WRENn,
		fdc_wrbitn	=>FDC_WRBITn,
		fdc_rdbitn	=>FDC_RDBITn,
		fdc_stepn	=>FDC_STEPn,
		fdc_sdirn	=>FDC_SDIRn,
		fdc_track0n	=>FDC_TRACK0n,
		fdc_indexn	=>FDC_INDEXn,
		fdc_siden	=>FDC_SIDEn,
		fdc_wprotn	=>FDC_WPROTn,
		fdc_eject	=>(others=>'0'),
		fdc_indisk	=>FDC_INDISK,
		fdc_trackwid=>TDSEL,
		fdc_dencity	=>RVSEL,
		fdc_rpm		=>'0',
		fdc_mfm		=>FDC_MFM,
		

	--FD emulator
		fde_tracklen=>open,
		fde_ramaddr	=>FDE_ADDR,
		fde_ramrdat	=>FDE_RDAT,
		fde_ramwdat	=>FDE_WDAT,
		fde_ramwr	=>fde_ramwr,
		fde_ramwait	=>FDE_RAMWAIT,
		fec_ramaddrh =>fec_ramaddrh,
		fec_ramaddrl =>fec_ramaddrl,
		fec_ramwe	=>fec_ramwe,
		fec_ramrdat	=>fec_ramwdat,
		fec_ramwdat	=>fec_ramrdat,
		fec_ramrd	=>fec_ramrd,
		fec_ramwr	=>fec_ramwr,
		fec_rambusy	=>fec_rambusy,
		
		fec_fdsync	=>FD_SYNC,

	--SRAM
		sram_cs		=>'0',
		sram_addr	=>(others=>'0'),
		sram_rdat	=>open,
		sram_wdat	=>(others=>'0'),
		sram_rd		=>'0',
		sram_wr		=>(others=>'0'),
		sram_wp		=>'0',
		
		sram_ld		=>'0',
		sram_st		=>'0',

	--MiSTer diskimage
		mist_mounted	=>mist_mounted,
		mist_readonly	=>mist_readonly,
		mist_imgsize	=>mist_imgsize,
		mist_held		=>mist_held,

		mist_lba			=>mist_lba,
		mist_rd			=>mist_rd,
		mist_wr			=>mist_wr,
		mist_ack			=>mist_ack,

		mist_buffaddr	=>mist_buffaddr,
		mist_buffdout	=>mist_buffdout,
		mist_buffdin	=>mist_buffdin,
		mist_buffwr		=>mist_buffwr,

	--common
		initdone	=>EMUINITDONEb,
		fdloading	=>EMULOADING,
		busy		=>EMUBUSY,
		fclk		=>clk21m,
		sclk		=>clk21m,
		rclk		=>ramclk,
		rstn		=>srstn,

		HOLD		=>SS_HOLD,
		REG			=>SS_DE_REG,
		DIRSet		=>SS_DE_DIRSet,
		DIR			=>SS_DE_DIR,
		SSIDLE		=>SS_DE_IDLE,
		SSWRIDLE	=>de_wridle,
		SSDK		=>SS_DE_DK,
		SSSIG		=>SS_DE_SIG
	);
	EMUINITDONE<=EMUINITDONEb;
	FDE_WR<=fde_ramwr;
	FDE_RD<=not fde_ramwr;
	
	FECC :FECcont generic map(23) port map(
		HIGHADDR	=>'0' & fec_ramaddrh,
		BUFADDR		=>fec_ramaddrl,
		RD			=>fec_ramrd,
		WR			=>fec_ramwr,
		RDDAT		=>fec_ramrdat,
		WRDAT		=>fec_ramwdat,
		BUFRD		=>open,
		BUFWR		=>fec_ramwe,
		BUFWAIT		=>'0',
		BUSY		=>fec_rambusy,
		
		SDR_ADDR	=>FEC_ADDR,
		SDR_RD		=>FEC_RD,
		SDR_WR		=>FEC_WR,
		SDR_RDAT	=>FEC_RDAT,
		SDR_WDAT	=>FEC_WDAT,
		SDR_WAIT	=>FEC_RAMWAIT,
		
		clk			=>clk21m,
		rstn		=>srstn,
		HOLD		=>SS_HOLD,
		REG			=>SS_CS_REG(155 downto 138),
		DIRSet		=>SS_CS_DIRSet,
		DIR			=>SS_CS_DIR(155 downto 138)
	);
	
	CHK	:intchk generic map(500*sysclk,1*sysclk)port map(MONEN,clk21m,CPUrstn);
	FDC_USELn<=	"1110" when FD_USEL="00" else
				"1101" when FD_USEL="01" else
				"1111";
	-- FDDEN<=FDC_BUSY or MONEN or fde_cpyen;

	EN0<='1' when FDC_BUSY='1' and FD_USEL="00" else '0';
	EN1<='1' when FDC_BUSY='1' and FD_USEL="01" else '0';

	--MTsave looks for the rising edge of the motor bits, so bring them to clk21m first.
	MON0Ss	:cdc_sync2 port map(MON0S,MON0Sf,clk21m,SS_HOLD,SS_CS_REG(135 downto 134),SS_CS_DIRSet,SS_CS_DIR(135 downto 134));
	MON1Ss	:cdc_sync2 port map(MON1S,MON1Sf,clk21m,SS_HOLD,SS_CS_REG(137 downto 136),SS_CS_DIRSet,SS_CS_DIR(137 downto 136));
	--TS is the drive's READY line: a disk is in and its motor is up to speed. Use the motor bit
	--the CPU wrote to F8h, not MTsave's output, which can stop the motor while the ROM thinks it
	--runs. On a PC-8801MA, READY rises about 0.47 s after the motor starts and drops at once
	--when it stops.
	process(clk21m,rstn)begin
		if(rstn='0')then
			SPIN0<=SPINUP;
			SPIN1<=SPINUP;
		elsif(clk21m' event and clk21m='1')then
		 if(SS_CS_DIRSet='1')then
			if(to_integer(unsigned(SS_CS_DIR(23 downto 0)))>SPINUP)then SPIN0<=SPINUP; else SPIN0<=to_integer(unsigned(SS_CS_DIR(23 downto 0))); end if;
			if(to_integer(unsigned(SS_CS_DIR(47 downto 24)))>SPINUP)then SPIN1<=SPINUP; else SPIN1<=to_integer(unsigned(SS_CS_DIR(47 downto 24))); end if;
		 elsif(SS_HOLD='0')then
			if(MON0Sf='0')then
				SPIN0<=SPINUP;
			elsif(SPIN0>0)then
				SPIN0<=SPIN0-1;
			end if;
			if(MON1Sf='0')then
				SPIN1<=SPINUP;
			elsif(SPIN1>0)then
				SPIN1<=SPIN1-1;
			end if;
		 end if;
		end if;
	end process;
	SS_CS_REG(23 downto 0)<=std_logic_vector(to_unsigned(SPIN0,24));
	SS_CS_REG(47 downto 24)<=std_logic_vector(to_unsigned(SPIN1,24));
	SS_CS_REG(48)<=FDCBUSYb;
	FDCBUSY<=FDCBUSYb;
	FDC_TS(0)<=FDC_INDISK(0) when MON0Sf='1' and SPIN0=0 else '0';
	FDC_TS(1)<=FDC_INDISK(1) when MON1Sf='1' and SPIN1=0 else '0';
	MTS0 :MTsave generic map(sysclk,4000) port map(MON0Sf,EN0,'1',MON0,MTSAVEON,clk21m,rstn,
		SS_HOLD,SS_CS_REG(76 downto 49),SS_CS_DIRSet,SS_CS_DIR(76 downto 49));
	MTS1 :MTsave generic map(sysclk,4000) port map(MON1Sf,EN1,'1',MON1,MTSAVEON,clk21m,rstn,
		SS_HOLD,SS_CS_REG(104 downto 77),SS_CS_DIRSet,SS_CS_DIR(104 downto 77));

	process(clk21m)begin
		if(clk21m' event and clk21m='1')then
			if(SS_CS_DIRSet='1')then
				FDCBUSYb<=SS_CS_DIR(48);
			elsif(SS_HOLD='0')then
				FDCBUSYb<=FDC_BUSY;
			end if;
		end if;
	end process;

end MAIN;