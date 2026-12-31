library ieee;
use ieee.std_logic_1164.all;
use ieee.std_logic_arith.all;
use ieee.std_logic_unsigned.all;
use work.VIDEO_TIMING_pkg.all;

entity GRAPHSCR is
port(
	GRAMADR	:out std_logic_vector(13 downto 0);
	GRAMRD	:out std_logic;
	GRAMWAIT:in std_logic;
	GRAMDAT0:in std_logic_vector(7 downto 0);
	GRAMDAT1:in std_logic_vector(7 downto 0);
	GRAMDAT2:in std_logic_vector(7 downto 0);

	BITOUT0	:out std_logic;
	BITOUT1	:out std_logic;
	BITOUT2	:out std_logic;
	BITOUTM	:out std_logic;
	BITOUTE	:out std_logic;
	BITOUTG	:out std_logic;		-- 1: a line between 200-line graphics lines at 24kHz
	
	GRAPHEN	:in std_logic;
	LOWRES	:in std_logic;
	MONOEN	:in std_logic_vector(2 downto 0);
	
	UCOUNT	:in integer range 0 to DOTPU-1;
	HUCOUNT	:in integer range 0 to HUWMAX-1;
	VCOUNT	:in integer range 0 to VWMAX-1;
	HCOMP	:in std_logic;
	VCOMP	:in std_logic;
	
	clk		:in std_logic;
	rstn	:in std_logic;
	ce		:in std_logic := '1';

	VT24	:in std_logic	:='0';		-- 1:24kHz or 15kHz timing (lines from the CRTC)
	VT15	:in std_logic	:='0';		-- 1:15kHz timing: every line read once
	VRET24	:in integer range 0 to VWMAX-1	:=VRETMIN24;	-- retrace lines in 24kHz or 15kHz timing
	HIVT	:in integer range 0 to HUWMAX-1	:=HIV24;	-- retrace characters of a line in 24kHz or 15kHz timing
	HCHT	:in integer range 2 to HUVIS	:=HUVIS;	-- characters shown a line in 24kHz or 15kHz timing

	--Save and restore: while HOLD is '1' every register keeps its value (the line
	--buffer too: its clock enable is held), REG shows those that make the graphics
	--RAM reads (the state, the address, GRAMRD, the count, LINEEN, LOWRESb), and DIRSet,
	--given while HOLD is '1', loads back what REG showed (DIR is not checked but for the
	--state). The others and the line buffer
	--make only the dots: they start again with the next line that is read (DAT1SEL with the
	--next frame).
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(26 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(26 downto 0)	:=(others=>'0')
);
end GRAPHSCR;

architecture MAIN of GRAPHSCR is
component graphbuf
	generic(
		W			: integer := 8
	);
	PORT
	(
		clock		: IN STD_LOGIC  := '1';
		data		: IN STD_LOGIC_VECTOR (W-1 DOWNTO 0);
		rdaddress		: IN STD_LOGIC_VECTOR (6 DOWNTO 0);
		wraddress		: IN STD_LOGIC_VECTOR (6 DOWNTO 0);
		wren		: IN STD_LOGIC  := '0';
		q		: OUT STD_LOGIC_VECTOR (W-1 DOWNTO 0);
		ce		: IN STD_LOGIC  := '1'
	);
END component;

component delayer is
generic(
	counts	:integer	:=5
);
port(
	a		:in std_logic;
	q		:out std_logic;
	
	clk		:in std_logic;
	rstn	:in std_logic;
	ce		:in std_logic := '1';

	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(counts downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(counts downto 0)	:=(others=>'0')
);
end component;

signal	WDAT0	:std_logic_vector(7 downto 0);
signal	WDAT1	:std_logic_vector(7 downto 0);
signal	WDAT2	:std_logic_vector(7 downto 0);
signal	WDATE	:std_logic_vector(7 downto 0);
signal	RDAT0	:std_logic_vector(7 downto 0);
signal	RDAT1	:std_logic_vector(7 downto 0);
signal	RDAT2	:std_logic_vector(7 downto 0);
signal	RDATE	:std_logic_vector(7 downto 0);
signal	WDATX	:std_logic_vector(24 downto 0);
signal	RDATX	:std_logic_vector(24 downto 0);
signal	BUFWE	:std_logic;
signal	WADR	:std_logic_vector(6 downto 0);
signal	RADR	:std_logic_vector(6 downto 0);
signal	BUFSTATE	:integer range 0 to 4;
	constant BS_IDLE	:integer	:=0;
	constant BS_RWAIT	:integer	:=1;
	constant BS_READ	:integer	:=2;
	constant BS_LOFF	:integer	:=3;
	constant BS_WRITE	:integer	:=4;
signal	BUFCNT	:integer range 0 to HUVIS-1;
signal	DAT1SEL	:std_logic;
signal	LOWRESb	:std_logic;
signal	LINEEN	:std_logic;
signal	NXTDOT0	:std_logic_vector(7 downto 0);
signal	NXTDOT1	:std_logic_vector(7 downto 0);
signal	NXTDOT2	:std_logic_vector(7 downto 0);
signal	NXTDOTM	:std_logic_vector(7 downto 0);
signal	NXTDOTE	:std_logic_vector(7 downto 0);
signal	NXTDOTG	:std_logic_vector(7 downto 0);
signal	CURDOT0	:std_logic_vector(7 downto 0);
signal	CURDOT1	:std_logic_vector(7 downto 0);
signal	CURDOT2	:std_logic_vector(7 downto 0);
signal	CURDOTM	:std_logic_vector(7 downto 0);
signal	CURDOTE	:std_logic_vector(7 downto 0);
signal	CURDOTG	:std_logic_vector(7 downto 0);
signal	DHCOMP	:std_logic;
signal	DVCOMP	:std_logic;
signal	GRAMADRb:std_logic_vector(13 downto 0);
signal	MONOFL0	:std_logic_vector(7 downto 0);
signal	MONOFL1	:std_logic_vector(7 downto 0);
signal	MONOFL2	:std_logic_vector(7 downto 0);
signal  BUFWEL : std_logic;
signal	GAPL	:std_logic;
signal	vivs	:integer range 0 to VWMAX-1;
signal	GOVER	:std_logic;	-- 24kHz, 15kHz: past the 400 (200) graphic lines of a long text set
signal	hivs	:integer range 0 to HUWMAX-1;
signal	GRAMRDb	:std_logic;
signal	bce		:std_logic;
signal	gchs	:integer range 2 to HUVIS;	-- bytes read a line (the rest are past the line)

begin
	bce<=ce and not HOLD;
	--The three planes and the line flag share the addresses and the write: one RAM 25 bits wide
	--(WDATE is all 1 or all 0, so it is kept as one bit).
	WDATX<=WDATE(0) & WDAT2 & WDAT1 & WDAT0;
	bufx    :graphbuf generic map(25) port map(clk,WDATX,RADR,WADR,BUFWEL,RDATX,bce);
	RDAT0<=RDATX(7 downto 0);
	RDAT1<=RDATX(15 downto 8);
	RDAT2<=RDATX(23 downto 16);
	RDATE<=(others=>RDATX(24));

	-- 200-line graphics: 24kHz writes the skipped line as no graphics (see GAPL);
	-- 31kHz repeats the line above. Past the 400 (15kHz 200) graphic lines the line is
	-- written as no graphics in 15kHz too.
	BUFWEL <= BUFWE when LINEEN='1' or (VT24='1' and VT15='0') or GOVER='1' else '0';
	
	WDAT0<=GRAMDAT0 when LINEEN='1' else (others=>'0');
	WDAT1<=GRAMDAT1 when LINEEN='1' else (others=>'0');
	WDAT2<=GRAMDAT2 when LINEEN='1' else (others=>'0');
	WDATE<=(others=>'1') when LINEEN='1' else (others=>'0');
	
	GRAMADR<=GRAMADRb;
	GRAMRD<=GRAMRDb;

	vivs<=VRET24 when VT24='1' else VIV;
	--A text set may show more than 400 (15kHz 200) lines: the lines past them have no graphics
	GOVER<='1' when VT24='1' and VT15='0' and VCOUNT>=vivs+VVIS else
			'1' when VT24='1' and VT15='1' and VCOUNT>=vivs+VVIS/2 else
			'0';
	hivs<=HIVT when VT24='1' else HIV;
	gchs<=HCHT when VT24='1' else HUVIS;
	
	process(clk,rstn)begin
		if(rstn='0')then
			BUFSTATE<=BS_IDLE;
			WADR<=(others=>'0');
			GRAMADRb<=(others=>'0');
			GRAMRDb<='0';
			BUFWE<='0';
			BUFCNT<=0;
			DAT1SEL<='0';
			LINEEN<='1';
			GAPL<='0';
		elsif(clk' event and clk='1')then
		 if(DIRSet='1')then
			if(conv_integer(DIR(2 downto 0))>BS_WRITE)then
				BUFSTATE<=BS_IDLE;	-- a number out of the states starts over
			else
				BUFSTATE<=conv_integer(DIR(2 downto 0));
			end if;
			GRAMADRb<=DIR(16 downto 3);
			GRAMRDb<=DIR(17);
			BUFCNT<=conv_integer(DIR(24 downto 18));
			LINEEN<=DIR(25);
			LOWRESb<=DIR(26);
		 elsif(HOLD='0' and ce='1')then
			BUFWE<='0';
			case BUFSTATE is
			when BS_IDLE =>
				if(HUCOUNT=0 and UCOUNT=0)then
					-- this line is written as no graphics (24kHz, 200 lines): marked for the output,
					-- which shows it black in color mode and in the background color in black and white mode
					if(VT24='1' and LINEEN='0' and VCOUNT/=vivs)then
						GAPL<='1';
					else
						GAPL<='0';
					end if;
					if(VCOUNT=vivs)then
						GRAMADRb<=(others=>'0');
						DAT1SEL<='0';
						LOWRESb<=LOWRES or VT15;	-- 15kHz: no 400-line mode
						LINEEN<='1';
					elsif(VCOUNT=(vivs+(VVIS/2)) and LOWRESb='0')then
						GRAMADRb<=(others=>'0');
						DAT1SEL<='1';
						LINEEN<='1';
					end if;
					BUFCNT<=0;
					WADR<=(others=>'0');
					if(LOWRESb='0')then
						if(LINEEN='1')then
							BUFSTATE<=BS_RWAIT;
							GRAMRDb<='1';
						else
							BUFSTATE<=BS_LOFF;
						end if;
					else
							BUFSTATE<=BS_RWAIT;
							GRAMRDb<='1';
					end if;
					if(GOVER='1')then
						LINEEN<='0';
						GAPL<='1';
						BUFSTATE<=BS_LOFF;
						GRAMRDb<='0';
					end if;
				end if;
			when BS_RWAIT =>
				if(GRAMWAIT='1')then
					BUFSTATE<=BS_READ;
				end if;
			when BS_READ =>
				if(GRAMWAIT='0')then
					BUFWE<='1';
					BUFSTATE<=BS_WRITE;
					GRAMRDb<='0';
				end if;
			when BS_LOFF =>
				BUFWE<='1';
				BUFSTATE<=BS_WRITE;
			when BS_WRITE =>
				if(LINEEN='1')then
					GRAMADRb<=GRAMADRb+1;
				end if;
				WADR<=WADR+1;
				if(BUFCNT<(gchs-1))then
					if(LINEEN='1')then
						BUFSTATE<=BS_RWAIT;
						GRAMRDb<='1';
					else
						BUFSTATE<=BS_LOFF;
					end if;
					BUFCNT<=BUFCNT+1;
				else
					--a line of fewer characters reads only its bytes: the address steps past the rest
					if(LINEEN='1')then
						GRAMADRb<=GRAMADRb+1+(HUVIS-gchs);
					end if;
					if(LOWRESb='1' and VT15='0')then
						if(LINEEN='0')then
							LINEEN<='1';
						else
							LINEEN<='0';
						end if;
					else
						LINEEN<='1';
					end if;
					BUFSTATE<=BS_IDLE;
				end if;
			when others =>
				BUFSTATE<=BS_IDLE;
			end case;
		 end if;
		end if;
	end process;

	Hdelay	:delayer generic map(2) port map(HCOMP,DHCOMP,clk,rstn,ce,HOLD,open,'0');
	Vdelay	:delayer generic map(4) port map(VCOMP,DVCOMP,clk,rstn,ce,HOLD,open,'0');
	
	MONOFL0<=(others=>MONOEN(0));
	MONOFL1<=(others=>MONOEN(1));
	MONOFL2<=(others=>MONOEN(2));
	
	process (clk,rstn)
	-- variable VVISCOUNT :integer range 0 to VIV-1;
	-- variable VVISCV	:std_logic_vector(8 downto 0);
	variable BNXTDOT	:std_logic_vector(7 downto 0);
	begin
		if(rstn='0')then
			NXTDOT0<=(others=>'0');
			NXTDOT1<=(others=>'0');
			NXTDOT2<=(others=>'0');
			NXTDOTM<=(others=>'0');
			NXTDOTE<=(others=>'0');
			NXTDOTG<=(others=>'0');
			RADR<=(others=>'0');
		elsif(clk' event and clk='1')then
		 if(HOLD='0' and ce='1')then

-- Data	section
			if(DHCOMP='1')then
				RADR<=(others=>'0');
			end if;

			-- if(VCOUNT>=VIV)then
			--	VVISCOUNT:=VCOUNT-VIV;
			-- else
			--	VVISCOUNT:=0;
			--end if;
			-- VVISCV:=conv_std_logic_vector(VVISCOUNT,9);

			if(UCOUNT=4)then
				if(VCOUNT>=vivs and HUCOUNT>=hivs)then
					NXTDOT0<=RDAT0;
					NXTDOT1<=RDAT1;
					NXTDOT2<=RDAT2;
					NXTDOTE<=RDATE;
					NXTDOTG<=(others=>GAPL);
					if(LOWRESb='1')then
						NXTDOTM<=(MONOFL0 and RDAT0) or (MONOFL1 and RDAT1) or (MONOFL2 and RDAT2);
					elsif(DAT1SEL='1')then
						NXTDOTM<=RDAT1;
					else
						NXTDOTM<=RDAT0;
					end if;
					RADR<=RADR+1;
				else
					NXTDOT0<=(others=>'0');
					NXTDOT1<=(others=>'0');
					NXTDOT2<=(others=>'0');
					NXTDOTE<=(others=>'0');
					NXTDOTG<=(others=>'0');
				end if;
			end if;
		 end if;
		end if;
	end process;
	
-- Display driver section
	process(clk,rstn)begin
		if(rstn='0')then
			BITOUT0<='0';
			BITOUT1<='0';
			BITOUT2<='0';
			BITOUTM<='0';
			BITOUTE<='0';
			BITOUTG<='0';
			CURDOT0<=(others=>'0');
			CURDOT1<=(others=>'0');
			CURDOT2<=(others=>'0');
			CURDOTM<=(others=>'0');
			CURDOTE<=(others=>'0');
			CURDOTG<=(others=>'0');
		elsif(clk' event and clk='1')then
		 if(HOLD='0' and ce='1')then
			if(UCOUNT=0)then
				BITOUT0<=NXTDOT0(7);
				BITOUT1<=NXTDOT1(7);
				BITOUT2<=NXTDOT2(7);
				BITOUTM<=NXTDOTM(7);
				BITOUTE<=NXTDOTE(7);
				BITOUTG<=NXTDOTG(7);
				CURDOT0<=NXTDOT0;
				CURDOT1<=NXTDOT1;
				CURDOT2<=NXTDOT2;
				CURDOTM<=NXTDOTM;
				CURDOTE<=NXTDOTE;
				CURDOTG<=NXTDOTG;
			else
				BITOUT0<=CURDOT0(6);
				BITOUT1<=CURDOT1(6);
				BITOUT2<=CURDOT2(6);
				BITOUTM<=CURDOTM(6);
				BITOUTE<=CURDOTE(6);
				BITOUTG<=CURDOTG(6);
				CURDOT0<=CURDOT0(6 downto 0) & '0';
				CURDOT1<=CURDOT1(6 downto 0) & '0';
				CURDOT2<=CURDOT2(6 downto 0) & '0';
				CURDOTM<=CURDOTM(6 downto 0) & '0';
				CURDOTE<=CURDOTE(6 downto 0) & '0';
				CURDOTG<=CURDOTG(6 downto 0) & '0';
			end if;
		 end if;
		end if;
	end process;

	REG<=LOWRESb & LINEEN & conv_std_logic_vector(BUFCNT,7) & GRAMRDb & GRAMADRb &
		conv_std_logic_vector(BUFSTATE,3);

end MAIN;
				
