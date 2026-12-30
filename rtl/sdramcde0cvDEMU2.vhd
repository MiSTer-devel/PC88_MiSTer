LIBRARY	IEEE,WORK;
	USE	IEEE.STD_LOGIC_1164.ALL;
	USE	IEEE.STD_LOGIC_ARITH.ALL;
	USE	IEEE.STD_LOGIC_UNSIGNED.ALL;
	USE	WORK.addressmap_pkg.ALL;

ENTITY SDRAMCde0cvDEMU2 IS
	generic(
		CAWIDTH			:integer	:=10;
		AWIDTH			:integer	:=25;
		CLKMHZ			:integer	:=82;			--MHz
		REFCYC			:integer	:=64000/8192	--usec
	);
	port(
		-- SDRAM PORTS
		PMEMCKE			: OUT	STD_LOGIC;							-- SD-RAM CLOCK ENABLE
		PMEMCS_N			: OUT	STD_LOGIC;							-- SD-RAM CHIP SELECT
		PMEMRAS_N		: OUT	STD_LOGIC;							-- SD-RAM ROW/RAS
		PMEMCAS_N		: OUT	STD_LOGIC;							-- SD-RAM /CAS
		PMEMWE_N			: OUT	STD_LOGIC;							-- SD-RAM /WE
		PMEMUDQ			: OUT	STD_LOGIC;							-- SD-RAM UDQM
		PMEMLDQ			: OUT	STD_LOGIC;							-- SD-RAM LDQM
		PMEMBA1			: OUT	STD_LOGIC;							-- SD-RAM BANK SELECT ADDRESS 1
		PMEMBA0			: OUT	STD_LOGIC;							-- SD-RAM BANK SELECT ADDRESS 0
		PMEMADR			: OUT	STD_LOGIC_VECTOR( 12 DOWNTO 0 );	-- SD-RAM ADDRESS
		PMEMDAT			: INOUT	STD_LOGIC_VECTOR( 15 DOWNTO 0 );	-- SD-RAM DATA

		CPUADR			:in std_logic_vector(AWIDTH-1 downto 0);
		CPURDAT			:out std_logic_vector(7 downto 0);
		CPUWDAT			:in std_logic_vector(7 downto 0);
		CPUWR				:in std_logic;
		CPURD				:in std_logic;
		CPURDV2			:in std_logic :='1';	--'1': a GVRAM-range read may use window 2 (not for text DMA)
		CPUWAIT			:out std_logic;
		CPUCLK			:out std_logic;
		CPURSTn			:out std_logic;
		MRAMDAT			:out std_logic_vector(7 downto 0);
		
		SUBADR			:in std_logic_vector(AWIDTH-1 downto 0);
		SUBRDAT			:out std_logic_vector(7 downto 0);
		SUBWDAT			:in std_logic_vector(7 downto 0);
		SUBWR				:in std_logic;
		SUBRD				:in std_logic;
		SUBWAIT			:out std_logic;
		SUBCLK			:out std_logic;
		-- High for one memclk cycle on the cycles where SUBCLK rises / falls
		SUBCE_R			:out std_logic;
		SUBCE_F			:out std_logic;
		-- The same for CPUCLK
		CPUCE_R			:out std_logic;
		CPUCE_F			:out std_logic;

		ALURD0			:out std_logic_vector(7 downto 0);
		ALURD1			:out std_logic_vector(7 downto 0);
		ALURD2			:out std_logic_vector(7 downto 0);
		VRAMRSEL			:in integer range 0 to 3;
		
		ALUCWD			:out std_logic_vector(7 downto 0);
		ALUWD0			:in std_logic_vector(7 downto 0);
		ALUWD1			:in std_logic_vector(7 downto 0);
		ALUWD2			:in std_logic_vector(7 downto 0);
		VRAMWE			:in std_logic_vector(3 downto 0);
		
		VIDADR			:in std_logic_vector(AWIDTH-1 downto 0);
		VIDDAT0			:out std_logic_vector(7 downto 0);
		VIDDAT1			:out std_logic_vector(7 downto 0);
		VIDDAT2			:out std_logic_vector(7 downto 0);
		VIDRD				:in std_logic;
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
		SNDWR				:in std_logic;
		SNDRDAT			:out std_logic_vector(7 downto 0);
		SNDWDAT			:in std_logic_vector(7 downto 0);
		SNDACK			:out std_logic;
		SNDH_Ln			:in std_logic;
		
		monout			:out std_logic_vector(7 downto 0);
		
		CLOCKM			:in std_logic;
		
		memclk			:in std_logic;
		rstn				:in std_logic;

		--Save and restore. The engine (the pins, STATE, the slot count, the init and
		--VREAD2W1) always runs; while HOLD is '1' the side that takes the requests (their
		--registers, the read data and the CPU clock shifts) keeps its value, and the
		--scheduler sees no job, so the engine only refreshes. HOLD may rise only where
		--SS_OK is '1' on the edge before, and is released after a multiple of 19 held
		--edges, so the slot count is the one it froze on (after a load: where CLKCNT is the one of the save). REG is that side (the layout is
		--in REG<= below; CPURSTn inverted, so all zero is a state that runs), DIRSet loads
		--DIR back. While held, SS_MREQ asks the engine for one 16-bit word a round in
		--window 1 (as the disk emulator): taken in slot 18, the word in slot 2,
		--SS_MACK high for the clock after slot 6 with SS_MRDAT for a read.
		HOLD			:in std_logic	:='0';
		REG				:out std_logic_vector(6*AWIDTH+265 downto 0);
		DIRSet			:in std_logic	:='0';
		DIR				:in std_logic_vector(6*AWIDTH+265 downto 0)	:=(others=>'0');
		SS_OK			:out std_logic;
		SS_QUIET		:out std_logic;	--no job, no wait, no request pending or starting: a save waits for it
		SS_MREQ			:in std_logic	:='0';
		SS_MWR			:in std_logic	:='0';
		SS_MADR			:in std_logic_vector(AWIDTH-1 downto 0)	:=(others=>'0');
		SS_MWDAT		:in std_logic_vector(15 downto 0)	:=(others=>'0');
		SS_MRDAT		:out std_logic_vector(15 downto 0);
		SS_MACK			:out std_logic;
		CLKCNT			:out std_logic_vector(4 downto 0)	-- the slot count (0 to 18): a load resumes on the one of the save
	);
end SDRAMCde0cvDEMU2;

architecture MAIN of SDRAMCde0cvDEMU2 is
type state_t is (
	ST_REFRSH,
	ST_READ,
	ST_READ2,
	ST_VREAD2,
	ST_WRITE,
	ST_VREAD,
	ST_VWRITE,
	ST_INITPALL,
	ST_INITREF,
	ST_INITMRS,
	ST_VIDREAD,
	ST_SUBREAD,
	ST_SUBWRITE,
	ST_FDEREAD,
	ST_FDEWRITE,
	ST_FECREAD,
	ST_FECWRITE,
	ST_SNDREAD,
	ST_SNDWRITE,
	ST_SSREAD,
	ST_SSWRITE
);
signal	STATE,lSTATE	:state_t;


--	signal	STATE,lSTATE	:integer range 0 to 10;
--	constant ST_REFRSH	:integer	:=0;
--	constant ST_READ	:integer	:=1;
--	constant ST_WRITE	:integer	:=2;
--	constant ST_VREAD	:integer	:=3;
--	constant ST_VWRITE	:integer	:=4;
--	constant ST_INITPALL:integer	:=5;
--	constant ST_INITREF	:integer	:=6;
--	constant ST_INITMRS	:integer	:=7;
--	constant ST_VIDREAD	:integer	:=8;
--	constant ST_SUBREAD	:integer	:=9;
--	constant ST_SUBWRITE:integer	:=10;
constant INITR_TIMES	:integer	:=20;	--counted in REFCNT
constant INITTIMERCNT:integer	:=1000;
signal	INITTIMER	:integer range 0 to INITTIMERCNT;
constant clockwtime	:integer	:=50000;	--usec
--constant clockwtime	:integer	:=2;	--usec
constant cwaitcnt	:integer	:=clockwtime*86;	--clocks
signal	CLOCKWAIT	:integer range 0 to cwaitcnt;
signal	clkcount	:integer range 0 to 18;
-- signal	pCPUWR		:std_logic;
-- signal	pCPURD		:std_logic;
-- signal	pCPUADR			:std_logic_vector(AWIDTH-1 downto 0);
constant allzero	:std_logic_vector(12 downto 0)	:=(others=>'0');

constant REFINT		:integer	:=CLKMHZ*REFCYC/20;
--rounds left before a refresh is forced (the init refreshes are counted in it too)
signal	REFCNT	:integer range 0 to REFINT-1;
signal	SUBCLKb	:std_logic;
-- signal	CLKMb	:std_logic;

signal	CPUADRb	:std_logic_vector(AWIDTH-1 downto 0);
signal	CPUWDATb:std_logic_vector(7 downto 0);

signal SUBADRb	:std_logic_vector(AWIDTH-1 downto 0);
signal SUBWDATb	:std_logic_vector(7 downto 0);

signal	VIDADRb	:std_logic_vector(AWIDTH-1 downto 0);

signal	CPUWAITb	:std_logic;
signal	CPURDV2b	:std_logic;
signal	VREAD2W1	:std_logic;	--ST_VREAD2: the 2nd word is due in slot 13
signal	VIDWAITb	:std_logic;
signal	SUBWAITb	:std_logic;
signal	FDEWAITb	:std_logic;
signal	FECWAITb	:std_logic;
signal	SNDWAITb	:std_logic;

signal	lCPUWR,lCPURD,lSUBWR,lSUBRD :std_logic_vector(3 downto 0);
signal	lVIDRD	:std_logic_vector(1 downto 0);
--FDE/FEC/SND: two-phase handshake. FDEREQ/FECREQ/SNDREQ arrive through
--synchronizers; address, data and FDEWR/FECWR/SNDWR are held by the sender
--until FDEACK/FECACK/SNDACK follows the request. FDEBSY/FECBSY/SNDBSY:
--taken, ACK not yet given.
signal	FDEACKb,FECACKb,SNDACKb	:std_logic;
signal	FDEBSY,FECBSY,SNDBSY	:std_logic;
signal	FDEWDEF	:std_logic;	--an FD emulator write passed over a round, as a main CPU access waited
signal	FDEADRb	:std_logic_vector(AWIDTH-1 downto 0);
signal	FDEWDATb	:std_logic_vector(15 downto 0);
signal	FECADRb	:std_logic_vector(AWIDTH-1 downto 0);
signal	FECWDATb	:std_logic_vector(15 downto 0);
signal	SNDADRb	:std_logic_vector(AWIDTH-1 downto 0);
signal	SNDWDATb	:std_logic_vector(7 downto 0);

signal	CPUJOB	:integer range 0 to 2;
signal	SUBJOB	:integer range 0 to 2;
signal	VIDJOB	:integer range 0 to 1;
signal	FDEJOB	:integer range 0 to 2;
signal	FECJOB	:integer range 0 to 2;
signal	SNDJOB	:integer range 0 to 2;
constant JOB_NOP	:integer	:=0;
constant JOB_RD		:integer	:=1;
constant JOB_WR		:integer	:=2;

signal	SUBRDAT0	:std_logic_vector(7 downto 0);
signal	SUBRDAT1	:std_logic_vector(7 downto 0);
signal	SUBRSEL		:std_logic;

signal	MEMCKE		:STD_LOGIC;							-- SD-RAM CLOCK ENABLE
signal	MEMCS_N		:STD_LOGIC;							-- SD-RAM CHIP SELECT
signal	MEMRAS_N	:STD_LOGIC;							-- SD-RAM ROW/RAS
signal	MEMCAS_N	:STD_LOGIC;							-- SD-RAM /CAS
signal	MEMWE_N		:STD_LOGIC;							-- SD-RAM /WE
signal	MEMUDQ		:STD_LOGIC;							-- SD-RAM UDQM
signal	MEMLDQ		:STD_LOGIC;							-- SD-RAM LDQM
signal	MEMBA1		:STD_LOGIC;							-- SD-RAM BANK SELECT ADDRESS 1
signal	MEMBA0		:STD_LOGIC;							-- SD-RAM BANK SELECT ADDRESS 0
signal	MEMADR		:STD_LOGIC_VECTOR( 12 DOWNTO 0 );	-- SD-RAM ADDRESS
signal	MEMDAT		:STD_LOGIC_VECTOR( 15 DOWNTO 0 );	-- SD-RAM DATA
signal	MEMDATOE	:STD_LOGIC;
signal	CLKSFT		:std_logic_vector(18 downto 0);
signal	SUBCSFT		:std_logic_vector(18 downto 0);
signal	nextsubc	:std_logic_vector(18 downto 0);
signal	nextcpuc	:std_logic_vector(18 downto 0);
-- save and restore
signal	jCPU,jSUB,jVID,jFDE,jFEC,jSND	:integer range 0 to 2;	-- the jobs as the scheduler sees them
signal	ss_madrb	:std_logic_vector(AWIDTH-1 downto 0);
signal	ss_mwdatb	:std_logic_vector(15 downto 0);
-- a job from its number (3 is out of range: none)
function tojob(v :std_logic_vector) return integer is
begin
	if(conv_integer(v)>2)then return JOB_NOP; else return conv_integer(v); end if;
end tojob;
-- the outputs the save and restore reads back (VHDL-93 does not read an out port)
signal	CPURSTnb	:std_logic;
signal	ALURD0b	:std_logic_vector(7 downto 0);
signal	ALURD1b	:std_logic_vector(7 downto 0);
signal	ALURD2b	:std_logic_vector(7 downto 0);
signal	CPURDATb	:std_logic_vector(7 downto 0);
signal	MRAMDATb	:std_logic_vector(7 downto 0);
signal	SNDRDATb	:std_logic_vector(7 downto 0);
signal	FDERDATb	:std_logic_vector(15 downto 0);
signal	FECRDATb	:std_logic_vector(15 downto 0);
signal	VIDDAT0b	:std_logic_vector(7 downto 0);
signal	VIDDAT1b	:std_logic_vector(7 downto 0);
signal	VIDDAT2b	:std_logic_vector(7 downto 0);
begin
	CPURSTn<=CPURSTnb;
	ALURD0<=ALURD0b;
	ALURD1<=ALURD1b;
	ALURD2<=ALURD2b;
	CPURDAT<=CPURDATb;
	MRAMDAT<=MRAMDATb;
	SNDRDAT<=SNDRDATb;
	FDERDAT<=FDERDATb;
	FECRDAT<=FECRDATb;
	VIDDAT0<=VIDDAT0b;
	VIDDAT1<=VIDDAT1b;
	VIDDAT2<=VIDDAT2b;
	assert INITR_TIMES<=REFINT-1 report "REFCNT is too narrow for the init refreshes" severity failure;
	assert REFINT-1<=255 report "REFCNT is saved in 8 bits (REG 49 downto 42)" severity failure;
	
	monout<="00000001" when STATE=ST_REFRSH else
			"00000010" when STATE=ST_READ or STATE=ST_READ2 else
			"00000100" when STATE=ST_WRITE else
			"00001000" when STATE=ST_VREAD or STATE=ST_VREAD2 else
			"00010000" when STATE=ST_VWRITE else
			"00100000" when STATE=ST_VIDREAD else
			"01000000" when STATE=ST_SUBREAD else
			"10000000" when STATE=ST_SUBWRITE else
			"00000000";
	
	-- save and restore
	jCPU<=JOB_NOP when HOLD='1' else CPUJOB;
	jSUB<=JOB_NOP when HOLD='1' else SUBJOB;
	jVID<=JOB_NOP when HOLD='1' else VIDJOB;
	jFDE<=JOB_NOP when HOLD='1' else FDEJOB;
	jFEC<=JOB_NOP when HOLD='1' else FECJOB;
	jSND<=JOB_NOP when HOLD='1' else SNDJOB;
	-- HOLD set on this edge holds from the next one, where clkcount must be 1 to 5 (window 1 idle,
	-- chosen in slot 18) or 8 to 10 (refresh chosen again in slot 6) with STATE at ST_REFRSH and
	-- VREAD2W1 at 0: STATE changes only in slots 18, 6 and 11 and VREAD2W1 only in slots 12 and 13
	-- (and STATE is not ST_REFRSH before the init is over). The second place is where a main CPU at
	-- the start of an instruction can be (its read comes after, and takes window 1 of slot 18)
	CLKCNT<=conv_std_logic_vector(clkcount,5);
	SS_OK<='1' when (clkcount<=4 or (clkcount>=7 and clkcount<=9)) and STATE=ST_REFRSH and VREAD2W1='0' else '0';
	--quiet: no access is running, waiting or starting on this edge, and the latches of the addresses
	--and write data are loaded again before they are read. FDE, FEC and SND are busy from the request to
	--the end of the access; their WAITb is not looked at, as a reset during an access can leave it at '1'
	SS_QUIET<='1' when CPUJOB=JOB_NOP and SUBJOB=JOB_NOP and VIDJOB=JOB_NOP and FDEJOB=JOB_NOP and FECJOB=JOB_NOP and SNDJOB=JOB_NOP and
		CPUWAITb='0' and SUBWAITb='0' and VIDWAITb='0' and
		FDEBSY='0' and FECBSY='0' and SNDBSY='0' and CPURD='0' and CPUWR='0' and lCPURD(0)='0' and lCPUWR(0)='0' and
		SUBRD='0' and SUBWR='0' and lSUBRD(0)='0' and lSUBWR(0)='0' and VIDRD='0' and FDEREQ=FDEACKb and FECREQ=FECACKb and SNDREQ=SNDACKb else '0';
	process(memclk)begin
		if(memclk' event and memclk='1')then
			SS_MACK<='0';
			if(clkcount=6 and (STATE=ST_SSREAD or STATE=ST_SSWRITE))then
				SS_MACK<='1';
				if(STATE=ST_SSREAD)then
					SS_MRDAT<=PMEMDAT;
				end if;
			end if;
		end if;
	end process;
	REG<=SNDADRb & FECADRb & FDEADRb & VIDADRb & SUBADRb & CPUADRb &
		(not CPURSTnb) & SUBCSFT & CLKSFT &
		VIDDAT2b & VIDDAT1b & VIDDAT0b & SUBRSEL & SUBRDAT1 & SUBRDAT0 & FECRDATb & FDERDATb & SNDRDATb & MRAMDATb & CPURDATb & ALURD2b & ALURD1b & ALURD0b &
		FECWDATb & FDEWDATb & SNDWDATb & SUBWDATb & CPUWDATb & conv_std_logic_vector(REFCNT,8) &
		lVIDRD & lSUBRD & lSUBWR & lCPURD & lCPUWR &
		conv_std_logic_vector(SNDJOB,2) & conv_std_logic_vector(FECJOB,2) & conv_std_logic_vector(FDEJOB,2) &
		conv_std_logic_vector(VIDJOB,1) & conv_std_logic_vector(SUBJOB,2) & conv_std_logic_vector(CPUJOB,2) &
		SNDBSY & FECBSY & FDEBSY & SNDACKb & FECACKb & FDEACKb & CPURDV2b &
		SNDWAITb & FECWAITb & FDEWAITb & SUBWAITb & VIDWAITb & CPUWAITb;

	CPUWAIT<=CPUWAITb;
	VIDWAIT<=VIDWAITb;
	SUBWAIT<=SUBWAITb;
	FDEACK<=FDEACKb;
	FECACK<=FECACKb;
	SNDACK<=SNDACKb;
	
	process(memclk,rstn)begin
		if(rstn='0')then
			MEMCKE		<='0';
			MEMCS_N		<='1';
			MEMRAS_N	<='1';
			MEMCAS_N	<='1';
			MEMWE_N		<='1';
			MEMUDQ		<='1';
			MEMLDQ		<='1';
			MEMBA1		<='0';
			MEMBA0		<='0';
			MEMADR		<=(others=>'0');
			MEMDAT		<=(others=>'0');
			MEMDATOE	<='0';
			STATE		<=ST_INITPALL;
			lSTATE		<=ST_INITPALL;
			INITTIMER	<=INITTIMERCNT;
			CLOCKWAIT	<=cwaitcnt;
			clkcount	<=0;
			CPUWAITb	<='0';
			CPURDV2b	<='0';
			VREAD2W1	<='0';
			VIDWAITb	<='0';
			-- pCPUWR		<='0';
			-- pCPURD		<='0';
			-- pCPUADR		<=(others=>'0');
			REFCNT		<=REFINT-1;
			SUBWAITb	<='0';
			lCPUWR		<=(others=>'0');
			lCPURD		<=(others=>'0');
			lSUBWR		<=(others=>'0');
			lSUBRD		<=(others=>'0');
			lVIDRD		<=(others=>'0');
			CPUJOB		<=JOB_NOP;
			SUBJOB		<=JOB_NOP;
			VIDJOB		<=JOB_NOP;
			FDEJOB		<=JOB_NOP;
			FDEWDEF		<='0';
			FECJOB		<=JOB_NOP;
			SNDJOB		<=JOB_NOP;
			CPUADRb		<=(others=>'0');
			CPUWDATb	<=(others=>'0');
			SUBADRb		<=(others=>'0');
			SUBWDATb	<=(others=>'0');
			FDEADRb<=(others=>'0');
			FDEACKb<='0';
			FDEBSY<='0';
			FECADRb<=(others=>'0');
			FECACKb<='0';
			FECBSY<='0';
			SNDADRb<=(others=>'0');
			SNDACKb<='0';
			SNDBSY<='0';
		elsif(memclk' event and memclk='1')then
--			if(lCPUWR(0)='0' and CPUWR='1')then
			if(lCPUWR="0111")then
				CPUWAITb<='1';
				CPUJOB<=JOB_WR;
				CPUADRb<=CPUADR;
				CPUWDATb<=CPUWDAT;
			end if;
--			if(lCPURD(0)='0' and CPURD='1')then
			if(lCPURD="0111")then
				CPUWAITb<='1';
				CPUJOB<=JOB_RD;
				CPUADRb<=CPUADR;
				CPURDV2b<=CPURDV2;
			end if;
			--ST_VREAD2 takes its 2nd word in slot 13, after slot 11 has moved STATE on.
			if(clkcount=12 and lSTATE=ST_VREAD2)then
				VREAD2W1<='1';
			elsif(clkcount=13 and VREAD2W1='1')then
				VREAD2W1<='0';
				CPUWAITb<='0';
			end if;
			if(lVIDRD="01" and VIDRD='1')then
				VIDWAITb<='1';
				VIDADRb<=VIDADR;
				VIDJOB<=JOB_RD;
			end if;
--			if(lSUBWR(0)='0' and SUBWR='1')then
			if(lSUBWR="0111")then
				SUBWAITb<='1';
				SUBJOB<=JOB_WR;
				SUBADRb<=SUBADR;
				SUBWDATb<=SUBWDAT;
			end if;
--			if(lSUBRD(0)='0' and SUBRD='1')then
			if(lSUBRD="0111")then
				SUBWAITb<='1';
				SUBJOB<=JOB_RD;
				SUBADRb<=SUBADR;
			end if;
			--Take a request once. ACK follows one cycle after the job ends,
			--so FDERDATb/FECRDATb/SNDRDATb are registered before it.
			if(FDEREQ/=FDEACKb and FDEBSY='0')then
				FDEADRb<=FDEADR;
				FDEWDATb<=FDEWDAT;
				if(FDEWR='1')then
					FDEJOB<=JOB_WR;
				else
					FDEJOB<=JOB_RD;
				end if;
				FDEWAITb<='1';
				FDEBSY<='1';
			elsif(FDEBSY='1' and FDEWAITb='0')then
				FDEACKb<=FDEREQ;
				FDEBSY<='0';
			end if;
			if(FECREQ/=FECACKb and FECBSY='0')then
				FECADRb<=FECADR;
				FECWDATb<=FECWDAT;
				if(FECWR='1')then
					FECJOB<=JOB_WR;
				else
					FECJOB<=JOB_RD;
				end if;
				FECWAITb<='1';
				FECBSY<='1';
			elsif(FECBSY='1' and FECWAITb='0')then
				FECACKb<=FECREQ;
				FECBSY<='0';
			end if;
			if(SNDREQ/=SNDACKb and SNDBSY='0')then
				SNDADRb<=SNDADR;
				SNDWDATb<=SNDWDAT;
				if(SNDWR='1')then
					SNDJOB<=JOB_WR;
				else
					SNDJOB<=JOB_RD;
				end if;
				SNDWAITb<='1';
				SNDBSY<='1';
			elsif(SNDBSY='1' and SNDWAITb='0')then
				SNDACKb<=SNDREQ;
				SNDBSY<='0';
			end if;
			if(INITTIMER>0)then
				if(INITTIMER=1)then
					MEMCKE<='1';
					CLOCKWAIT<=cwaitcnt;
				else
					MEMCKE<='0';
				end if;
				INITTIMER<=INITTIMER-1;
			elsif(CLOCKWAIT>0)then
				CLOCKWAIT<=CLOCKWAIT-1;
				clkcount<=0;
				STATE<=ST_INITPALL;
			else
				case clkcount is
				when 0 =>
					if(lSTATE=ST_VIDREAD)then
						VIDWAITb<='0';
					end if;
					case STATE is
					when ST_VWRITE | ST_VREAD | ST_READ | ST_WRITE =>
						MEMCKE		<='1';	--Bank active
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<=CPUADRb(AWIDTH-1);
						MEMBA0		<=CPUADRb(AWIDTH-2);
						MEMADR		<=CPUADRb(AWIDTH-3 downto CAWIDTH);
						MEMDATOE		<='0';
						CPUJOB<=JOB_NOP;
					when ST_SUBREAD | ST_SUBWRITE =>
						MEMCKE		<='1';	--Bank active
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<=SUBADRb(AWIDTH-1);
						MEMBA0		<=SUBADRb(AWIDTH-2);
						MEMADR		<=SUBADRb(AWIDTH-3 downto CAWIDTH);
						MEMDATOE		<='0';
						SUBJOB<=JOB_NOP;
					when ST_FDEREAD | ST_FDEWRITE =>
						MEMCKE		<='1';	--Bank active
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<=FDEADRb(AWIDTH-1);
						MEMBA0		<=FDEADRb(AWIDTH-2);
						MEMADR		<=FDEADRb(AWIDTH-3 downto CAWIDTH);
						MEMDATOE		<='0';
						FDEJOB<=JOB_NOP;
					when ST_FECREAD | ST_FECWRITE =>
						MEMCKE		<='1';	--Bank active
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<=FECADRb(AWIDTH-1);
						MEMBA0		<=FECADRb(AWIDTH-2);
						MEMADR		<=FECADRb(AWIDTH-3 downto CAWIDTH);
						MEMDATOE		<='0';
						FECJOB<=JOB_NOP;
					when ST_SNDREAD | ST_SNDWRITE =>
						MEMCKE		<='1';	--Bank active
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<=SNDADRb(AWIDTH-1);
						MEMBA0		<=SNDADRb(AWIDTH-2);
						MEMADR		<=SNDADRb(AWIDTH-3 downto CAWIDTH);
						MEMDATOE		<='0';
						SNDJOB<=JOB_NOP;
					when ST_SSREAD | ST_SSWRITE =>
						MEMCKE		<='1';
						MEMCS_N		<='0';
						MEMRAS_N	<='0';
						MEMCAS_N	<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<=ss_madrb(AWIDTH-1);
						MEMBA0		<=ss_madrb(AWIDTH-2);
						MEMADR		<=ss_madrb(AWIDTH-3 downto CAWIDTH);
						MEMDATOE	<='0';
					when ST_INITMRS =>
						MEMCKE		<='1';	--Mode register set
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='0';
						MEMWE_N		<='0';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR		<="0000000100001";
						MEMDATOE		<='0';
					when ST_INITPALL =>
						MEMCKE		<='1';	--Precharge all
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='1';
						MEMWE_N		<='0';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR		<=(others=>'1');
						MEMDATOE		<='0';
					when others =>
						MEMCKE		<='1';	--nop
						MEMCS_N		<='1';
						MEMRAS_N		<='1';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR(10 downto 0)	<=(others=>'0');
						MEMADR(12 downto 11)	<="11";
						MEMDATOE		<='0';
					end case;
				when 2 =>
					case STATE is
					when ST_VWRITE | ST_VREAD=>
						MEMCKE		<='1';	--Read
						MEMCS_N		<='0';
						MEMRAS_N		<='1';
						MEMCAS_N		<='0';
						MEMWE_N		<='1';
						MEMUDQ		<='0';
						MEMLDQ		<='0';
						MEMBA1		<=CPUADRb(AWIDTH-1);
						MEMBA0		<=CPUADRb(AWIDTH-2);
						MEMADR		<="000" & CPUADRb(9 downto 0);
						MEMDATOE		<='0';
					when ST_READ =>
						MEMCKE		<='1';	--Read
						MEMCS_N		<='0';
						MEMRAS_N		<='1';
						MEMCAS_N		<='0';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='0';
						MEMBA1		<=CPUADRb(AWIDTH-1);
						MEMBA0		<=CPUADRb(AWIDTH-2);
						MEMADR		<="100" & CPUADRb(9 downto 0);
						MEMDATOE		<='0';
					when ST_WRITE =>
						MEMCKE		<='1';	--Write
						MEMCS_N		<='0';
						MEMRAS_N		<='1';
						MEMCAS_N		<='0';
						MEMWE_N		<='0';
						MEMUDQ		<='1';
						MEMLDQ		<='0';
						MEMBA1		<=CPUADRb(AWIDTH-1);
						MEMBA0		<=CPUADRb(AWIDTH-2);
						MEMADR		<="100" & CPUADRb(9 downto 0);
						MEMDAT		<=x"00" & CPUWDATb;
						MEMDATOE		<='1';
					when ST_SUBREAD =>
						MEMCKE		<='1';	--Read
						MEMCS_N		<='0';
						MEMRAS_N		<='1';
						MEMCAS_N		<='0';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='0';
						MEMBA1		<=SUBADRb(AWIDTH-1);
						MEMBA0		<=SUBADRb(AWIDTH-2);
						MEMADR		<="100" & SUBADRb(9 downto 0);
						MEMDATOE		<='0';
					when ST_SUBWRITE =>
						MEMCKE		<='1';	--Write
						MEMCS_N		<='0';
						MEMRAS_N		<='1';
						MEMCAS_N		<='0';
						MEMWE_N		<='0';
						MEMUDQ		<='1';
						MEMLDQ		<='0';
						MEMBA1		<=SUBADRb(AWIDTH-1);
						MEMBA0		<=SUBADRb(AWIDTH-2);
						MEMADR		<="100" & SUBADRb(9 downto 0);
						MEMDAT		<=x"00" & SUBWDATb;
						MEMDATOE		<='1';
					when ST_FDEREAD =>
						MEMCKE		<='1';	--Read
						MEMCS_N		<='0';
						MEMRAS_N		<='1';
						MEMCAS_N		<='0';
						MEMWE_N		<='1';
						MEMUDQ		<='0';
						MEMLDQ		<='0';
						MEMBA1		<=FDEADRb(AWIDTH-1);
						MEMBA0		<=FDEADRb(AWIDTH-2);
						MEMADR		<="000" & FDEADRb(9 downto 0);
						MEMDATOE		<='0';
					when ST_FDEWRITE =>
						MEMCKE		<='1';	--Write
						MEMCS_N		<='0';
						MEMRAS_N		<='1';
						MEMCAS_N		<='0';
						MEMWE_N		<='0';
						MEMUDQ		<='0';
						MEMLDQ		<='0';
						MEMBA1		<=FDEADRb(AWIDTH-1);
						MEMBA0		<=FDEADRb(AWIDTH-2);
						MEMADR		<="000" & FDEADRb(9 downto 0);
						MEMDAT		<=FDEWDATb;
						MEMDATOE		<='1';
					when ST_SSREAD =>
						MEMCKE		<='1';
						MEMCS_N		<='0';
						MEMRAS_N	<='1';
						MEMCAS_N	<='0';
						MEMWE_N		<='1';
						MEMUDQ		<='0';
						MEMLDQ		<='0';
						MEMBA1		<=ss_madrb(AWIDTH-1);
						MEMBA0		<=ss_madrb(AWIDTH-2);
						MEMADR		<="000" & ss_madrb(9 downto 0);
						MEMDATOE	<='0';
					when ST_SSWRITE =>
						MEMCKE		<='1';
						MEMCS_N		<='0';
						MEMRAS_N	<='1';
						MEMCAS_N	<='0';
						MEMWE_N		<='0';
						MEMUDQ		<='0';
						MEMLDQ		<='0';
						MEMBA1		<=ss_madrb(AWIDTH-1);
						MEMBA0		<=ss_madrb(AWIDTH-2);
						MEMADR		<="000" & ss_madrb(9 downto 0);
						MEMDAT		<=ss_mwdatb;
						MEMDATOE	<='1';
					when ST_FECREAD =>
						MEMCKE		<='1';	--Read
						MEMCS_N		<='0';
						MEMRAS_N		<='1';
						MEMCAS_N		<='0';
						MEMWE_N		<='1';
						MEMUDQ		<='0';
						MEMLDQ		<='0';
						MEMBA1		<=FECADRb(AWIDTH-1);
						MEMBA0		<=FECADRb(AWIDTH-2);
						MEMADR		<="000" & FECADRb(9 downto 0);
						MEMDATOE		<='0';
					when ST_FECWRITE =>
						MEMCKE		<='1';	--Write
						MEMCS_N		<='0';
						MEMRAS_N		<='1';
						MEMCAS_N		<='0';
						MEMWE_N		<='0';
						MEMUDQ		<='0';
						MEMLDQ		<='0';
						MEMBA1		<=FECADRb(AWIDTH-1);
						MEMBA0		<=FECADRb(AWIDTH-2);
						MEMADR		<="000" & FECADRb(9 downto 0);
						MEMDAT		<=FECWDATb;
						MEMDATOE		<='1';
					when ST_SNDREAD =>
						MEMCKE		<='1';	--Read
						MEMCS_N		<='0';
						MEMRAS_N		<='1';
						MEMCAS_N		<='0';
						MEMWE_N		<='1';
						MEMUDQ		<=not SNDH_Ln;
						MEMLDQ		<=SNDH_Ln;
						MEMBA1		<=SNDADRb(AWIDTH-1);
						MEMBA0		<=SNDADRb(AWIDTH-2);
						MEMADR		<=not SNDH_Ln & SNDH_Ln & '0' & SNDADRb(9 downto 0);
						MEMDATOE	<='0';
					when ST_SNDWRITE =>
						MEMCKE		<='1';	--Write
						MEMCS_N		<='0';
						MEMRAS_N		<='1';
						MEMCAS_N		<='0';
						MEMWE_N		<='0';
						MEMUDQ		<=not SNDH_Ln;
						MEMLDQ		<=SNDH_Ln;
						MEMBA1		<=SNDADRb(AWIDTH-1);
						MEMBA0		<=SNDADRb(AWIDTH-2);
						MEMADR		<=not SNDH_Ln & SNDH_Ln & '0' & SNDADRb(9 downto 0);
						MEMDAT		<=SNDWDATb & SNDWDATb;
						MEMDATOE	<='1';
					when others =>
						MEMCKE		<='1';	--nop
						MEMCS_N		<='1';
						MEMRAS_N		<='1';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR(10 downto 0)	<=(others=>'0');
						MEMADR(12 downto 11)	<="11";
						MEMDATOE	<='0';
					end case;
				when 3 =>
					case STATE is
					when ST_WRITE | ST_SUBWRITE |ST_FDEWRITE | ST_FECWRITE | ST_SNDWRITE | ST_SSWRITE =>	--write abort and all bank precharge
						MEMCKE		<='1';	--Precharge all
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='1';
						MEMWE_N		<='0';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR(10 downto 0)	<=(others=>'1');
						MEMADR(12 downto 11)	<="11";
						MEMDATOE		<='0';
						case STATE is
						when ST_WRITE =>
							CPUWAITb<='0';
						when ST_SUBWRITE =>
							SUBWAITb<='0';
						when ST_FDEWRITE =>
							FDEWAITb<='0';
						when ST_FECWRITE =>
							FECWAITb<='0';
						when ST_SNDWRITE =>
							SNDWAITb<='0';
						when others =>
						end case;
					when ST_VWRITE | ST_VREAD =>
						MEMCKE		<='1';	--Read(cont.)
						MEMCS_N		<='1';
						MEMRAS_N		<='1';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='0';
						MEMLDQ		<='0';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR		<=(others=>'0');
						MEMDATOE		<='0';
					when others =>
						MEMCKE		<='1';	--nop
						MEMCS_N		<='1';
						MEMRAS_N		<='1';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR(10 downto 0)	<=(others=>'0');
						MEMADR(12 downto 11)	<="11";
						MEMDATOE		<='0';
					end case;
				when 4 =>
					case STATE is
					when ST_VREAD =>
						MEMCKE		<='1';	--precharge all banks
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='1';
						MEMWE_N		<='0';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR		<=(others=>'1');
						MEMDATOE		<='0';
					when ST_VWRITE =>
						MEMCKE		<='1';	--nop
						MEMCS_N		<='1';
						MEMRAS_N		<='1';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR(10 downto 0)	<=(others=>'0');
						MEMADR(12 downto 11)	<="11";
						MEMDATOE		<='0';
					when ST_READ | ST_SUBREAD |ST_FDEREAD | ST_FECREAD | ST_SNDREAD | ST_SSREAD =>
						MEMCKE		<='1';	--precharge all banks
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='1';
						MEMWE_N		<='0';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR		<=(others=>'1');
						MEMDATOE		<='0';
					when others =>
						MEMCKE		<='1';	--nop
						MEMCS_N		<='1';
						MEMRAS_N		<='1';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR(10 downto 0)	<=(others=>'0');
						MEMADR(12 downto 11)	<="11";
						MEMDATOE		<='0';
					end case;
				when 6 =>
					case STATE is
					when ST_READ =>
						CPUWAITb<='0';
					when ST_SUBREAD =>
						SUBWAITb<='0';
					when ST_FDEREAD =>
						FDEWAITb<='0';
					when ST_FECREAD =>
						FECWAITb<='0';
					when ST_SNDREAD =>
						SNDWAITb<='0';
					when others =>
					end case;
					
					if(STATE=ST_VWRITE)then
						MEMCKE		<='1';	--nop
						MEMCS_N		<='1';
						MEMRAS_N		<='1';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR(10 downto 0)	<=(others=>'0');
						MEMADR(12 downto 11)	<="11";
						MEMDAT		<=ALUWD1 & ALUWD0;
						MEMDATOE	<='1';
					-- When REFCNT has run out, window 2 refreshes: a main CPU read waits a round.
					elsif(STATE=ST_REFRSH and jSUB=JOB_NOP and jCPU=JOB_RD and REFCNT/=0 and (CPUADRb(AWIDTH-1 downto 15)/=ADDR_GVRAM(AWIDTH-1 downto 15) or CPURDV2b='1'))then
						-- Window 1 was idle: serve a main CPU read that arrived after the slot 18 arbitration.
						if(CPUADRb(AWIDTH-1 downto 15)=ADDR_GVRAM(AWIDTH-1 downto 15))then
							STATE<=ST_VREAD2;
						else
							STATE<=ST_READ2;
						end if;
						MEMCKE		<='1';	--Bank active
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<=CPUADRb(AWIDTH-1);
						MEMBA0		<=CPUADRb(AWIDTH-2);
						MEMADR		<=CPUADRb(AWIDTH-3 downto CAWIDTH);
						MEMDATOE		<='0';
						CPUJOB		<=JOB_NOP;
					-- A waiting sub CPU access takes window 2 even when window 1 was idle,
					-- except when REFCNT has run out.
					-- Window 1 is idle more often now that main CPU reads can use window 2.
					elsif((STATE=ST_REFRSH and (jSUB=JOB_NOP or REFCNT=0)) or (STATE=ST_FDEWRITE and REFCNT=0) or STATE=ST_INITREF or STATE=ST_INITPALL or STATE=ST_SUBREAD or STATE=ST_SUBWRITE)then	-- refresh
--					if(((STATE=ST_VREAD or STATE=ST_READ or STATE=ST_WRITE)) or STATE=ST_REFRSH or STATE=ST_INITREF or STATE=ST_INITPALL)then	-- refresh
						MEMCKE		<='1';	--Auto refresh
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='0';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR(10 downto 0)	<=(others=>'0');
						MEMADR(12 downto 11)	<="11";
						MEMDATOE		<='0';
						if(STATE/=ST_INITREF and STATE/=ST_INITPALL )then
							STATE<=ST_REFRSH;
							REFCNT<=REFINT-1;
						end if;
					elsif(jSUB=JOB_WR)then 
						STATE<=ST_SUBWRITE;
						MEMCKE		<='1';	--Bank active
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<=SUBADRb(AWIDTH-1);
						MEMBA0		<=SUBADRb(AWIDTH-2);
						MEMADR		<=SUBADRb(AWIDTH-3 downto CAWIDTH);
						MEMDATOE		<='0';
						SUBJOB		<=JOB_NOP;
					elsif(jSUB=JOB_RD)then
						STATE<=ST_SUBREAD;
						MEMCKE		<='1';	--Bank active
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<=SUBADRb(AWIDTH-1);
						MEMBA0		<=SUBADRb(AWIDTH-2);
						MEMADR		<=SUBADRb(AWIDTH-3 downto CAWIDTH);
						MEMDATOE		<='0';
						SUBJOB		<=JOB_NOP;
					elsif((STATE=ST_FDEREAD or STATE=ST_FDEWRITE or STATE=ST_FECREAD or STATE=ST_FECWRITE or STATE=ST_SNDREAD or STATE=ST_SNDWRITE) and jCPU=JOB_RD and REFCNT/=0 and (CPUADRb(AWIDTH-1 downto 15)/=ADDR_GVRAM(AWIDTH-1 downto 15) or CPURDV2b='1'))then
						-- Window 1 went to FDC/FDC-EC/sound: serve the waiting main CPU read here.
						if(CPUADRb(AWIDTH-1 downto 15)=ADDR_GVRAM(AWIDTH-1 downto 15))then
							STATE<=ST_VREAD2;
						else
							STATE<=ST_READ2;
						end if;
						MEMCKE		<='1';	--Bank active
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<=CPUADRb(AWIDTH-1);
						MEMBA0		<=CPUADRb(AWIDTH-2);
						MEMADR		<=CPUADRb(AWIDTH-3 downto CAWIDTH);
						MEMDATOE		<='0';
						CPUJOB		<=JOB_NOP;
					elsif(STATE=ST_WRITE or STATE=ST_READ or STATE=ST_FDEREAD or STATE=ST_FDEWRITE or STATE=ST_FECREAD or STATE=ST_FECWRITE or STATE=ST_SNDREAD or STATE=ST_SNDWRITE or STATE=ST_SSREAD or STATE=ST_SSWRITE)then
						STATE<=ST_REFRSH;
						REFCNT<=REFINT-1;
						MEMCKE		<='1';	--Auto refresh
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='0';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR(10 downto 0)	<=(others=>'0');
						MEMADR(12 downto 11)	<="11";
						MEMDATOE		<='0';
					else
						MEMCKE		<='1';	--nop
						MEMCS_N		<='1';
						MEMRAS_N		<='1';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR(10 downto 0)	<=(others=>'0');
						MEMADR(12 downto 11)	<="11";
						MEMDATOE		<='0';
					end if;
				when 7 =>
					if(lSTATE=ST_VREAD)then
						CPUWAITb<='0';
					end if;
					case STATE is
					when ST_VWRITE =>
						MEMCKE		<='1';	--Write
						MEMCS_N		<='0';
						MEMRAS_N		<='1';
						MEMCAS_N		<='0';
						MEMWE_N		<='0';
						MEMUDQ		<=not VRAMWE(1);
						MEMLDQ		<=not VRAMWE(0);
						MEMBA1		<=CPUADRb(AWIDTH-1);
						MEMBA0		<=CPUADRb(AWIDTH-2);
						MEMADR		<=not VRAMWE(1 downto 0) & '0' & CPUADRb(9 downto 0);
						MEMDAT		<=ALUWD1 & ALUWD0;
						MEMDATOE		<='1';
					when others =>
						MEMCKE		<='1';	--nop
						MEMCS_N		<='1';
						MEMRAS_N		<='1';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR(10 downto 0)	<=(others=>'0');
						MEMADR(12 downto 11)	<="11";
						MEMDATOE		<='0';
					end case;
				when 8 =>
					case STATE is
					when ST_VWRITE =>
						MEMCKE		<='1';	--Write(cont)
						MEMCS_N		<='1';
						MEMRAS_N		<='1';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<=not VRAMWE(3);
						MEMLDQ		<=not VRAMWE(2);
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR(10 downto 0)	<=(others=>'0');
						MEMADR(12 downto 11)	<=not VRAMWE(3 downto 2);
						MEMDAT		<=CPUWDATb & ALUWD2;
						MEMDATOE		<='1';
						CPUWAITb		<='0';
					when ST_SUBREAD =>
						MEMCKE		<='1';	--Read
						MEMCS_N		<='0';
						MEMRAS_N		<='1';
						MEMCAS_N		<='0';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='0';
						MEMBA1		<=SUBADRb(AWIDTH-1);
						MEMBA0		<=SUBADRb(AWIDTH-2);
						MEMADR		<="100" & SUBADRb(9 downto 0);
						MEMDATOE		<='0';
					when ST_SUBWRITE =>
						MEMCKE		<='1';	--Write
						MEMCS_N		<='0';
						MEMRAS_N		<='1';
						MEMCAS_N		<='0';
						MEMWE_N		<='0';
						MEMUDQ		<='1';
						MEMLDQ		<='0';
						MEMBA1		<=SUBADRb(AWIDTH-1);
						MEMBA0		<=SUBADRb(AWIDTH-2);
						MEMADR		<="100" & SUBADRb(9 downto 0);
						MEMDAT		<=x"00" & SUBWDATb;
						MEMDATOE		<='1';
					when ST_READ2 =>
						MEMCKE		<='1';	--Read
						MEMCS_N		<='0';
						MEMRAS_N		<='1';
						MEMCAS_N		<='0';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='0';
						MEMBA1		<=CPUADRb(AWIDTH-1);
						MEMBA0		<=CPUADRb(AWIDTH-2);
						MEMADR		<="100" & CPUADRb(9 downto 0);
						MEMDATOE		<='0';
					when ST_VREAD2 =>
						MEMCKE		<='1';	--Read, both words as in ST_VREAD
						MEMCS_N		<='0';
						MEMRAS_N		<='1';
						MEMCAS_N		<='0';
						MEMWE_N		<='1';
						MEMUDQ		<='0';
						MEMLDQ		<='0';
						MEMBA1		<=CPUADRb(AWIDTH-1);
						MEMBA0		<=CPUADRb(AWIDTH-2);
						MEMADR		<="000" & CPUADRb(9 downto 0);
						MEMDATOE		<='0';
					when others =>
						MEMCKE		<='1';	--nop
						MEMCS_N		<='1';
						MEMRAS_N		<='1';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR(10 downto 0)	<=(others=>'0');
						MEMADR(12 downto 11)	<="11";
						MEMDATOE		<='0';
					end case;
				when 9 =>
					case STATE is
					when ST_VWRITE =>
						MEMCKE		<='1';	--Precharge all
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='1';
						MEMWE_N		<='0';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR		<=(others=>'1');
						MEMDATOE		<='0';
					when ST_VREAD2 =>
						MEMCKE		<='1';	--Read(cont.): DQM low for the 2nd word
						MEMCS_N		<='1';
						MEMRAS_N		<='1';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='0';
						MEMLDQ		<='0';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR		<=(others=>'0');
						MEMDATOE		<='0';
					when ST_SUBWRITE =>
						MEMCKE		<='1';	--Precharge all
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='1';
						MEMWE_N		<='0';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR		<=(others=>'1');
						MEMDATOE		<='0';
						SUBWAITb		<='0';
					when others =>
						MEMCKE		<='1';	--nop
						MEMCS_N		<='1';
						MEMRAS_N		<='1';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR(10 downto 0)	<=(others=>'0');
						MEMADR(12 downto 11)	<="11";
						MEMDATOE	<='0';
					end case;
				when 10 =>
					case STATE is
					when ST_SUBREAD | ST_READ2 | ST_VREAD2 =>
						MEMCKE		<='1';	--precharge all banks
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='1';
						MEMWE_N		<='0';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR		<=(others=>'1');
						MEMDATOE		<='0';
					when others =>
						MEMCKE		<='1';	--nop
						MEMCS_N		<='1';
						MEMRAS_N		<='1';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR(10 downto 0)	<=(others=>'0');
						MEMADR(12 downto 11)	<="11";
						MEMDATOE		<='0';
					end case;
				when 11 =>
					-- SUBWAITb is not released here: SUBRDAT1 is captured in slot 12,
					-- so releasing it in this slot would signal the sub CPU a tick early.
					if(STATE/=ST_INITREF and STATE/=ST_INITMRS and STATE/=ST_INITPALL)then
						if(jVID=JOB_RD)then
							STATE<=ST_VIDREAD;
							VIDJOB<=JOB_NOP;
						else
							STATE<=ST_REFRSH;
							REFCNT<=REFINT-1;
						end if;
					end if;
					MEMCKE		<='1';	--nop
					MEMCS_N		<='1';
					MEMRAS_N		<='1';
					MEMCAS_N		<='1';
					MEMWE_N		<='1';
					MEMUDQ		<='1';
					MEMLDQ		<='1';
					MEMBA1		<='0';
					MEMBA0		<='0';
					MEMADR(10 downto 0)	<=(others=>'0');
					MEMADR(12 downto 11)	<="11";
					MEMDATOE		<='0';
				when 12 =>
					-- Release SUBWAITb in the same slot and on the same condition as the
					-- SUBRDAT1 capture. STATE was already reassigned in slot 11, so use lSTATE.
					if(lSTATE=ST_SUBREAD)then
						SUBWAITb<='0';
					end if;
					if(lSTATE=ST_READ2)then
						CPUWAITb<='0';
					end if;
					case STATE is
					when ST_VIDREAD =>
						MEMCKE		<='1';	--Bank active
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<=VIDADRb(AWIDTH-1);
						MEMBA0		<=VIDADRb(AWIDTH-2);
						MEMADR		<=VIDADRb(AWIDTH-3 downto CAWIDTH);
						MEMDATOE		<='0';
					when ST_REFRSH =>
						MEMCKE		<='1';	--Auto refresh
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='0';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR(10 downto 0)	<=(others=>'0');
						MEMADR(12 downto 11)	<="11";
						MEMDATOE	<='0';
					when others =>
						MEMCKE		<='1';	--nop
						MEMCS_N		<='1';
						MEMRAS_N		<='1';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR(10 downto 0)	<=(others=>'0');
						MEMADR(12 downto 11)	<="11";
						MEMDATOE		<='0';
					end case;
				when 14 =>
					case STATE is
					when ST_VIDREAD =>	--Read
						MEMCKE		<='1';
						MEMCS_N		<='0';
						MEMRAS_N		<='1';
						MEMCAS_N		<='0';
						MEMWE_N		<='1';
						MEMUDQ		<='0';
						MEMLDQ		<='0';
						MEMBA1		<=VIDADRb(AWIDTH-1);
						MEMBA0		<=VIDADRb(AWIDTH-2);
						MEMADR		<="000" & VIDADRb(9 downto 0);
						MEMDATOE		<='0';
					when others =>
						MEMCKE		<='1';	--nop
						MEMCS_N		<='1';
						MEMRAS_N		<='1';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR(10 downto 0)	<=(others=>'0');
						MEMADR(12 downto 11)	<="11";
						MEMDATOE		<='0';
					end case;
				when 15	=>
					case STATE is
					when ST_VIDREAD =>
						MEMCKE		<='1';	--Read(cont.)
						MEMCS_N		<='1';
						MEMRAS_N		<='1';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='0';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR		<=(others=>'0');
						MEMDATOE		<='0';
					when others =>
						MEMCKE		<='1';	--nop
						MEMCS_N		<='1';
						MEMRAS_N	<='1';
						MEMCAS_N	<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR(10 downto 0)	<=(others=>'0');
						MEMADR(12 downto 11)	<="11";
						MEMDATOE		<='0';
					end case;
				when 16 =>
					case STATE is
					when ST_VIDREAD =>
						MEMCKE		<='1';	--precharge all banks
						MEMCS_N		<='0';
						MEMRAS_N		<='0';
						MEMCAS_N		<='1';
						MEMWE_N		<='0';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR		<=(others=>'1');
						MEMDATOE		<='0';
					when others =>
						MEMCKE		<='1';	--nop
						MEMCS_N		<='1';
						MEMRAS_N		<='1';
						MEMCAS_N		<='1';
						MEMWE_N		<='1';
						MEMUDQ		<='1';
						MEMLDQ		<='1';
						MEMBA1		<='0';
						MEMBA0		<='0';
						MEMADR(10 downto 0)	<=(others=>'0');
						MEMADR(12 downto 11)	<="11";
						MEMDATOE		<='0';
					end case;
				when 17 =>
					MEMCKE		<='1';	--nop
					MEMCS_N		<='1';
					MEMRAS_N		<='1';
					MEMCAS_N		<='1';
					MEMWE_N		<='1';
					MEMUDQ		<='1';
					MEMLDQ		<='1';
					MEMBA1		<='0';
					MEMBA0		<='0';
					MEMADR(10 downto 0)	<=(others=>'0');
					MEMADR(12 downto 11)	<="11";
					MEMDATOE		<='0';
				when 18 =>
					MEMCKE		<='1';	--nop
					MEMCS_N		<='1';
					MEMRAS_N		<='1';
					MEMCAS_N		<='1';
					MEMWE_N		<='1';
					MEMUDQ		<='1';
					MEMLDQ		<='1';
					MEMBA1		<='0';
					MEMBA0		<='0';
					MEMADR(10 downto 0)	<=(others=>'0');
					MEMADR(12 downto 11)	<="11";
					MEMDATOE	<='0';
					if(STATE=ST_INITPALL)then
						STATE<=ST_INITREF;
						REFCNT<=INITR_TIMES;
					elsif(STATE=ST_INITREF)then
						if(REFCNT>0)then
							REFCNT<=REFCNT-1;
						else
							STATE<=ST_INITMRS;
						end if;
					else
						if(HOLD='1' and SS_MREQ='1')then
							if(SS_MWR='1')then
								STATE<=ST_SSWRITE;
							else
								STATE<=ST_SSREAD;
							end if;
							ss_madrb<=SS_MADR;
							ss_mwdatb<=SS_MWDAT;
						elsif(REFCNT=0)then
							-- A write waits a round at most (below): it takes window 1, and window 2 refreshes.
							if(jFDE=JOB_WR)then
								STATE<=ST_FDEWRITE;
								FDEWDEF<='0';
							else
								STATE<=ST_REFRSH;
							end if;
						else
							REFCNT<=REFCNT-1;
							-- The FD emulator reads ahead as the disk turns, motor on or off,
							-- with no client waiting for it: a waiting main CPU access goes first,
							-- or a disk in a drive slows the CPU by up to 0.25%.
							-- A write passes over one round when a main CPU access waits, never more
							-- (that round goes by the order below): the FD emulator loses a byte that
							-- comes before the last one is written.
							if(jFDE=JOB_WR and jCPU/=JOB_NOP)then
								FDEWDEF<='1';
							end if;
							if(jFDE=JOB_RD and jCPU=JOB_NOP)then
								STATE<=ST_FDEREAD;
							elsif(jFDE=JOB_WR and (jCPU=JOB_NOP or FDEWDEF='1'))then
								STATE<=ST_FDEWRITE;
								FDEWDEF<='0';
							-- A waiting main CPU access goes before the FDC-EC: an image sync to SD
							-- reads and writes the image through it back to back, which would
							-- slow the CPU by about 3.5%.
							elsif(jFEC=JOB_RD and jCPU=JOB_NOP)then
								STATE<=ST_FECREAD;
							elsif(jFEC=JOB_WR and jCPU=JOB_NOP)then
								STATE<=ST_FECWRITE;
							elsif(jSND=JOB_RD)then
								STATE<=ST_SNDREAD;
							elsif(jSND=JOB_WR)then
								STATE<=ST_SNDWRITE;
							elsif(CPUADRb(AWIDTH-1 downto 15)=ADDR_GVRAM(AWIDTH-1 downto 15))then
								if(jCPU=JOB_RD)then
									STATE<=ST_VREAD;
								elsif(jCPU=JOB_WR)then
									STATE<=ST_VWRITE;
								else
									if(jSUB=JOB_RD)then
										STATE<=ST_SUBREAD;
									elsif(jSUB=JOB_WR)then
										STATE<=ST_SUBWRITE;
									else
										STATE<=ST_REFRSH;
									end if;
								end if;
							else
								if(jCPU=JOB_RD)then
									STATE<=ST_READ;
								elsif(jCPU=JOB_WR)then
									STATE<=ST_WRITE;
								else
									if(jSUB=JOB_RD)then
										STATE<=ST_SUBREAD;
									elsif(jSUB=JOB_WR)then
										STATE<=ST_SUBWRITE;
									else
										STATE<=ST_REFRSH;
									end if;
								end if;
							end if;
						end if;
						-- pCPURD<=CPURD;
						-- pCPUWR<=CPUWR;
						-- pCPUADR<=CPUADR;
					end if;
				when others =>
					MEMCKE		<='1';
					MEMCS_N		<='1';
					MEMRAS_N		<='1';
					MEMCAS_N		<='1';
					MEMWE_N		<='1';
					MEMUDQ		<='1';
					MEMLDQ		<='1';
					MEMBA1		<='0';
					MEMBA0		<='0';
					MEMADR(10 downto 0)	<=(others=>'0');
					MEMADR(12 downto 11)	<="11";
					MEMDATOE	<='0';
				end case;
				if(clkcount=18)then
					clkcount<=0;
				else
					clkcount<=clkcount+1;
				end if;
			end if;
			lCPUWR<=lCPUWR(2 downto 0) & CPUWR;
			lCPURD<=lCPURD(2 downto 0) & CPURD;
			lSUBWR<=lSUBWR(2 downto 0) & SUBWR;
			lSUBRD<=lSUBRD(2 downto 0) & SUBRD;
			lVIDRD<=lVIDRD(0) & VIDRD;
			lSTATE<=STATE;
			-- save and restore: after everything above, so this wins (the engine goes on)
			if(DIRSet='1')then
				CPUWAITb<=DIR(0); VIDWAITb<=DIR(1); SUBWAITb<=DIR(2); FDEWAITb<=DIR(3); FECWAITb<=DIR(4); SNDWAITb<=DIR(5);
				CPURDV2b<=DIR(6);
				FDEACKb<=DIR(7); FECACKb<=DIR(8); SNDACKb<=DIR(9);
				FDEBSY<=DIR(10); FECBSY<=DIR(11); SNDBSY<=DIR(12);
				-- not in the words: a save waits for SS_QUIET (FDEJOB at none), and FDEWDEF is 1 only with an FD emulator write waiting
				-- (while frozen only this load and the reset move it: the rest sets and clears it on jFDE=JOB_WR, and jFDE is JOB_NOP while HOLD)
				FDEWDEF<='0';
				CPUJOB<=tojob(DIR(14 downto 13)); SUBJOB<=tojob(DIR(16 downto 15)); VIDJOB<=conv_integer(DIR(17 downto 17));
				FDEJOB<=tojob(DIR(19 downto 18)); FECJOB<=tojob(DIR(21 downto 20)); SNDJOB<=tojob(DIR(23 downto 22));
				lCPUWR<=DIR(27 downto 24); lCPURD<=DIR(31 downto 28); lSUBWR<=DIR(35 downto 32); lSUBRD<=DIR(39 downto 36);
				lVIDRD<=DIR(41 downto 40);
				if(conv_integer(DIR(49 downto 42))>REFINT-1)then REFCNT<=REFINT-1; else REFCNT<=conv_integer(DIR(49 downto 42)); end if;
				CPUWDATb<=DIR(57 downto 50); SUBWDATb<=DIR(65 downto 58); SNDWDATb<=DIR(73 downto 66);
				FDEWDATb<=DIR(89 downto 74); FECWDATb<=DIR(105 downto 90);
				CPUADRb<=DIR(266+AWIDTH-1 downto 266); SUBADRb<=DIR(266+2*AWIDTH-1 downto 266+AWIDTH);
				VIDADRb<=DIR(266+3*AWIDTH-1 downto 266+2*AWIDTH); FDEADRb<=DIR(266+4*AWIDTH-1 downto 266+3*AWIDTH);
				FECADRb<=DIR(266+5*AWIDTH-1 downto 266+4*AWIDTH); SNDADRb<=DIR(266+6*AWIDTH-1 downto 266+5*AWIDTH);
			elsif(HOLD='1')then
				CPUWAITb<=CPUWAITb; VIDWAITb<=VIDWAITb; SUBWAITb<=SUBWAITb; FDEWAITb<=FDEWAITb; FECWAITb<=FECWAITb; SNDWAITb<=SNDWAITb;
				CPURDV2b<=CPURDV2b;
				FDEACKb<=FDEACKb; FECACKb<=FECACKb; SNDACKb<=SNDACKb;
				FDEBSY<=FDEBSY; FECBSY<=FECBSY; SNDBSY<=SNDBSY;
				CPUJOB<=CPUJOB; SUBJOB<=SUBJOB; VIDJOB<=VIDJOB; FDEJOB<=FDEJOB; FECJOB<=FECJOB; SNDJOB<=SNDJOB;
				lCPUWR<=lCPUWR; lCPURD<=lCPURD; lSUBWR<=lSUBWR; lSUBRD<=lSUBRD; lVIDRD<=lVIDRD;
				REFCNT<=REFCNT;
				CPUWDATb<=CPUWDATb; SUBWDATb<=SUBWDATb; SNDWDATb<=SNDWDATb; FDEWDATb<=FDEWDATb; FECWDATb<=FECWDATb;
				CPUADRb<=CPUADRb; SUBADRb<=SUBADRb; VIDADRb<=VIDADRb; FDEADRb<=FDEADRb; FECADRb<=FECADRb; SNDADRb<=SNDADRb;
			end if;
		end if;
	end process;

	SUBRDAT<=SUBRDAT0 when SUBRSEL='0' else SUBRDAT1;
	
	process(memclk,rstn)begin
		if(rstn='0')then
			ALURD0b		<=(others=>'0');
			ALURD1b		<=(others=>'0');
			ALURD2b		<=(others=>'0');
			CPURDATb		<=(others=>'0');
			MRAMDATb		<=(others=>'0');
			SUBRDAT0	<=(others=>'0');
			SUBRDAT1	<=(others=>'0');
			SUBRSEL		<='0';
			VIDDAT0b		<=(others=>'0');
			VIDDAT1b		<=(others=>'0');
			VIDDAT2b		<=(others=>'0');
			FDERDATb		<=(others=>'0');
			FECRDATb		<=(others=>'0');
		elsif(memclk' event and memclk='1')then
			case clkcount is
			when 0 =>
				if(lSTATE=ST_VIDREAD)then
					VIDDAT2b<=PMEMDAT(7 downto 0);
				end if;
			when 6 =>
				case STATE is
				when ST_VWRITE | ST_VREAD =>
					ALURD0b<=PMEMDAT(7 downto 0);
					ALURD1b<=PMEMDAT(15 downto 8);
					if(STATE=ST_VREAD)then
						if(VRAMRSEL=0)then
							CPURDATb<=PMEMDAT(7 downto 0);
						elsif(VRAMRSEL=1)then
							CPURDATb<=PMEMDAT(15 downto 8);
						end if;
					end if;
				when ST_READ =>
					CPURDATb<=PMEMDAT(7 downto 0);
					MRAMDATb<=PMEMDAT(7 downto 0);
				when ST_SUBREAD =>
					SUBRDAT0<=PMEMDAT(7 downto 0);
					SUBRSEL<='0';
				when ST_FDEREAD =>
					FDERDATb<=PMEMDAT;
				when ST_FECREAD =>
					FECRDATb<=PMEMDAT;
				when ST_SNDREAD =>
					if(SNDH_Ln='0')then
						SNDRDATb<=PMEMDAT(7 downto 0);
					else
						SNDRDATb<=PMEMDAT(15 downto 8);
					end if;
				when others =>
				end case;
			when 7 =>
				if(STATE=ST_VWRITE or lSTATE=ST_VREAD)then
					ALURD2b<=PMEMDAT(7 downto 0);
				end if;
				if(lSTATE=ST_VREAD)then
					if(VRAMRSEL=2)then
						CPURDATb<=PMEMDAT(7 downto 0);
					elsif(VRAMRSEL=3)then
						CPURDATb<=PMEMDAT(15 downto 8);
					end if;
					MRAMDATb<=PMEMDAT(15 downto 8);
				end if;
			when 12 =>
				-- lSTATE: window 3 arbitration in slot 11 has already reassigned STATE.
				if(lSTATE=ST_SUBREAD)then
					SUBRDAT1<=PMEMDAT(7 downto 0);
					SUBRSEL<='1';
				end if;
				if(lSTATE=ST_READ2)then
					CPURDATb<=PMEMDAT(7 downto 0);
					MRAMDATb<=PMEMDAT(7 downto 0);
				end if;
				if(lSTATE=ST_VREAD2)then
					ALURD0b<=PMEMDAT(7 downto 0);
					ALURD1b<=PMEMDAT(15 downto 8);
					if(VRAMRSEL=0)then
						CPURDATb<=PMEMDAT(7 downto 0);
					elsif(VRAMRSEL=1)then
						CPURDATb<=PMEMDAT(15 downto 8);
					end if;
				end if;
			when 13 =>
				if(VREAD2W1='1')then
					ALURD2b<=PMEMDAT(7 downto 0);
					if(VRAMRSEL=2)then
						CPURDATb<=PMEMDAT(7 downto 0);
					elsif(VRAMRSEL=3)then
						CPURDATb<=PMEMDAT(15 downto 8);
					end if;
					MRAMDATb<=PMEMDAT(15 downto 8);
				end if;
			when 18 =>
				if(STATE=ST_VIDREAD)then
					VIDDAT0b<=PMEMDAT(7 downto 0);
					VIDDAT1b<=PMEMDAT(15 downto 8);
				end if;
			when others =>
			end case;
			-- save and restore: after the case, so this wins
			if(DIRSet='1')then
				ALURD0b<=DIR(113 downto 106); ALURD1b<=DIR(121 downto 114); ALURD2b<=DIR(129 downto 122);
				CPURDATb<=DIR(137 downto 130); MRAMDATb<=DIR(145 downto 138); SNDRDATb<=DIR(153 downto 146);
				FDERDATb<=DIR(169 downto 154); FECRDATb<=DIR(185 downto 170);
				SUBRDAT0<=DIR(193 downto 186); SUBRDAT1<=DIR(201 downto 194); SUBRSEL<=DIR(202);
				VIDDAT0b<=DIR(210 downto 203); VIDDAT1b<=DIR(218 downto 211); VIDDAT2b<=DIR(226 downto 219);
			elsif(HOLD='1')then
				ALURD0b<=ALURD0b; ALURD1b<=ALURD1b; ALURD2b<=ALURD2b;
				CPURDATb<=CPURDATb; MRAMDATb<=MRAMDATb; SNDRDATb<=SNDRDATb;
				FDERDATb<=FDERDATb; FECRDATb<=FECRDATb;
				SUBRDAT0<=SUBRDAT0; SUBRDAT1<=SUBRDAT1; SUBRSEL<=SUBRSEL;
				VIDDAT0b<=VIDDAT0b; VIDDAT1b<=VIDDAT1b; VIDDAT2b<=VIDDAT2b;
			end if;
		end if;
	end process;

	process(memclk)begin
		if(memclk' event and memclk='1')then
			PMEMCKE		<=MEMCKE;
			PMEMCS_N		<=MEMCS_N;
			PMEMRAS_N	<=MEMRAS_N;
			PMEMCAS_N	<=MEMCAS_N;
			PMEMWE_N		<=MEMWE_N;
			PMEMUDQ		<=MEMUDQ;
			PMEMLDQ		<=MEMLDQ;
			PMEMBA1		<=MEMBA1;
			PMEMBA0		<=MEMBA0;
			PMEMADR		<=MEMADR;
			if(MEMDATOE='1')then
				PMEMDAT		<=MEMDAT;
			else
				PMEMDAT		<=(others=>'Z');
			end if;
		end if;
	end process;

	process(memclk)begin
		if(memclk' event and memclk='1')then
		if(rstn='0')then
			CPURSTnb<='0';
			-- CLKMb<='0';
			CLKSFT<=(others=>'0');
			SUBCSFT<=(others=>'0');
		elsif(DIRSet='1')then
			CLKSFT<=DIR(245 downto 227);
			SUBCSFT<=DIR(264 downto 246);
			CPURSTnb<=not DIR(265);
		elsif(HOLD='1')then
			null;
		else
			if(STATE=ST_INITREF or STATE=ST_INITMRS or STATE=ST_INITPALL)then
				CPURSTnb<='0';
			else
				CPURSTnb<='1';
				if(clkcount=18)then
					-- CLKMb<=CLOCKM;
					-- 19-tick round: one rising edge = 75/19 = 3.947 MHz, two = 7.895 MHz
					if(CLOCKM='1')then
						CLKSFT<="0000011111000011111";
					else
						CLKSFT<="0000011111111100000";
					end if;
				else
					CLKSFT<=CLKSFT(17 downto 0) & CLKSFT(18);
				end if;
				if(clkcount=18)then
					-- Sub CPU: one rising edge per round = 75/19 = 3.947 MHz, 9 ticks
					-- (about half a clock) after the 4 MHz main CPU clock, which matches
					-- the handshake timing measured on a FH (at 8 MHz it rises with the
					-- second main CPU rising edge)
					SUBCSFT<="1111000000000011111";
				else
					SUBCSFT<=SUBCSFT(17 downto 0) & SUBCSFT(18);
				end if;
				
			end if;
		end if;
		end if;
	end process;
	CPUCLK<=CLKSFT(18);
	SUBCLKb<=SUBCSFT(18);

	-- Next value of SUBCSFT, following the process above (held during SDRAM
	-- init, reloaded at clkcount=18, rotated otherwise). In reset STATE is
	-- ST_INITPALL, so the enables below stay '0' without rstn here; leaving it
	-- out keeps srstn, which is released on the falling edge, off their path.
	nextsubc<=	SUBCSFT						when (STATE=ST_INITREF or STATE=ST_INITMRS or STATE=ST_INITPALL or HOLD='1') else
				"1111000000000011111"		when clkcount=18 else
				SUBCSFT(17 downto 0) & SUBCSFT(18);
	SUBCE_R<='1' when SUBCSFT(18)='0' and nextsubc(18)='1' else '0';
	SUBCE_F<='1' when SUBCSFT(18)='1' and nextsubc(18)='0' else '0';

	-- Next value of CLKSFT, following the same process (held during SDRAM init,
	-- reloaded by CLOCKM at clkcount=18, rotated otherwise; rstn left out as
	-- above).
	nextcpuc<=	CLKSFT						when (STATE=ST_INITREF or STATE=ST_INITMRS or STATE=ST_INITPALL or HOLD='1') else
				"0000011111000011111"		when clkcount=18 and CLOCKM='1' else
				"0000011111111100000"		when clkcount=18 else
				CLKSFT(17 downto 0) & CLKSFT(18);
	CPUCE_R<='1' when CLKSFT(18)='0' and nextcpuc(18)='1' else '0';
	CPUCE_F<='1' when CLKSFT(18)='1' and nextcpuc(18)='0' else '0';

	ALUCWD<=CPUWDATb;
	SUBCLK<=SUBCLKb;
	
end MAIN;
					

						

						
						
				
			
			
