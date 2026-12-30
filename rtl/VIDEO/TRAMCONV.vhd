LIBRARY	IEEE;
USE	IEEE.STD_LOGIC_1164.ALL;
USE IEEE.STD_LOGIC_ARITH.ALL;
USE	IEEE.STD_LOGIC_UNSIGNED.ALL;
use work.VIDEO_TIMING_pkg.all;

entity TRAMCONV is
generic(
	--V1S: channel 2 off for DUCLK* clocks of the display while the CRTC runs is a DMA
	--underrun: no text and no transfer until the next CRTC command. 4MHz 15kHz 200us,
	--others 400us (a real PC-8801FH: 4MHz 15kHz underruns from about half a row of
	--8257 off, 8MHz and 24kHz from about three quarters)
	DUCLK4		:integer	:=15179;
	DUCLK		:integer	:=30357;
	--24kHz, 15kHz: a set whose row (of lines of H+Z+4 characters) lasts less than its bytes
	--(characters + 2 + 2 * ATTRLEN, the characters without attributes) times these clocks is a DMA underrun from
	--the frame it is taken (where the defaults come from: VIDEO_TIMING_pkg)
	TBYTES4		:integer	:=TBYTES4D;
	TBYTES8		:integer	:=TBYTES8D;
	TBYTEH4		:integer	:=TBYTEH4D;
	TBYTEH8		:integer	:=TBYTEH8D;
	MS_ID		:integer	:=255	-- the memory area of PBUF and ATRK for the save and restore (255: none)
);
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
	
	V1S			:in std_logic	:='0';	-- 1:V1S mode
	VMODE		:in std_logic	:='1';	-- text row height (rclk) 1:16 rasters 0:20
	CPUMD		:in std_logic	:='0';	-- 0:4MHz 1:8MHz
	VT24		:in std_logic	:='0';	-- 1:24kHz or 15kHz timing (rclk)
	VT15		:in std_logic	:='0';	-- 1:15kHz timing (rclk)
	TSET		:in std_logic_vector(18 downto 0)	:=(others=>'0');	-- 24kHz, 15kHz: rows-1, height-1, first request line (rclk)
	SETH		:in std_logic_vector(6 downto 0)	:="1001110";	-- CRTC characters a row, less 2
	TLINE		:in std_logic_vector(6 downto 0)	:=(others=>'0');	-- 24kHz, 15kHz: characters a line of the set in TSET (H+Z+4), 0: a full line (rclk)
	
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
	

	TVRAM_ADR	:out std_logic_vector(TVAW-1 downto 0);
	TVRAM_WDAT	:out std_logic_vector(8 downto 0);	-- bit 8 of an attribute: over line
	TVRAM_WR	:out std_logic;
	
	VRET		:in std_logic;
	HRET		:in std_logic;
	DONE		:out std_logic;
	DMAREQ		:out std_logic_vector(1 downto 0);	-- counts where a FH starts the DMA of a text row (TDMAREGS)
	DMALEN		:out std_logic_vector(7 downto 0);	-- bytes in that row
	DMAROW		:out std_logic_vector(17 downto 0);	-- 24kHz, 15kHz: rclk clocks of a row (all ones in 31kHz)
	--TDMAREGS: where the next row transfer starts, bytes to TC, the autoload values, and
	--whether the rows can follow the 8257 (taken for row 0 of the next frame)
	DMNXA		:in std_logic_vector(15 downto 0)	:=(others=>'0');
	DMNXR		:in std_logic_vector(14 downto 0)	:=(others=>'0');
	DMRLA		:in std_logic_vector(15 downto 0)	:=(others=>'0');
	DMRLR		:in std_logic_vector(14 downto 0)	:=(others=>'0');
	DMOK		:in std_logic	:='0';
	DMWE		:in std_logic_vector(1 downto 0)	:="00";	-- CPU writes to 64h, 65h (TDMAREGS)
	DMCF		:in std_logic	:='0';	-- channel 2 can be followed (DMOK without the timing)
	DMPD		:in std_logic	:='0';	-- a row request has not started yet
	-- The row just moved took bytes DMSPM on from DMSPA (an address written while it moved, TDMAREGS):
	-- DMSPL toggles at the end of such a row
	DMSPL		:in std_logic	:='0';
	DMSPM		:in std_logic_vector(7 downto 0)	:=(others=>'0');
	DMSPX		:in std_logic	:='0';
	DMSPA		:in std_logic_vector(15 downto 0)	:=(others=>'0');
	DMRSA		:in std_logic_vector(15 downto 0)	:=(others=>'0');
	
	CPUCE		:in std_logic	:='0';	-- a CPU T
	CRTRST		:in std_logic	:='0';	-- toggles on each CRTC RESET command (CRTCREGS)
	CRTCON		:in std_logic	:='1';	-- the CRTC display is started
	DMAON		:in std_logic	:='1';	-- 8257 channel 2 is enabled
	CRTCMD		:in std_logic	:='0';	-- toggles on each CRTC RESET or START command (CRTCREGS)
	DU			:out std_logic;			-- DMA underrun (51h bit 3)
	clk			:in std_logic;
	ce			:in std_logic	:='1';	-- one step: 4 times in 15 rclk clocks (20.24MHz)
	rstn		:in std_logic;

	--Save and restore: while HOLD is '1' every register keeps its value, REG shows
	--them all but PBQ and DONE (nothing reads DONE), and DIRSet, given while HOLD is '1',
	--loads back what REG showed (DIR is not checked). The text RAM write in progress is in it too, so a load in the middle of a row writes the rest
	--of that row where and as the saved machine would.
	--All zero is a state it can hold: STATE is kept as its number (16, no state now, reads
	--as ST_IDLE), the heights from CHRLMIN24, HCHR, RBYTES, AOFF, brt, brg, capLN, pfHCHR
	--and FHCH xored with their first values, and BRQ, BUSREQi and MRAM_RDn_q inverted.
	--Bits that no name takes in REG<= below, and those of atrkv above 20, are 0 and load nothing.
	HOLD		:in std_logic	:='0';
	REG			:out std_logic_vector(1934 downto 0);
	DIRSet		:in std_logic	:='0';
	DIR			:in std_logic_vector(1934 downto 0)	:=(others=>'0');

	--The row buffers (PBUF, bytes 0-511) and the attributes at the row starts (ATRK, 7 bits,
	--512-575; the bytes above wrap onto ATRK), through a memory port while held: MS_REQ (a
	--level, until MS_ACK) asks for the byte MS_ADR(9 downto 0) of the area MS_ADR(23 downto 16),
	--or writes MS_WDAT there. The byte
	--is read one clock later, then MS_ACK is high for one clock with MS_RDAT (zero otherwise;
	--not to be used for a write), and the next request is taken once MS_REQ has gone low.
	--The read port of PBUF is borrowed while MS_REQ is high, that of ATRK for all of HOLD
	--(MS_REL is not used). PBQ is not saved: it is read again from PBRA on every clock on which
	--the port is not borrowed. So HOLD must stay one clock or more after the last MS_REQ and
	--after DIRSet, and ce must not be high on two clocks in a row.
	MS_REQ		:in std_logic	:='0';
	MS_WR		:in std_logic	:='0';
	MS_ADR		:in std_logic_vector(23 downto 0)	:=(others=>'0');
	MS_WDAT		:in std_logic_vector(15 downto 0)	:=(others=>'0');
	MS_RDAT		:out std_logic_vector(15 downto 0);
	MS_ACK		:out std_logic;
	MS_REL		:in std_logic	:='0'
);
end TRAMCONV;

architecture MAIN of TRAMCONV is
constant LINECHARS	:integer	:=80;
--Rows of the frame in 31kHz (and the rows processed at least, in all timings)
constant MAXLINES	:integer	:=25;
--The start of the row being read. Its text is read from byte CHARCNT of the row, its
--attributes from byte AOFF (from HCHR on).
signal	STXTADR	:std_logic_vector(15 downto 0);
signal	AOFF	:std_logic_vector(15 downto 0);
signal	SDSTADR	:std_logic_vector(TVAW-1 downto 0);
signal	CDSTADR	:std_logic_vector(TVAW-1 downto 0);
signal	ATRCNT	:integer range 0 to 32;	-- up to 32 attributes, and one past the last applied
signal	CURATR	:std_logic_vector(8 downto 0);
--The attribute at the end of the last row, without the over and under lines: a
--frame starts with it, as a real PC-8801FH does not reset the attribute at the
--start of a frame (Valis II demo). The CRTC RESET command sets it to white and clears the
--decoration (fhp15 RK).
signal	ATRCARRY	:std_logic_vector(8 downto 0);
signal	rCRTRST		:std_logic;
--A RESET came in this frame: rows ending before the next frame start leave ATRCARRY white.
signal	RSTP		:std_logic;
--A repeated row or a row without attributes writes FIXVAL and leaves CURATR.
signal	FIXATR		:std_logic;
signal	FIXVAL		:std_logic_vector(8 downto 0);
signal	NXTATR	:std_logic_vector(7 downto 0);
signal	CHARCNT	:integer range 0 to LINECHARS-1;
signal	LINECNT	:integer range 0 to ROWCAP;
type STATE_T is(ST_IDLE,ST_GETBUS,ST_RDTXT,ST_RDTXT1,ST_WRTXT,ST_RDATR,ST_RDATR1,ST_RDATR2,ST_RDATR3,ST_SETATR,ST_SETATR1,ST_SETATR2,ST_RELBUS,ST_WAITREL,ST_SKIPATR,ST_NOATTR,ST_BLANK,ST_BLANK1,ST_BLANK2,ST_NBR,ST_NBR1,ST_NBR2,ST_NBR3,ST_STPCK,ST_STPCK1,ST_BF,ST_BF1,ST_BFE,ST_BFA,ST_PR,ST_PR1);
signal	STATE	:STATE_T;
--signal	STATE	:integer range 0 to 12;
--	constant ST_IDLE	:integer	:=0;
--	constant ST_GETBUS	:integer	:=1;
--	constant ST_RDTXT	:integer	:=2;
--	constant ST_RDTXT1	:integer	:=3;
--	constant ST_WRTXT	:integer	:=4;
--	constant ST_RDATR	:integer	:=5;
--	constant ST_RDATR1	:integer	:=6;
--	constant ST_RDATR2	:integer	:=7;
--	constant ST_RDATR3	:integer	:=8;
--	constant ST_SETATR	:integer	:=9;
--	constant ST_SETATR1	:integer	:=10;
--	constant ST_SETATR2	:integer	:=11;
--	constant ST_RELBUS	:integer	:=12;
signal	lVRET,lHRET	:std_logic;
signal	rTVRMODE	:std_logic;
signal	rTMODE		:std_logic;
-- signal	rCOLOR		:std_logic;
signal	COL			:std_logic_vector(7 downto 0);
signal	RDDAT		:std_logic_vector(7 downto 0);
signal	RDADR		:std_logic_vector(15 downto 0);
signal	waitcount	:integer range 0 to 255;
signal	iATTRLEN	:integer range 0 to 31;
signal	LINEADD		:std_logic_vector(15 downto 0);
signal	LINESKIP	:std_logic;
signal	fATTR		:std_logic_vector(79 downto 0);
signal	LINES		:integer range 0 to ROWCAP;

--Bound the ST_GETBUS wait so BUSREQn cannot remain asserted indefinitely. Not applied
--to the MRAM_WAIT waits, where an SDRAM read is already outstanding and cannot be
--canceled. A line is 640 steps (31kHz), about 815 steps (24kHz) or about 1266 steps (15kHz).
constant STUCKMAX	:integer	:=511;
signal	stuckcnt	:integer range 0 to STUCKMAX;	-- also counts in ST_WAITREL; 0 on entry to both

--After a release, BUSACKn must stay high this many steps before the next request
--(about four cycles of the 4MHz CPU clock).
constant RELQUIET	:integer	:=20;

--V1S: each text row is requested one row before it is drawn and is moved
--byte by byte (BFW below). The settings are taken once per frame, at CAPLINE.
--Rows processed in this frame: MAXLINES, or the rows of a 24kHz or 15kHz set with more
--(a set of up to MAXLINES rows goes through the same steps as before)
signal	LEND		:integer range MAXLINES to ROWCAP;
signal	BLANKEND	:integer range 0 to LINECHARS*2*ROWCAP-1;
signal	pVRET,pHRET	:std_logic;
signal	RASTER		:integer range 0 to VWMAX-1;
signal	BNDPEND		:std_logic;
signal	CAPD		:std_logic;
signal	BLANKD		:std_logic;
signal	BLANKR		:std_logic;	-- clearing has started in this frame
signal	capV1S		:std_logic;
signal	capTEXTEN	:std_logic;
signal	capCPUMD	:std_logic;
signal	capROWS		:integer range 0 to ROWCAP;
signal	capCHRL		:integer range CHRLMIN24 to CHRLMAX24;
signal	REQ			:integer range 0 to ROWCAP;	-- rows requested so far in this frame
signal	REQLINE		:integer range 0 to VWMAX+CHRLMAX24;	-- raster of the next request
signal	VMODEs		:std_logic;
signal	VT24s		:std_logic;
signal	VT15s		:std_logic;
--24kHz, 15kHz in V1S: like a real FH, the CPU is not stopped in the retrace (but for the end of a late read-ahead).
--One row after the last row (XREQ), row 0 of the next frame is read ahead with
--the bus taken for its bytes, so a CPU write to row 0 after that shows a frame later, as on a FH.
--After the retrace, row 0 is then skipped. With one row on the screen, or when
--the read-ahead did not end before CAPLINE in the retrace, or the screen settings changed,
--row 0 is read in the retrace in one go, and XREQ takes the bus for the bytes alone.
signal	XREQ		:std_logic;	-- the request one row after the last row is due
signal	HOLDONLY	:std_logic;	-- the bytes are moved for their time only
signal	NOHOLD		:std_logic;	-- this row is not moved byte by byte (row 0 in the retrace, or shown from the row buffers)
signal	PFROW		:std_logic;	-- this row is the read-ahead of row 0
signal	PFOK		:std_logic;	-- the read-ahead ended before CAPLINE
signal	PFHOLD		:std_logic;	-- the frame start was held back: row 0 can be skipped
signal	PFRST		:std_logic;	-- the held-back frame start must be done after all
signal	PFDIRTY		:std_logic;	-- a format setting changed during the read-ahead
signal	pfROWS		:integer range 0 to ROWCAP;
signal	pfCHRL		:integer range CHRLMIN24 to CHRLMAX24;
signal	pfTEXTEN,pfVT24,pfVT15	:std_logic;
signal	pfSMODE,pfSPCHR,pfCOLOR,pfATTRCOLOR	:std_logic;
signal	pfATTRLEN	:std_logic_vector(4 downto 0);
signal	pfHCHR		:integer range 2 to 80;
signal	hTADR		:std_logic_vector(15 downto 0);	-- frame start values held at VRET
signal	hTVRMODE,hTMODE	:std_logic;
--TSET, taken when TSr2 and TSr3 agree. Until then (a few clocks after reset, before
--any CAPLINE), the 24kHz 25-line set.
constant TSDEF	:std_logic_vector(18 downto 0)	:=conv_std_logic_vector(ROWSDEF24-1,6) & conv_std_logic_vector(CHRLDEF24-1,5) & conv_std_logic_vector(VRETDEF24-CHRLDEF24,8);
signal	TSr,TSr2,TSr3,TSok	:std_logic_vector(18 downto 0);
signal	TLr,TLr2,TLr3,TLok	:std_logic_vector(6 downto 0);
signal	lnclk		:integer range 0 to 8191;	-- rclk clocks of a line of the set in TSET
signal	capLN		:integer range 0 to 8191;	-- that, taken with the set
--V1S: the 8257 moves a row byte by byte (characters + 2 x attributes), 7 of its 4MHz clocks or more from one request
--to the next, as measured on a MA2. The CPU stops for 6 T a byte at 4MHz, 10 or 11 T at 8MHz (to the 8257's clock),
--and one bus cycle or more of it goes between two bytes. The bytes go to a row buffer (ST_BF) and the row is made
--from there (BFD).
constant BFST24		:integer	:=155;	-- steps before the first byte, which comes about 22 characters after the row request; 31kHz too
constant BFST15		:integer	:=240;	-- the same in 15kHz timing
signal	BFW			:std_logic;	-- this row is moved byte by byte
signal	BFGO		:std_logic;	-- bytes are left
signal	BFD			:std_logic;	-- the row is in the row buffer
signal	BFGT,lBFGT	:std_logic;	-- turns over when the bus is there for a byte
signal	BFDN		:std_logic;	-- turns over when that byte has been read
--When the bytes nearly fill the time of a row, the next row is due while this one is still made from its row
--buffer: its first bytes then go to the other one meanwhile (ST_PR), and the row goes on from there (ST_BF)
signal	PRX			:std_logic;	-- the next row is being moved
signal	PRN,PRZ,PRX0	:std_logic;	-- the next row can be moved: a row of this frame, row 0 of the next frame (PRX0: what both need)
signal	PRC			:integer range 0 to 31;	-- its bytes so far
signal	PRF			:std_logic;	-- FOLL at the first one
type PRST_T is(PR_TXT,PR_ATR,PR_SET);
signal	PRS			:PRST_T;	-- where to go on after a byte
signal	PRL			:std_logic;	-- the last row request came while a row was moved or made
signal	prw			:integer range 0 to 255;	-- steps from a row request to its first byte
signal	PRLP,PRNO	:std_logic;	-- the last attribute pair of the row stops the rows after it
signal	BRQ			:std_logic;	-- request for a byte, low
signal	brst		:integer range 0 to 2;	-- 0 no byte, 1 requested, 2 being read
signal	brt,brk		:integer range 0 to 15;	-- CPU T since the request, and since the CPU stopped
signal	brg			:integer range 0 to 3;	-- CPU T since the bus went back: 3 T at 4MHz, 4 at 8MHz to the next request
signal	brp			:std_logic;	-- 8MHz: the 8257's clock
signal	BUSREQi		:std_logic;	-- request for a row read in one go (a row that is not BFW), low
signal	rqc			:integer range 0 to 2;	-- CPU T since that request
--Bytes a row, a step or more behind SETH and ATTRLEN
--(they change only with a CRTC set)
signal	SETHs		:std_logic_vector(6 downto 0);
signal	ATTRLENs	:std_logic_vector(4 downto 0);
signal	SPCHRs		:std_logic;
signal	HCHR		:integer range 2 to 80	:=80;		-- characters a row (CRTC)
signal	ABASE		:std_logic_vector(15 downto 0);	-- the first attribute byte of a row
signal	RBYTES		:integer range 0 to 255	:=120;	-- bytes a row
signal	SINCEBND	:integer range 0 to 3;
signal	BLKADR		:integer range 0 to LINECHARS*2*ROWCAP;
--A FH moves row k while row k-1 is shown and row 0 of the next frame while the last
--row is shown. After the text DMA or the CRTC stops, it moves no row until the
--place for row 0 of the next frame.
signal	DMAT		:std_logic_vector(1 downto 0);
signal	DMAN		:std_logic_vector(7 downto 0);
signal	DMAX		:std_logic;	-- the place for row 0 of the next frame has passed
signal	DMXF		:std_logic;	-- row 0 of the next frame was moved
signal	DMA0		:std_logic;	-- row 0 of this frame was moved in the last frame
--A FH draws the rows in the order the 8257 moves them (vramtest K, fhp2, fhp3). Taken when
--row 0 of the next frame is moved: where it starts, the bytes to TC, the autoload values.
--The rows follow it when they have attributes, 1 to 32 (82 to 144 bytes, measured on a FH: fhp3, fhp12 N1 to N9,
--fhp15 W1 and X1), not without attributes (SPCHR) (LFOL).
signal	F0A,F0B		:std_logic_vector(15 downto 0);
--Byte counts to TC stop at RMAX: a frame moves at most ROWCAP+1 rows before they are taken again,
--and a count above ROWCAP*144+255 reads the same as any other there.
constant RMAX		:integer	:=ROWCAP*144+255;
signal	F0R,F0C		:integer range 0 to RMAX;
signal	F0OK		:std_logic;
signal	FSA,FSX		:std_logic_vector(15 downto 0);	-- start of row 0 for this frame
--This frame follows the 8257: bytes from STXTADR to TC, and where the 8257 goes on from there
signal	FOL			:std_logic;
signal	RREM		:integer range 0 to RMAX;
signal	RLA			:std_logic_vector(15 downto 0);
signal	RLR			:integer range 0 to RMAX;
signal	RDAT1		:std_logic;	-- the row after this one is a row of the screen
signal	FOLL		:std_logic;	-- FOL, and this row can be followed (LFOL)
signal	LFOL		:std_logic;	-- the rows have attributes (1 to 32: fhp15 W1/X1 follow the 8257 too)
signal	FATL		:std_logic_vector(4 downto 0);	-- the attribute count when row 0 was taken (a change stops following)
signal	FHCH		:integer range 2 to 80;			-- and the characters a row (so does a change of it)
--A FH draws from the new address the rows the 8257 has not moved when 64h or 65h is written
--(fhp3 Q4), and draws a frame after a CRTC or DMA restart black but its last row (Q6).
signal	EPOCH		:std_logic_vector(1 downto 0);	-- counts the moves of row 0
signal	REPOCH		:std_logic_vector(1 downto 0);	-- EPOCH of the frame being read
signal	DNX			:integer range 0 to ROWCAP+2;	-- the next row the 8257 moves
signal	lDMWE		:std_logic_vector(1 downto 0);
signal	lDMSPL		:std_logic;	-- DMSPL as last taken with a change of DMWE
--Rows from RRK on are read from RRA. QLP: the last row of a restart frame is read
--from row 0 of the next frame (F0A), RRLA while it is read.
signal	RRP,RRLA,QLP	:std_logic;
signal	QLE			:std_logic_vector(1 downto 0);
--Row 0 waiting to be moved when 64h, 65h is written: its own mark, as more writes before
--the frame starts mark row 1 on (RSA..RSC like RRA..RRC)
signal	RSP			:std_logic;
signal	RSE			:std_logic_vector(1 downto 0);
signal	RSA,RSB		:std_logic_vector(15 downto 0);
signal	RSR,RSC		:integer range 0 to RMAX;
signal	RRE			:std_logic_vector(1 downto 0);
signal	RRK			:integer range 0 to ROWCAP+2;
signal	RRA,RRB		:std_logic_vector(15 downto 0);
signal	RRR,RRC		:integer range 0 to RMAX;
signal	BLKR		:std_logic;	-- this row is drawn blank (the 8257 did not move it)
--A FH switches the address in the middle of a row when 64h is written while it moves (fhp5): row SPK
--(of frame SPE) starts at SPRA and takes bytes SPMr on from SPAr (SPP, a mark of its own, as later writes
--mark the rows after it). While SPLON, the row being read takes bytes SPLMa on from SPLAa (ra, nxs).
signal	SPP,SPLON	:std_logic;
signal	SPK			:integer range 0 to ROWCAP+2;
signal	SPE			:std_logic_vector(1 downto 0);
signal	SPRA,SPRB	:std_logic_vector(15 downto 0);
signal	SPRR,SPRC	:integer range 0 to RMAX;
signal	SPXR		:integer range 0 to 32768;	-- DMRLR when the run from DMSPA ran out again in the row, else 0
signal	SPMr,SPLMa	:std_logic_vector(7 downto 0);
signal	SPAr,SPLAa	:std_logic_vector(15 downto 0);
signal	SPOK		:std_logic;	-- a write seen now made the row just moved change over in its middle
--A write that leaves channel 3 shorter than a row only for a moment (65h written in the retrace: with
--autoload its low byte goes to channel 3 before 66h, 67h are written, fhp9): stop following only if no
--write that can be followed comes before the next row request (PDR, PDQ: the request as last seen)
signal	PDR			:std_logic;
signal	PDQ			:std_logic_vector(1 downto 0);
signal	EVK			:integer range 0 to ROWCAP+2;	-- the row a write to 64h, 65h now takes effect from
signal	EVOK		:std_logic;	-- such a write is seen now, and the rows can follow it
--A FH moves no more rows in the frame after a row whose last attribute pair has a column with
--bits 6..4 = 110 and an odd value, up to the row it moves for the next frame (that row comes from where
--the 8257 stopped), and shows the rows after it black, or with bit 1 of the value clear the two rows before
--them in turn (SRPT; fhp9 to fhp16, V2 and V1S). STP: row STK is
--such a row. V2, PKQ: row 0 of the next frame was just moved, its last pair is still to be read (PKM, PKP:
--being read, PKP while its column is read); V1S reads it with the read-ahead of row 0 or at the frame start.
signal	STP,PKQ,PKM,PKP	:std_logic;
--What the peek borrows to read through the follow path (FOLL with PKM), given back when it ends (PKS, PKR,
--PKL: STXTADR, RREM, RLA)
signal	PKS,PKL		:std_logic_vector(15 downto 0);
signal	PKR			:integer range 0 to RMAX;
signal	STK			:integer range 0 to ROWCAP-1;
signal	STEL		:std_logic;	-- the row being read can stop the rows after it (row STRI)
signal	STRI		:integer range 0 to ROWCAP-1;
signal	STPR		:std_logic;	-- the row starting now is after a stop: drawn black, not moved
signal	SBLK		:std_logic;	-- this row is such a row: no attributes, and in V1S no bus
--The value of that last pair with bit 1 clear (SRPT): a FH shows the rows after it from its two row buffers,
--the two rows before them in turn, not black (fhp13: 01h, 05h, 09h, 11h, 21h, 41h, 81h, 31h; black with
--03h, 4Fh, FFh), drawn again with the attributes they end with (fhp14). The bytes of the rows moved are kept as a
--FH keeps them: PBUF holds the two row buffers, PSL selects the one the row being read writes (the other keeps
--the row before it). Such a row (RPTR) is read from there, without the bus.
signal	SRPT,RPTR	:std_logic;
type PBUF_T is array(0 to 511) of std_logic_vector(7 downto 0);
signal	PBUF		:PBUF_T;
signal	PSL			:std_logic;
--PSL at the start of each row, for a row read again (it writes the same buffer as before; V2, which reads
--rows ahead and so reads them again)
signal	PSLK		:std_logic_vector(0 to ROWCAP);
signal	PBWE		:std_logic;
signal	PBWA,PBRA	:std_logic_vector(8 downto 0);
signal	PBWD,PBQ	:std_logic_vector(7 downto 0);
signal	ms_st		:integer range 0 to 2 := 0;		-- the memory port: 0 idle, 1 the byte read, 2 waiting for MS_REQ to fall
signal	ms_ack_r	:std_logic := '0';
signal	ms_rdat_r	:std_logic_vector(15 downto 0) := (others=>'0');
signal	ms_sel		:std_logic;
signal	pb_lend		:std_logic;						-- the read port lent to the memory port
signal	pb_we		:std_logic;
signal	pb_wa,pb_ra	:std_logic_vector(8 downto 0);
signal	pb_wd		:std_logic_vector(7 downto 0);
signal	PKA			:std_logic_vector(11 downto 0);	-- (the read of row 0 leaves RDADR as it is)
--The attribute at the start of each row, without the over and under lines (CURATR has
--them clear between rows): bits 7 and 5..0
type ATRK_T is array(0 to ROWCAP-1) of std_logic_vector(6 downto 0);
signal	ATRK		:ATRK_T;	-- in MLAB: written after the row starts (ATW*), read without a register
attribute ramstyle :string;
attribute ramstyle of ATRK :signal is "MLAB, no_rw_check";
signal	ATRK0		:std_logic_vector(6 downto 0);	-- row 0 of it, for the last row of a restart frame (QLP)
signal	ATWE		:std_logic:='0';	-- not reset: a write taken just before a reset still goes in, as with registers
signal	ATWA		:integer range 0 to ROWCAP-1;
signal	ATWD		:std_logic_vector(6 downto 0);
signal	ATRS		:integer range 0 to ROWCAP-1;	-- the row read again (irk in the process)
signal	at_ra		:integer range 0 to ROWCAP-1;	-- ATRS, or the row the memory port asks while held
signal	at_we		:std_logic;
signal	at_wa		:integer range 0 to ROWCAP-1;
signal	at_wd,at_rd	:std_logic_vector(6 downto 0);
signal	ATRQ		:std_logic_vector(6 downto 0);	-- ATRK at ATRS, with a write still pending
signal	RDOFS		:std_logic_vector(15 downto 0);	-- the byte of the row read now (text or attribute)
signal	RDA			:std_logic_vector(15 downto 0);	-- its address
--The address of byte o of a row that starts at s: past TC (rm bytes on) it comes from where the
--8257 reloads (rla), and in a row that changes over to another address at byte sm, from sa
function ra(s,o :std_logic_vector(15 downto 0); rm :integer; rla :std_logic_vector(15 downto 0); fol :std_logic;
	spl :std_logic; sm :std_logic_vector(7 downto 0); sa :std_logic_vector(15 downto 0)) return std_logic_vector is
variable b,d	:std_logic_vector(15 downto 0);	-- the start of the run and the offset in it: one adder
begin
	if(spl='1' and o>=(x"00" & sm))then
		--(the run from sa may run out again in the row: from byte rm on, the bytes come from rla)
		if(fol='1' and conv_integer(o)>=rm)then
			b:=rla; d:=o-conv_std_logic_vector(rm,16);
		else
			b:=sa; d:=o-(x"00" & sm);
		end if;
	elsif(fol='1' and conv_integer(o)>=rm)then
		b:=rla; d:=o-conv_std_logic_vector(rm,16);
	else
		b:=s; d:=o;
	end if;
	return b+d;
end function;
--The start of the next row, and the bytes from there to TC
function nxa(s,l :std_logic_vector(15 downto 0); rm :integer; rla :std_logic_vector(15 downto 0); fol :std_logic) return std_logic_vector is
begin
	if(fol='1' and rm<=conv_integer(l))then
		return rla+l-conv_std_logic_vector(rm,16);
	else
		return s+l;
	end if;
end function;
function nxs(s,l :std_logic_vector(15 downto 0); rm :integer; rla :std_logic_vector(15 downto 0); fol :std_logic;
	spl :std_logic; sm :std_logic_vector(7 downto 0); sa :std_logic_vector(15 downto 0)) return std_logic_vector is
begin
	if(spl='1' and not (fol='1' and rm<=conv_integer(l)))then
		return sa+l-(x"00" & sm);
	else
		return nxa(s,l,rm,rla,fol);
	end if;
end function;
function nxr(l :std_logic_vector(15 downto 0); rm,rlr :integer; fol :std_logic) return integer is
begin
	if(fol='1' and rm<=conv_integer(l))then
		return rlr-conv_integer(l)+rm;
	elsif(fol='1')then
		return rm-conv_integer(l);
	else
		return rm;
	end if;
end function;
function sat(x :integer) return integer is
begin
	if(x>RMAX)then
		return RMAX;
	elsif(x<0)then
		return 0;
	else
		return x;
	end if;
end function;

--The inputs are taken one step before the FSM uses them. They were the
--synchronizers when TRAMCONV ran on clk21m; the FSM's step counts include them,
--so they stay now that it runs on rclk.
signal	MRAM_WAITr	:std_logic;
signal	BUSACKnr	:std_logic;
signal	VRETr,HRETr	:std_logic;
signal	TEXTENr		:std_logic;
--The text DMA as the rows follow it: TEXTEN, but in V1S the CRTC and no underrun
--(channel 2 off for a moment only delays the rows)
signal	TXE			:std_logic;
--TXE without the underrun: the rows of a frame are taken with it (rows in an underrun are blank)
signal	TXC			:std_logic;
signal	DMAONr		:std_logic;
signal	V1SN		:std_logic;	-- V1S from the start of the frame: the channel 2 wait, the blank rows and the underrun
signal	TXCu,TXEu	:std_logic;	-- TXC and TXE in V1S, else TEXTENr as before
signal	DUH,DUH2	:std_logic;	-- an underrun held over two ce (the stop runs twice even if a command clears it first)
signal	DUL			:std_logic;
--24kHz, 15kHz: an underrun of a set whose rows are too short for their bytes (all modes)
constant LINECLK24	:integer	:=3057;	-- rclk clocks of a line (848 dots of 400/19MHz)
constant LINECLK15	:integer	:=4749;	-- (896 dots of 315/22MHz)
--clocks of a character, 8 bits of fraction (LINECLK*256/HUWIDTH, rounded)
constant LNCPC24	:integer	:=(LINECLK24*256+HUWIDTH24/2)/HUWIDTH24;
constant LNCPC15	:integer	:=(LINECLK15*256+HUWIDTH15/2)/HUWIDTH15;
signal	DUT,DUTH,DUTH2	:std_logic;
signal	DUTQ,lDUTQ	:std_logic;	-- a set is taken (one step at CAPLINE)
signal	DUTX		:std_logic;	-- the set taken is too short for its bytes
signal	DUTLN		:integer range 0 to 8191;
signal	DUTBY		:integer range 0 to 255;
signal	DUTTB		:integer range 0 to 255;
signal	DUSKIP		:std_logic;	-- a command in the retrace before CAPLINE: the next set taken is not judged
signal	lCMDT		:std_logic;
signal	lVRETT,INRET	:std_logic;	-- in the retrace, before the set is taken
signal	DUTM,lDUTM	:std_logic_vector(3 downto 0);
signal	ducnt		:integer range 0 to DUCLK;
signal	dulim		:integer range 0 to DUCLK;
signal	lCMD		:std_logic;
--TXTLINES, taken when TXLr2 and TXLr3 agree.
signal	TXLr,TXLr2,TXLr3	:std_logic_vector(5 downto 0);
--VMODE and VT24, two steps late as before.
signal	VMODEs1,VT24s1,VT15s1	:std_logic;
signal	MRAM_RDn_q,BUS_USE_q,TVRAM_WR_q	:std_logic;
signal	TVRAM_ADR_q	:std_logic_vector(TVAW-1 downto 0);
--as vectors, for REG
signal	ssv_ATRCNT	:std_logic_vector(5 downto 0);
signal	ssv_LINECNT	:std_logic_vector(6 downto 0);
signal	ssv_RASTER	:std_logic_vector(10 downto 0);
signal	ssv_capROWS	:std_logic_vector(6 downto 0);
signal	ssv_REQ	:std_logic_vector(6 downto 0);
signal	ssv_REQLINE	:std_logic_vector(10 downto 0);
signal	ssv_pfROWS	:std_logic_vector(6 downto 0);
signal	ssv_BLKADR	:std_logic_vector(13 downto 0);
signal	ssv_F0R	:std_logic_vector(13 downto 0);
signal	ssv_F0C	:std_logic_vector(13 downto 0);
signal	ssv_RREM	:std_logic_vector(13 downto 0);
signal	ssv_RLR	:std_logic_vector(13 downto 0);
signal	ssv_RSR	:std_logic_vector(13 downto 0);
signal	ssv_RSC	:std_logic_vector(13 downto 0);
signal	ssv_RRR	:std_logic_vector(13 downto 0);
signal	ssv_RRC	:std_logic_vector(13 downto 0);
signal	ssv_SPRR	:std_logic_vector(13 downto 0);
signal	ssv_SPRC	:std_logic_vector(13 downto 0);
signal	ssv_DNX	:std_logic_vector(6 downto 0);
signal	ssv_RRK	:std_logic_vector(6 downto 0);
signal	ssv_SPK	:std_logic_vector(6 downto 0);
signal	ssv_STK	:std_logic_vector(5 downto 0);
signal	ssv_PKR	:std_logic_vector(13 downto 0);
signal	ssv_ducnt	:std_logic_vector(14 downto 0);
signal	ssv_waitcount	:std_logic_vector(7 downto 0);
signal	prsv	:std_logic_vector(1 downto 0);	-- PRS as its number
signal	pslkv	:std_logic_vector(ROWCAP downto 0);
signal	TVRAM_WDAT_q	:std_logic_vector(8 downto 0);
signal	stv			:std_logic_vector(4 downto 0);	-- STATE as its number, for REG
signal	atrkv		:std_logic_vector(ROWCAP*7-1 downto 0);	-- ATRK0 and the pending write of ATRK, for REG (ATRK itself goes through the memory port)

begin

	RDDAT<=PBQ when RPTR='1' or (BFD='1' and STATE/=ST_PR1) else MRAM_DAT when rTMODE='1' else TRAM_DAT;
	--the two row buffers (a block RAM: 2 x 256 bytes, for rows up to 80 + 2 x 32 = 144 bytes)
	--While held the rows write nothing (PBWE keeps its value: the first clock after HOLD writes what the
	--held one would have) and the read port is lent to the memory port while MS_REQ asks this area.
	--(The RAM sees only its address, data and write enable chosen here, so it stays a block RAM.)
	ms_sel<='1' when MS_ID<255 and conv_integer(MS_ADR(23 downto 16))=MS_ID else '0';
	pb_lend<=HOLD and MS_REQ and ms_sel;
	pb_wa<=MS_ADR(8 downto 0) when HOLD='1' else PBWA;
	pb_wd<=MS_WDAT(7 downto 0) when HOLD='1' else PBWD;
	pb_we<=(pb_lend and MS_WR and not MS_ADR(9)) when HOLD='1' and ms_st=0 else
			'0' when HOLD='1' else
			PBWE;
	pb_ra<=MS_ADR(8 downto 0) when pb_lend='1' else PBRA;
	process(clk)begin
		if(clk' event and clk='1')then
			if(pb_we='1')then
				PBUF(conv_integer(pb_wa))<=pb_wd;
			end if;
			PBQ<=PBUF(conv_integer(pb_ra));
		end if;
	end process;
	--the memory port: a request taken (the byte read on the next clock), MS_ACK with it, then MS_REQ falls
	process(clk)begin
		if(clk' event and clk='1')then
			ms_ack_r<='0';
			ms_rdat_r<=(others=>'0');
			if(HOLD='1')then
				case ms_st is
					when 0 =>
						if(pb_lend='1')then
							ms_st<=1;
						end if;
					when 1 =>
						if(MS_ADR(9)='0')then
							ms_rdat_r(7 downto 0)<=PBQ;
						else
							ms_rdat_r(6 downto 0)<=at_rd;
						end if;
						ms_ack_r<='1';
						ms_st<=2;
					when others =>
						if(MS_REQ='0')then
							ms_st<=0;
						end if;
				end case;
			else
				ms_st<=0;
			end if;
		end if;
	end process;
	MS_RDAT<=ms_rdat_r;
	MS_ACK<=ms_ack_r;
	--the attribute at the start of each row (an MLAB: written from the clock after the row starts
	--to the next ce, read without a register; a read of the row still being written takes the pending value).
	--While held both its ports are lent to the memory port (a pending write, ATWE, is in REG and is done
	--on the first clock after the hold)
	at_we<=(pb_lend and MS_WR and MS_ADR(9)) when HOLD='1' and ms_st=0 else
			'0' when HOLD='1' else
			ATWE;
	at_wa<=conv_integer(MS_ADR(5 downto 0)) when HOLD='1' else ATWA;
	at_wd<=MS_WDAT(6 downto 0) when HOLD='1' else ATWD;
	at_ra<=conv_integer(MS_ADR(5 downto 0)) when HOLD='1' else ATRS;
	process(clk)begin
		if(clk' event and clk='1')then
			if(at_we='1')then
				ATRK(at_wa)<=at_wd;
			end if;
		end if;
	end process;
	ATRS<=SPK when SPP='1' and SPE=REPOCH and SPK<LINECNT and FOL='1' else RRK when RRK<LEND else 0;
	at_rd<=ATRK(at_ra);
	ATRQ<=ATWD when ATWE='1' and ATWA=ATRS else at_rd;
	TRAM_ADR<=PKA when PKM='1' else RDADR(11 downto 0);
	STRI<=0 when PFROW='1' or LINECNT=0 else LINECNT-1;
	STEL<='1' when BLKR='0' and LINESKIP='0' and RRLA='0' and RPTR='0' and EPOCH=REPOCH
		and ((capV1S='0' and LINECNT>=2) or (capV1S='1' and (PFROW='1' or LINECNT>=1))) else '0';
	STPR<='1' when STP='1' and STK<LINECNT and EPOCH=REPOCH and RRLA='0' else '0';
	MRAM_ADR<=RDADR;
	iATTRLEN<=conv_integer(ATTRLEN);
	--A row is HCHR characters, then its attributes (a FH: the CRTC takes H+2A bytes a row)
	LINEADD<=conv_std_logic_vector(RBYTES,16);
	ABASE<=conv_std_logic_vector(HCHR,16);
	--31kHz keeps 5 bits of the rows set in the CRTC, as before
	LINES<=conv_integer(TXTLINES) when VT24s='1' else conv_integer(TXTLINES(4 downto 0));
	LEND<=capROWS when capROWS>MAXLINES else MAXLINES;
	BLANKEND<=LINECHARS*2*LEND-1;

	MRAM_RDn<=MRAM_RDn_q;
	BUS_USE<=BUS_USE_q;
	TVRAM_ADR<=TVRAM_ADR_q;
	TVRAM_WDAT<=TVRAM_WDAT_q;
	TVRAM_WR<=TVRAM_WR_q;
	stv<=
			"00001" when STATE=ST_GETBUS else
			"00010" when STATE=ST_RDTXT else
			"00011" when STATE=ST_RDTXT1 else
			"00100" when STATE=ST_WRTXT else
			"00101" when STATE=ST_RDATR else
			"00110" when STATE=ST_RDATR1 else
			"00111" when STATE=ST_RDATR2 else
			"01000" when STATE=ST_RDATR3 else
			"01001" when STATE=ST_SETATR else
			"01010" when STATE=ST_SETATR1 else
			"01011" when STATE=ST_SETATR2 else
			"01100" when STATE=ST_RELBUS else
			"01101" when STATE=ST_WAITREL else
			"01110" when STATE=ST_SKIPATR else
			"01111" when STATE=ST_NOATTR else
			"10001" when STATE=ST_BLANK else
			"10010" when STATE=ST_BLANK1 else
			"10011" when STATE=ST_BLANK2 else
			"10100" when STATE=ST_NBR else
			"10101" when STATE=ST_NBR1 else
			"10110" when STATE=ST_NBR2 else
			"10111" when STATE=ST_NBR3 else
			"11000" when STATE=ST_STPCK else
			"11001" when STATE=ST_STPCK1 else
			"11010" when STATE=ST_BF else
			"11011" when STATE=ST_BF1 else
			"11100" when STATE=ST_BFE else
			"11101" when STATE=ST_BFA else
			"11110" when STATE=ST_PR else
			"11111" when STATE=ST_PR1 else
			"00000";
	ssv_ATRCNT<=conv_std_logic_vector(ATRCNT,6);
	ssv_LINECNT<=conv_std_logic_vector(LINECNT,7);
	ssv_RASTER<=conv_std_logic_vector(RASTER,11);
	ssv_capROWS<=conv_std_logic_vector(capROWS,7);
	ssv_REQ<=conv_std_logic_vector(REQ,7);
	ssv_REQLINE<=conv_std_logic_vector(REQLINE,11);
	ssv_pfROWS<=conv_std_logic_vector(pfROWS,7);
	ssv_BLKADR<=conv_std_logic_vector(BLKADR,14);
	ssv_F0R<=conv_std_logic_vector(F0R,14);
	ssv_F0C<=conv_std_logic_vector(F0C,14);
	ssv_RREM<=conv_std_logic_vector(RREM,14);
	ssv_RLR<=conv_std_logic_vector(RLR,14);
	ssv_RSR<=conv_std_logic_vector(RSR,14);
	ssv_RSC<=conv_std_logic_vector(RSC,14);
	ssv_RRR<=conv_std_logic_vector(RRR,14);
	ssv_RRC<=conv_std_logic_vector(RRC,14);
	ssv_SPRR<=conv_std_logic_vector(SPRR,14);
	ssv_SPRC<=conv_std_logic_vector(SPRC,14);
	ssv_DNX<=conv_std_logic_vector(DNX,7);
	ssv_RRK<=conv_std_logic_vector(RRK,7);
	ssv_SPK<=conv_std_logic_vector(SPK,7);
	ssv_STK<=conv_std_logic_vector(STK,6);
	ssv_PKR<=conv_std_logic_vector(PKR,14);
	ssv_ducnt<=conv_std_logic_vector(ducnt,15);
	ssv_waitcount<=conv_std_logic_vector(waitcount,8);
	prsv<="01" when PRS=PR_ATR else "10" when PRS=PR_SET else "00";
	process(PSLK)begin
		for i in 0 to ROWCAP loop
			pslkv(i)<=PSLK(i);
		end loop;
	end process;
	assert DUCLK<=32767 report "TRAMCONV: REG holds the underrun count in 15 bits" severity failure;
	atrkv<=(ROWCAP*7-1 downto 21=>'0') & ATWE & conv_std_logic_vector(ATWA,6) & ATWD & ATRK0;
	REG<=
		(conv_std_logic_vector(capLN,13) xor conv_std_logic_vector(LINECLK24,13)) & "00000000000000" & TLok & (conv_std_logic_vector(FHCH,7) xor "1010000") & (conv_std_logic_vector(pfHCHR,7) xor "1010000") & TLr3 & TLr2 & TLr & conv_std_logic_vector(lnclk,13) & x"0000000" & (conv_std_logic_vector(RBYTES,8) xor x"78") & (conv_std_logic_vector(HCHR,7) xor "1010000") & SPCHRs & ATTRLENs & SETHs &
		"00000000" & lCMD & ssv_ducnt & DUH2 & DUH & DUL & lDUTM & INRET & lVRETT & lCMDT & lDUTQ & DUSKIP & DUTH2 & DUTH & DUT &
		PBWD & PBRA & PBWA & PBWE & pslkv & PSL & RPTR & SRPT & SBLK & PKA & PKP & ssv_PKR & PKL & PKS & PKM & PKQ &
		ssv_STK & STP & PDQ & PDR & FATL & DUTQ & DMAONr & TXC & TXE & atrkv(447 downto 175) & CDSTADR(13 downto 12) &
		SDSTADR(13 downto 12) & TVRAM_ADR_q(13 downto 12) & ssv_SPK(6 downto 5) & ssv_RRK(6 downto 5) &
		ssv_DNX(6 downto 5) & ssv_SPRC(13 downto 12) & ssv_SPRR(13 downto 12) & ssv_RRC(13 downto 12) &
		ssv_RRR(13 downto 12) & ssv_RSC(13 downto 12) & ssv_RSR(13 downto 12) & ssv_RLR(13 downto 12) &
		ssv_RREM(13 downto 12) & ssv_F0C(13 downto 12) & ssv_F0R(13 downto 12) & ssv_BLKADR(13 downto 12) &
		ssv_pfROWS(6 downto 5) & ssv_REQLINE(10 downto 10) & ssv_REQ(6 downto 5) & ssv_capROWS(6 downto 5) &
		TSok(18 downto 18) & TSr3(18 downto 18) & TSr2(18 downto 18) & TSr(18 downto 18) & ssv_RASTER(10 downto 10) &
		ssv_LINECNT(6 downto 5) & ssv_ATRCNT(5 downto 5) &
		CDSTADR(11 downto 0) & SDSTADR(11 downto 0) & FIXATR & FIXVAL & BLKR & TVRAM_WR_q & TVRAM_WDAT_q & TVRAM_ADR_q(11 downto 0) &
		lDMWE & lDMSPL & conv_std_logic_vector(SPRR,12) & conv_std_logic_vector(SPRC,12) & SPRB & SPRA & SPP & SPMr &
		SPLON & SPLMa & SPLAa & conv_std_logic_vector(SPK,5) & SPE & SPAr & conv_std_logic_vector(RSR,12) & RSP & RSE &
		conv_std_logic_vector(RSC,12) & RSB & RSA & conv_std_logic_vector(RRR,12) & RRP & RRLA &
		conv_std_logic_vector(RRK,5) & conv_std_logic_vector(RREM,12) & RRE & conv_std_logic_vector(RRC,12) & RRB & RRA &
		conv_std_logic_vector(RLR,12) & RLA & REPOCH & QLP & QLE & FOL & conv_std_logic_vector(F0R,12) & F0OK &
		conv_std_logic_vector(F0C,12) & F0B & F0A & EPOCH & conv_std_logic_vector(DNX,5) & DMXF & DMAX & DMAT & DMAN &
		DMA0 & atrkv(174 downto 0) & (AOFF xor x"0050") & RDADR & fATTR & hTMODE & hTVRMODE & hTADR & pfATTRLEN & pfATTRCOLOR &
		pfCOLOR & pfSPCHR & pfSMODE & pfVT15 & pfVT24 & pfTEXTEN & conv_std_logic_vector(pfCHRL-CHRLMIN24,5) &
		conv_std_logic_vector(pfROWS,5) & PFDIRTY & PFRST & PFHOLD & PFOK & '0' & PFROW & NOHOLD & HOLDONLY & XREQ &
		conv_std_logic_vector(SINCEBND,2) & conv_std_logic_vector(BLKADR,12) & "00" & x"000000000000000000000000000000" &
		conv_std_logic_vector(REQLINE,10) &
		conv_std_logic_vector(REQ,5) & conv_std_logic_vector(capCHRL-CHRLMIN24,5) & conv_std_logic_vector(capROWS,5) &
		'0' & capCPUMD & capTEXTEN & capV1S & BLANKR & BLANKD & CAPD & BNDPEND & conv_std_logic_vector(RASTER,10) &
		pHRET & pVRET & TSok(17 downto 0) & TSr3(17 downto 0) & TSr2(17 downto 0) & TSr(17 downto 0) & TXLr3 & TXLr2 & TXLr & TEXTENr & HRETr & VRETr & BUSACKnr & MRAM_WAITr &
		"00000" & conv_std_logic_vector(stuckcnt,9) & LINESKIP &
		ssv_waitcount(2 downto 0) & BUS_USE_q &
		not MRAM_RDn_q & not BUSREQi & rTMODE & rTVRMODE & lHRET & lVRET & conv_std_logic_vector(LINECNT,5) &
		conv_std_logic_vector(CHARCNT,7) & RSTP & rCRTRST & ATRCARRY & CURATR &
		conv_std_logic_vector(ATRCNT,5) & STXTADR & stv &
		VT15s & VT15s1 & VT24s & VT24s1 & "00" & VMODEs & VMODEs1 & "000" & x"0000000000000000000000" &
		ssv_waitcount(7 downto 3) & PRNO & PRLP & conv_std_logic_vector(prw,8) & PRL & prsv & PRF & conv_std_logic_vector(PRC,5) & PRX &
		conv_std_logic_vector(rqc,2) & (conv_std_logic_vector(brg,2) xor "11") & conv_std_logic_vector(brk,4) & (conv_std_logic_vector(brt,4) xor "1111") &
		conv_std_logic_vector(brst,2) & not BRQ & BFD & BFGO & BFDN & lBFGT & BFGT & brp;
	BFW<='1' when capV1S='1' and rTMODE='1' and (NOHOLD='0' or HOLDONLY='1') else '0';
	BUSREQn<='0' when BRQ='0' or (BUSREQi='0' and not (BFW='1' and STATE=ST_GETBUS)) else '1';
	--The bus for the bytes, in CPU T (the CPU stops for 2 T more than brk counts)
	process(clk,rstn)begin
		if(rstn='0')then
			BRQ<='1';
			BFGT<='0';
			brst<=0;
			brt<=15;
			brk<=0;
			brg<=3;
			brp<='0';
			rqc<=0;
		elsif(clk' event and clk='1')then
		 if(DIRSet='1')then
			brp<=DIR(0);
			BFGT<=DIR(1);
			BRQ<=not DIR(6);
			if(DIR(8)='1')then brst<=2; elsif(DIR(7)='1')then brst<=1; else brst<=0; end if;
			brt<=conv_integer(DIR(12 downto 9) xor "1111");
			brk<=conv_integer(DIR(16 downto 13));
			brg<=conv_integer(DIR(18 downto 17) xor "11");
			if(DIR(20)='1')then rqc<=2; elsif(DIR(19)='1')then rqc<=1; else rqc<=0; end if;
		 elsif(HOLD='0')then
			if(BUSREQi='1')then
				rqc<=0;
			elsif(CPUCE='1' and rqc<2)then
				rqc<=rqc+1;
			end if;
			if(CPUCE='1')then
				brp<=not brp;
				if(brt<15)then
					brt<=brt+1;
				end if;
				if(brg<3)then
					brg<=brg+1;
				end if;
				if(BUSACKn='1')then
					brk<=0;
				elsif(brk<15)then
					brk<=brk+1;
				end if;
				case brst is
				when 0 =>
					--(channel 2 off holds the request, in V1S only: after a mode change the row ends)
					if(BFGO='1' and BFDN=BFGT and (DMAON='1' or V1S='0') and ((CPUMD='0' and brt>=6 and brg>=2) or (CPUMD='1' and brt>=13 and brg=3 and brp='1')))then
						BRQ<='0';
						brt<=0;
						brst<=1;
					end if;
				when 1 =>
					--(the request has been seen before the bus is taken: a CPU stopped already could go on)
					if(BUSACKn='0' and brt>=1)then
						BFGT<=not BFGT;
						brst<=2;
					end if;
				when others =>
					if(BFDN=BFGT and BUSACKn='0' and ((CPUMD='0' and brk>=3 and brt>=3) or (CPUMD='1' and brk>=7 and brt>=8 and brp='1')))then
						BRQ<='1';
						brg<=0;
						brst<=0;
					end if;
				end case;
			end if;
		 end if;
		end if;
	end process;
	DMAREQ<=DMAT;
	DMALEN<=DMAN;
	FSA<=F0A when F0OK='1' else TADR_TOP;
	FSX<=F0A when F0OK='1' and DMXF='1' else TADR_TOP;
	RDAT1<='0' when capV1S='0' and LINECNT>LINES else '1';
	LFOL<='1' when SPCHR='0' else '0';
	--(PKM: the peek at row 0 of the next frame reads through the follow path, without the split)
	FOLL<=(FOL or PKM) when LFOL='1' else '0';
	--The byte read now: text bytes in ST_RDTXT, attribute bytes in ST_RDATR and ST_RDATR2, of the next row in ST_PR
	RDOFS<=	conv_std_logic_vector(CHARCNT,16) when STATE=ST_RDTXT else
			LINEADD+conv_std_logic_vector(PRC,16) when STATE=ST_PR else
			AOFF;
	PRX0<='1' when VT24s='1' and capV1S='1' and V1SN='1' and rTMODE='1' and CAPD='1' and capTEXTEN='1' and BNDPEND='0' and PFRST='0' and PFHOLD='0'
		and SMODE='0' and TXEu='1' and LINECNT>=1 and RBYTES>=32 else '0';
	--(only where the row after this one starts where it ends, and is moved; a row is made in the time of about 20 bytes)
	PRN<='1' when PRX0='1' and LINECNT<REQ and DMA0='1' and STPR='0' and RRP='0' else '0';
	PRZ<='1' when PRX0='1' and LINECNT>=REQ and XREQ='1' and DMXF='1' and F0OK='1' and FOL='1' and RSP='0' and capROWS>=2 else '0';
	SPXR<=conv_integer(DMRLR) when DMSPX='1' else 0;
	RDA<=ra(STXTADR,RDOFS,RREM,RLA,FOLL,SPLON and FOLL and not PKM,SPLMa,SPLAa);
	--A request still waiting when 64h, 65h is written moves its row from the new values too
	EVK<=	0		when DMPD='1' and DNX=0 else
			DNX-2	when DMPD='1' and SMODE='1' and DNX>=2 else
			DNX-1	when DMPD='1' else
			DNX;
	EVOK<='1' when DMWE/=lDMWE and TEXTENr='1' and DMCF='1' and conv_integer(DMRLR)>=conv_integer(LINEADD) and LFOL='1' and EVK<capROWS else '0';
	SPOK<='1' when DMWE/=lDMWE and TEXTENr='1' and DMCF='1' and conv_integer(DMRLR)>=conv_integer(LINEADD) and LFOL='1'
		and DMSPL/=lDMSPL and capV1S='0' and SMODE='0' and EVK>=1 and EVK<=capROWS else '0';
	process(clk)
	variable lnv	:std_logic_vector(20 downto 0);
	begin
		if(clk' event and clk='1')then
			if(DIRSet='1')then
				VMODEs1<=DIR(137);
				VMODEs<=DIR(138);
				VT24s1<=DIR(141);
				VT24s<=DIR(142);
				VT15s1<=DIR(143);
				VT15s<=DIR(144);
				SETHs<=DIR(1803 downto 1797);
				ATTRLENs<=DIR(1808 downto 1804);
				SPCHRs<=DIR(1809);
				HCHR<=conv_integer(DIR(1816 downto 1810) xor "1010000");
				RBYTES<=conv_integer(DIR(1824 downto 1817) xor x"78");
				lnclk<=conv_integer(DIR(1865 downto 1853));
			elsif(HOLD='0' and ce='1')then
				VMODEs1<=VMODE;
				VMODEs<=VMODEs1;
				VT24s1<=VT24;
				VT24s<=VT24s1;
				VT15s1<=VT15;
				VT15s<=VT15s1;
				SETHs<=SETH;
				ATTRLENs<=ATTRLEN;
				SPCHRs<=SPCHR;
				if(SETHs>"1001110")then
					HCHR<=80;
				else
					HCHR<=conv_integer(SETHs)+2;
				end if;
				if(SPCHRs='1')then
					RBYTES<=HCHR;
				else
					RBYTES<=HCHR+2*(conv_integer(ATTRLENs)+1);
				end if;
				--a line is TLINE characters of LINECLK/HUWIDTH clocks (8 bits of fraction, rounded)
				if(TLok="0000000")then
					if(VT15s='1')then
						lnclk<=LINECLK15;
					else
						lnclk<=LINECLK24;
					end if;
				else
					if(VT15s='1')then
						lnv:=conv_std_logic_vector(conv_integer(TLok)*LNCPC15+128,21);
					else
						lnv:=conv_std_logic_vector(conv_integer(TLok)*LNCPC24+128,21);
					end if;
					lnclk<=conv_integer(lnv(20 downto 8));
				end if;
			end if;
		end if;
	end process;
	
	process(clk,rstn)
	variable iNXTATR	:integer range 0 to 255;
	variable iCOUNTER	:integer range 0 to 80;
	variable iATTRCUL	:integer range 0 to 80;
	variable iRRK		:integer range 0 to ROWCAP+2;
	variable rqn		:boolean;	-- a row request in this step
	variable evu		:boolean;	-- a row start took the write seen in this step
	variable irk		:integer range 0 to ROWCAP-1;	-- the row read again (SPK or RRK, as in ST_IDLE)
	begin
		if(rstn='0')then
			STATE<=ST_IDLE;
			STXTADR<=(others=>'0');
			AOFF<=x"0050";
			ATRCNT<=0;
			CURATR<="000000111";
			ATRCARRY<="000000111";
			rCRTRST<='0';
			RSTP<='0';
			FIXATR<='0';
			FIXVAL<=(others=>'0');
			CHARCNT<=0;
			SDSTADR<=(others=>'0');
			CDSTADR<=(others=>'0');
			LINECNT<=0;
			lVRET<='1';
			lHRET<='1';
			rTVRMODE<='0';
			rTMODE<='0';
			-- rCOLOR<='0';
			BUSREQi<='1';
			BFGO<='0';
			PRX<='0';
			PRC<=0;
			PRF<='0';
			PRS<=PR_TXT;
			PRL<='0';
			prw<=0;
			PRLP<='0';
			PRNO<='0';
			BFD<='0';
			lBFGT<='0';
			BFDN<='0';
			MRAM_RDn_q<='1';
			BUS_USE_q<='0';
			TVRAM_ADR_q<=(others=>'0');
			TVRAM_WDAT_q<=(others=>'0');
			TVRAM_WR_q<='0';
			DONE<='0';
			waitcount<=0;
			LINESKIP<='0';
			stuckcnt<=0;
			MRAM_WAITr<='0';
			BUSACKnr<='1';
			VRETr<='1';
			HRETr<='1';
			TEXTENr<='0';
			TXE<='0';
			TXC<='0';
			DMAONr<='0';
			TXLr<=(others=>'0');
			TXLr2<=(others=>'0');
			TXLr3<=(others=>'0');
			TSr<=TSDEF;
			TSr2<=TSDEF;
			TSr3<=TSDEF;
			TSok<=TSDEF;
			TLr<=(others=>'0');
			TLr2<=(others=>'0');
			TLr3<=(others=>'0');
			TLok<=(others=>'0');
			pVRET<='1';
			pHRET<='1';
			RASTER<=0;
			BNDPEND<='0';
			CAPD<='0';
			DUTQ<='0';
			BLANKD<='0';
			BLANKR<='0';
			capV1S<='0';
			capTEXTEN<='0';
			capCPUMD<='0';
			capROWS<=MAXLINES;
			capCHRL<=16;
			capLN<=LINECLK24;
			REQ<=0;
			REQLINE<=0;
			BLKADR<=0;
			SINCEBND<=3;
			XREQ<='0';
			HOLDONLY<='0';
			NOHOLD<='0';
			PFROW<='0';
			PFOK<='0';
			PFHOLD<='0';
			PFRST<='0';
			PFDIRTY<='0';
			pfROWS<=MAXLINES;
			pfCHRL<=16;
			pfTEXTEN<='0';
			pfVT24<='0';
			pfVT15<='0';
			pfSMODE<='0';
			pfSPCHR<='0';
			pfCOLOR<='0';
			pfATTRCOLOR<='0';
			pfATTRLEN<=(others=>'0');
			pfHCHR<=80;
			hTADR<=(others=>'0');
			hTVRMODE<='0';
			hTMODE<='0';
			DMAT<="00";
			DMAN<=(others=>'0');
			DMAX<='0';
			DMXF<='0';
			DMA0<='0';
			F0A<=(others=>'0');
			F0B<=(others=>'0');
			F0R<=0;
			F0C<=0;
			F0OK<='0';
			FOL<='0';
			FATL<=(others=>'0');
			FHCH<=80;
			RREM<=0;
			RLA<=(others=>'0');
			RLR<=0;
			EPOCH<="00";
			REPOCH<="00";
			DNX<=0;
			lDMWE<="00";
			lDMSPL<='0';
			PDR<='0';
			PDQ<="00";
			SPP<='0';
			SPLON<='0';
			SPK<=0;
			SPE<="00";
			SPRA<=(others=>'0');
			SPRB<=(others=>'0');
			SPRR<=0;
			SPRC<=0;
			SPMr<=(others=>'0');
			SPLMa<=(others=>'0');
			SPAr<=(others=>'0');
			SPLAa<=(others=>'0');
			RRP<='0';
			QLP<='0';
			QLE<="00";
			RSP<='0';
			RSE<="00";
			RSA<=(others=>'0');
			RSB<=(others=>'0');
			RSR<=0;
			RSC<=0;
			RRLA<='0';
			RRE<="00";
			RRK<=0;
			RRA<=(others=>'0');
			RRB<=(others=>'0');
			RRR<=0;
			RRC<=0;
			BLKR<='0';
			STP<='0';
			STK<=0;
			PKQ<='0';
			PKM<='0';
			PKS<=(others=>'0');
			PKL<=(others=>'0');
			PKR<=0;
			PKP<='0';
			PKA<=(others=>'0');
			SBLK<='0';
			SRPT<='0';
			RPTR<='0';
			PSL<='0';
			PSLK<=(others=>'0');
			PBWE<='0';
			PBWA<=(others=>'0');
			PBRA<=(others=>'0');
			PBWD<=(others=>'0');
		elsif(clk' event and clk='1')then
			if(DIRSet='1')then
				case conv_integer(DIR(149 downto 145)) is
					when 0 =>	STATE<=ST_IDLE;
					when 1 =>	STATE<=ST_GETBUS;
					when 2 =>	STATE<=ST_RDTXT;
					when 3 =>	STATE<=ST_RDTXT1;
					when 4 =>	STATE<=ST_WRTXT;
					when 5 =>	STATE<=ST_RDATR;
					when 6 =>	STATE<=ST_RDATR1;
					when 7 =>	STATE<=ST_RDATR2;
					when 8 =>	STATE<=ST_RDATR3;
					when 9 =>	STATE<=ST_SETATR;
					when 10 =>	STATE<=ST_SETATR1;
					when 11 =>	STATE<=ST_SETATR2;
					when 12 =>	STATE<=ST_RELBUS;
					when 13 =>	STATE<=ST_WAITREL;
					when 14 =>	STATE<=ST_SKIPATR;
					when 15 =>	STATE<=ST_NOATTR;
					when 17 =>	STATE<=ST_BLANK;
					when 18 =>	STATE<=ST_BLANK1;
					when 19 =>	STATE<=ST_BLANK2;
					when 20 =>	STATE<=ST_NBR;
					when 21 =>	STATE<=ST_NBR1;
					when 22 =>	STATE<=ST_NBR2;
					when 23 =>	STATE<=ST_NBR3;
					when 24 =>	STATE<=ST_STPCK;
					when 25 =>	STATE<=ST_STPCK1;
					when 26 =>	STATE<=ST_BF;
					when 27 =>	STATE<=ST_BF1;
					when 28 =>	STATE<=ST_BFE;
					when 29 =>	STATE<=ST_BFA;
					when 30 =>	STATE<=ST_PR;
					when 31 =>	STATE<=ST_PR1;
					when others =>	STATE<=ST_IDLE;
				end case;
				STXTADR<=DIR(165 downto 150);
				ATRCNT<=conv_integer(DIR(1260) & DIR(170 downto 166));
				CURATR<=DIR(179 downto 171);
				ATRCARRY<=DIR(188 downto 180);
				rCRTRST<=DIR(189);
				RSTP<=DIR(190);
				CHARCNT<=conv_integer(DIR(197 downto 191));
				LINECNT<=conv_integer(DIR(1262 downto 1261) & DIR(202 downto 198));
				lVRET<=DIR(203);
				lHRET<=DIR(204);
				rTVRMODE<=DIR(205);
				rTMODE<=DIR(206);
				BUSREQi<=not DIR(207);
				MRAM_RDn_q<=not DIR(208);
				BUS_USE_q<=DIR(209);
				waitcount<=conv_integer(DIR(45 downto 41) & DIR(212 downto 210));
				lBFGT<=DIR(2);
				BFDN<=DIR(3);
				BFGO<=DIR(4);
				BFD<=DIR(5);
				PRX<=DIR(21);
				PRC<=conv_integer(DIR(26 downto 22));
				PRF<=DIR(27);
				if(DIR(29)='1')then PRS<=PR_SET; elsif(DIR(28)='1')then PRS<=PR_ATR; else PRS<=PR_TXT; end if;
				PRL<=DIR(30);
				prw<=conv_integer(DIR(38 downto 31));
				PRLP<=DIR(39);
				PRNO<=DIR(40);
				LINESKIP<=DIR(213);
				stuckcnt<=conv_integer(DIR(222 downto 214));
				MRAM_WAITr<=DIR(228);
				BUSACKnr<=DIR(229);
				VRETr<=DIR(230);
				HRETr<=DIR(231);
				TEXTENr<=DIR(232);
				TXLr<=DIR(238 downto 233);
				TXLr2<=DIR(244 downto 239);
				TXLr3<=DIR(250 downto 245);
				TSr<=DIR(1264) & DIR(268 downto 251);
				TSr2<=DIR(1265) & DIR(286 downto 269);
				TSr3<=DIR(1266) & DIR(304 downto 287);
				TSok<=DIR(1267) & DIR(322 downto 305);
				pVRET<=DIR(323);
				pHRET<=DIR(324);
				RASTER<=conv_integer(DIR(1263) & DIR(334 downto 325));
				BNDPEND<=DIR(335);
				CAPD<=DIR(336);
				BLANKD<=DIR(337);
				BLANKR<=DIR(338);
				capV1S<=DIR(339);
				capTEXTEN<=DIR(340);
				capCPUMD<=DIR(341);
				capROWS<=conv_integer(DIR(1269 downto 1268) & DIR(347 downto 343));
				capCHRL<=conv_integer(DIR(352 downto 348))+CHRLMIN24;
				REQ<=conv_integer(DIR(1271 downto 1270) & DIR(357 downto 353));
				REQLINE<=conv_integer(DIR(1272) & DIR(367 downto 358));
				BLKADR<=conv_integer(DIR(1276 downto 1275) & DIR(501 downto 490));
				SINCEBND<=conv_integer(DIR(503 downto 502));
				XREQ<=DIR(504);
				HOLDONLY<=DIR(505);
				NOHOLD<=DIR(506);
				PFROW<=DIR(507);
				PFOK<=DIR(509);
				PFHOLD<=DIR(510);
				PFRST<=DIR(511);
				PFDIRTY<=DIR(512);
				pfROWS<=conv_integer(DIR(1274 downto 1273) & DIR(517 downto 513));
				pfCHRL<=conv_integer(DIR(522 downto 518))+CHRLMIN24;
				pfTEXTEN<=DIR(523);
				pfVT24<=DIR(524);
				pfVT15<=DIR(525);
				pfSMODE<=DIR(526);
				pfSPCHR<=DIR(527);
				pfCOLOR<=DIR(528);
				pfATTRCOLOR<=DIR(529);
				pfATTRLEN<=DIR(534 downto 530);
				hTADR<=DIR(550 downto 535);
				hTVRMODE<=DIR(551);
				hTMODE<=DIR(552);
				fATTR<=DIR(632 downto 553);
				RDADR<=DIR(648 downto 633);
				AOFF<=DIR(664 downto 649) xor x"0050";
				ATRK0<=DIR(671 downto 665);
				ATWD<=DIR(678 downto 672);
				ATWA<=conv_integer(DIR(684 downto 679));
				ATWE<=DIR(685);
				DMA0<=DIR(840);
				DMAN<=DIR(848 downto 841);
				DMAT<=DIR(850 downto 849);
				DMAX<=DIR(851);
				DMXF<=DIR(852);
				DNX<=conv_integer(DIR(1298 downto 1297) & DIR(857 downto 853));
				EPOCH<=DIR(859 downto 858);
				F0A<=DIR(875 downto 860);
				F0B<=DIR(891 downto 876);
				F0C<=conv_integer(DIR(1280 downto 1279) & DIR(903 downto 892));
				F0OK<=DIR(904);
				F0R<=conv_integer(DIR(1278 downto 1277) & DIR(916 downto 905));
				FOL<=DIR(917);
				QLE<=DIR(919 downto 918);
				QLP<=DIR(920);
				REPOCH<=DIR(922 downto 921);
				RLA<=DIR(938 downto 923);
				RLR<=conv_integer(DIR(1284 downto 1283) & DIR(950 downto 939));
				RRA<=DIR(966 downto 951);
				RRB<=DIR(982 downto 967);
				RRC<=conv_integer(DIR(1292 downto 1291) & DIR(994 downto 983));
				RRE<=DIR(996 downto 995);
				RREM<=conv_integer(DIR(1282 downto 1281) & DIR(1008 downto 997));
				RRK<=conv_integer(DIR(1300 downto 1299) & DIR(1013 downto 1009));
				RRLA<=DIR(1014);
				RRP<=DIR(1015);
				RRR<=conv_integer(DIR(1290 downto 1289) & DIR(1027 downto 1016));
				RSA<=DIR(1043 downto 1028);
				RSB<=DIR(1059 downto 1044);
				RSC<=conv_integer(DIR(1288 downto 1287) & DIR(1071 downto 1060));
				RSE<=DIR(1073 downto 1072);
				RSP<=DIR(1074);
				RSR<=conv_integer(DIR(1286 downto 1285) & DIR(1086 downto 1075));
				SPAr<=DIR(1102 downto 1087);
				SPE<=DIR(1104 downto 1103);
				SPK<=conv_integer(DIR(1302 downto 1301) & DIR(1109 downto 1105));
				SPLAa<=DIR(1125 downto 1110);
				SPLMa<=DIR(1133 downto 1126);
				SPLON<=DIR(1134);
				SPMr<=DIR(1142 downto 1135);
				SPP<=DIR(1143);
				SPRA<=DIR(1159 downto 1144);
				SPRB<=DIR(1175 downto 1160);
				SPRC<=conv_integer(DIR(1296 downto 1295) & DIR(1187 downto 1176));
				SPRR<=conv_integer(DIR(1294 downto 1293) & DIR(1199 downto 1188));
				lDMSPL<=DIR(1200);
				lDMWE<=DIR(1202 downto 1201);
				TVRAM_ADR_q<=DIR(1304 downto 1303) & DIR(1214 downto 1203);
				TVRAM_WDAT_q<=DIR(1223 downto 1215);
				TVRAM_WR_q<=DIR(1224);
				BLKR<=DIR(1225);
				FIXVAL<=DIR(1234 downto 1226);
				FIXATR<=DIR(1235);
				SDSTADR<=DIR(1306 downto 1305) & DIR(1247 downto 1236);
				CDSTADR<=DIR(1308 downto 1307) & DIR(1259 downto 1248);
				TXE<=DIR(1582);
				TXC<=DIR(1583);
				DMAONr<=DIR(1584);
				DUTQ<=DIR(1585);
				FATL<=DIR(1590 downto 1586);
				PDR<=DIR(1591);
				PDQ<=DIR(1593 downto 1592);
				STP<=DIR(1594);
				STK<=conv_integer(DIR(1600 downto 1595));
				PKQ<=DIR(1601);
				PKM<=DIR(1602);
				PKS<=DIR(1618 downto 1603);
				PKL<=DIR(1634 downto 1619);
				PKR<=conv_integer(DIR(1648 downto 1635));
				PKP<=DIR(1649);
				PKA<=DIR(1661 downto 1650);
				SBLK<=DIR(1662);
				SRPT<=DIR(1663);
				RPTR<=DIR(1664);
				PSL<=DIR(1665);
				for i in 0 to ROWCAP loop
					PSLK(i)<=DIR(1666+i);
				end loop;
				PBWE<=DIR(1731);
				PBWA<=DIR(1740 downto 1732);
				PBRA<=DIR(1749 downto 1741);
				PBWD<=DIR(1757 downto 1750);
				TLr<=DIR(1872 downto 1866);
				TLr2<=DIR(1879 downto 1873);
				TLr3<=DIR(1886 downto 1880);
				TLok<=DIR(1907 downto 1901);
				capLN<=conv_integer(DIR(1934 downto 1922) xor conv_std_logic_vector(LINECLK24,13));
				pfHCHR<=conv_integer(DIR(1893 downto 1887) xor "1010000");
				FHCH<=conv_integer(DIR(1900 downto 1894) xor "1010000");
			elsif(HOLD='0' and ce='1')then
				MRAM_WAITr<=MRAM_WAIT;
				BUSACKnr<=BUSACKn;
				VRETr<=VRET;
				HRETr<=HRET;
				TEXTENr<=TEXTEN;
				--TEXTEN is CRTCON and DMAON: with channel 2 off only the CRTC counts here
				TXC<=TEXTEN or (CRTCON and not DMAON);
				TXE<=(TEXTEN or (CRTCON and not DMAON)) and not (DUL or DUH or DUH2 or DUT or DUTH or DUTH2);
				DUTQ<='0';
				DMAONr<=DMAON;
				TXLr<=TXTLINES;
				TXLr2<=TXLr;
				TXLr3<=TXLr2;
				TSr<=TSET;
				TSr2<=TSr;
				TSr3<=TSr2;
				if(TSr2=TSr3)then
					TSok<=TSr3;
				end if;
				TLr<=TLINE;
				TLr2<=TLr;
				TLr3<=TLr2;
				if(TLr2=TLr3)then
					TLok<=TLr3;
				end if;
				TVRAM_WR_q<='0';
				PBWE<='0';
				ATWE<='0';
				DONE<='0';
				evu:=false;
				rqn:=false;
				if(prw>0)then
					prw<=prw-1;
				end if;
				if(SPP='1' and SPE=REPOCH and SPK<LINECNT and FOL='1')then
					irk:=SPK;
				elsif(RRK<LEND)then
					irk:=RRK;
				else
					irk:=0;
				end if;
				--The read-ahead row is converted with the live settings: one that changed
				--while it ran is not used.
				if(PFROW='1' and (SMODE/=pfSMODE or SPCHR/=pfSPCHR or ATTRLEN/=pfATTRLEN or COLOR/=pfCOLOR or ATTRCOLOR/=pfATTRCOLOR or HCHR/=pfHCHR))then
					PFDIRTY<='1';
				end if;
				if(waitcount>0)then
					waitcount<=waitcount-1;
				else
					--Only true in cycles where the state below does nothing, so the two
					--assignments to STATE cannot collide.
					if(STATE=ST_GETBUS and BUSACKnr='1')then
						if(stuckcnt=STUCKMAX)then
							stuckcnt<=0;
							STATE<=ST_RELBUS;
							HOLDONLY<='0';
							PFROW<='0';
							if(capV1S='1' and HOLDONLY='0')then
								--V1S: drop the row, but step to the next one as ST_SETATR2 does.
								if(SMODE='1' and LINESKIP='0')then
									LINESKIP<='1';
								else
									STXTADR<=nxs(STXTADR,LINEADD,RREM,RLA,FOLL and RDAT1,SPLON and FOLL,SPLMa,SPLAa);
									SPLON<='0';
									RREM<=nxr(LINEADD,RREM,RLR,FOLL and RDAT1);
									LINESKIP<='0';
								end if;
								CDSTADR<=SDSTADR+x"0a0";
								SDSTADR<=SDSTADR+x"0a0";
							end if;
						else
							stuckcnt<=stuckcnt+1;
						end if;
					else
						stuckcnt<=0;
					end if;
					case STATE is
					when ST_IDLE =>
						if(PRX='1' and PRN='0' and PRZ='0')then
							--The next row is not to be moved after all: end the byte under way, as in ST_BFA
							BFGO<='0';
							if(BFGT/=lBFGT)then
								lBFGT<=BFGT;
								BFDN<=BFGT;
							elsif(BFGO='0' and brst=0)then
								PRX<='0';
							end if;
						elsif(PFRST='1' and BNDPEND='0')then
							--The frame start held back at VRET, with the values taken there.
							if(F0OK='1')then
								STXTADR<=F0A;
							else
								STXTADR<=hTADR;
							end if;
							FOL<=F0OK;
							RREM<=F0R;
							RLA<=F0B;
							RLR<=F0C;
							REPOCH<=EPOCH;
							SPLON<='0';
							RRLA<='0';
							if(SPE/=EPOCH)then
								SPP<='0';
							end if;
							if(RRE/=EPOCH)then
								RRP<='0';
							end if;
							if(QLE/=EPOCH)then
								QLP<='0';
							end if;
							if(RSE/=EPOCH)then
								RSP<='0';
							end if;
							SDSTADR<=(others=>'0');
							CDSTADR<=(others=>'0');
							rTVRMODE<=hTVRMODE;
							rTMODE<=hTMODE;
							TVRAM_ADR_q<=(others=>'0');
							--V1S was on at VRET (the frame start is held back only then): as the
							--restart there would have done.
							LINECNT<=0;
							CURATR<=ATRCARRY;
							RSTP<='0';
							LINESKIP<='0';
							PFRST<='0';
							PFHOLD<='0';
						elsif(capV1S='1')then
							if(BNDPEND='1' and PFOK='1' and PFRST='0' and V1S='1')then
								--New frame after a read-ahead: keep where it ended, start at row 0
								--and decide at row 0 whether to skip it.
								hTADR<=TADR_TOP;
								hTVRMODE<=TVRMODE;
								hTMODE<=TMODE;
								LINECNT<=0;
								PFOK<='0';
								PFHOLD<='1';
								BNDPEND<='0';
							elsif(BNDPEND='1')then
								--New frame: the same restart as on VRET below.
								PFOK<='0';
								PFHOLD<='0';
								PFRST<='0';
								STXTADR<=FSA;
								FOL<=F0OK;
								RREM<=F0R;
								RLA<=F0B;
								RLR<=F0C;
								REPOCH<=EPOCH;
								SPLON<='0';
								RRLA<='0';
								if(SPE/=EPOCH)then
									SPP<='0';
								end if;
								if(RRE/=EPOCH)then
									RRP<='0';
								end if;
								if(QLE/=EPOCH)then
									QLP<='0';
								end if;
								if(RSE/=EPOCH)then
									RSP<='0';
								end if;
								SDSTADR<=(others=>'0');
								CDSTADR<=(others=>'0');
								rTVRMODE<=TVRMODE;
								rTMODE<=TMODE;
								TVRAM_ADR_q<=(others=>'0');
								if(V1S='1')then
									LINECNT<=0;
								else
									--Leaving V1S: no rows until the next VRET.
									LINECNT<=LEND;
								end if;
								CURATR<=ATRCARRY;
								RSTP<='0';
								LINESKIP<='0';
								BNDPEND<='0';
							elsif(CAPD='1' and BLANKD='0' and VT24s='0')then
								--Clear the rows below capROWS without the bus.
								if(capROWS>=LEND)then
									BLANKD<='1';
								else
									BLKADR<=capROWS*LINECHARS*2;
									STATE<=ST_BLANK;
								end if;
							elsif(CAPD='1' and capTEXTEN='1' and LINECNT<REQ and PFHOLD='1' and LINECNT=0 and (DMAONr='1' or DMA0='0' or V1SN='0'))then
								--Not after a stop or an underrun since the read-ahead (DMA0='0'): the rows are blank.
								if((DMA0='1' or V1SN='0') and VT24s='1' and VT15s=pfVT15 and TMODE=rTMODE and TVRMODE=rTVRMODE
									and SMODE=pfSMODE and SPCHR=pfSPCHR and ATTRLEN=pfATTRLEN and COLOR=pfCOLOR and ATTRCOLOR=pfATTRCOLOR and HCHR=pfHCHR
									and RSTP='0')then
									--Row 0 was read ahead (not before a RESET): skip it.
									LINECNT<=1;
									PFHOLD<='0';
									ATRCARRY<='0' & CURATR(7) & '0' & CURATR(5 downto 0);
								else
									PFRST<='1';
								end if;
							elsif(CAPD='1' and capTEXTEN='1' and LINECNT<REQ and (DMAONr='1' or DMA0='0' or V1SN='0' or PRX='1'))then
								--Start of a row: as on HRET below. While channel 2 is off the 8257
								--holds the request: the row waits (a row it does not move does not).
								CHARCNT<=0;
								ATRCNT<=0;
								LINECNT<=LINECNT+1;
								BLKR<=(not DMA0) or (STPR and not SRPT);
								SBLK<=STPR and not SRPT;
								RPTR<=STPR and SRPT;
								if(EVOK='1' and EPOCH=REPOCH and EVK=LINECNT and FOL='1')then
									STXTADR<=DMNXA;
									RREM<=sat(conv_integer(DMNXR));
									RLA<=DMRLA;
									RLR<=sat(conv_integer(DMRLR));
									RRP<='0';
									evu:=true;
									PRC<=0;
									SPLON<='0';
								elsif(RSP='1' and RSE=REPOCH and LINECNT=0 and FOL='1')then
									STXTADR<=RSA;
									RREM<=RSR;
									RLA<=RSB;
									RLR<=RSC;
									RSP<='0';
								elsif(RRP='1' and RRE=REPOCH and RRK=LINECNT and FOL='1')then
									STXTADR<=RRA;
									RREM<=RRR;
									RLA<=RRB;
									RLR<=RRC;
									RRP<='0';
								end if;
								if(VT24s='1' and LINECNT=0)then
									NOHOLD<='1';
								else
									NOHOLD<='0';
								end if;
								if(STPR='1' and SRPT='1')then
									--(a row after the stop shown from the row buffers: no bus)
									NOHOLD<='1';
								end if;
								if(rTMODE='1' and DMA0='0' and V1SN='1')then
									--The 8257 does not move this row: a blank row without the bus
									STATE<=ST_NBR;
								elsif(rTMODE='1' and STPR='0')then
									STATE<=ST_GETBUS;
									BUSREQi<='0';
								elsif(rTVRMODE='1')then
									STATE<=ST_IDLE;
								else
									--(a row after a stop is not moved: no bus)
									STATE<=ST_RDTXT;
								end if;
								for iCOUNTER in 0 to 79 loop
									fATTR(iCOUNTER)<='0';
								end loop;
							elsif(CAPD='1' and capTEXTEN='1' and XREQ='1' and rTMODE='1' and DMXF='0' and V1SN='1')then
								--The 8257 does not move row 0 of the next frame here: no read-ahead.
								XREQ<='0';
							elsif(CAPD='1' and capTEXTEN='1' and XREQ='1' and rTMODE='1' and capROWS>=2 and VT24s='1' and (DMAONr='1' or V1SN='0' or PRX='1'))then
								--24kHz, 15kHz: read row 0 of the next frame ahead, as a frame start and
								--a row start.
								XREQ<='0';
								BLKR<='0';
								SBLK<='0';
								if(EVOK='1' and EVK=0 and F0OK='1' and DMXF='1')then
									--A write to 64h, 65h while row 0 waits to be moved: it comes from the new values
									STXTADR<=DMNXA;
									RREM<=sat(conv_integer(DMNXR));
									RLA<=DMRLA;
									RLR<=sat(conv_integer(DMRLR));
									RSP<='0';
									evu:=true;
									PRC<=0;
								elsif(RSP='1' and RSE=EPOCH and F0OK='1' and DMXF='1')then
									STXTADR<=RSA;
									RREM<=RSR;
									RLA<=RSB;
									RLR<=RSC;
									RSP<='0';
								else
									--(bytes moved already are of the row after the last one)
									if(STXTADR/=FSX)then
										PRC<=0;
									end if;
									STXTADR<=FSX;
									RREM<=F0R;
									RLA<=F0B;
									RLR<=F0C;
								end if;
								FOL<=F0OK and DMXF;
								REPOCH<=EPOCH;
								SPLON<='0';
								RRLA<='0';
								if(SPE/=EPOCH)then
									SPP<='0';
								end if;
								if(RRE/=EPOCH)then
									RRP<='0';
								end if;
								if(QLE/=EPOCH)then
									QLP<='0';
								end if;
								if(RSE/=EPOCH)then
									RSP<='0';
								end if;
								SDSTADR<=(others=>'0');
								CDSTADR<=(others=>'0');
								CURATR<=ATRCARRY;
								RSTP<='0';
								LINESKIP<='0';
								CHARCNT<=0;
								ATRCNT<=0;
								NOHOLD<='0';
								for iCOUNTER in 0 to 79 loop
									fATTR(iCOUNTER)<='0';
								end loop;
								PFROW<='1';
								PFDIRTY<='0';
								PFOK<='0';
								pfROWS<=capROWS;
								pfCHRL<=capCHRL;
								pfTEXTEN<=capTEXTEN;
								pfVT24<=VT24s;
								pfVT15<=VT15s;
								pfSMODE<=SMODE;
								pfSPCHR<=SPCHR;
								pfCOLOR<=COLOR;
								pfATTRCOLOR<=ATTRCOLOR;
								pfATTRLEN<=ATTRLEN;
								pfHCHR<=HCHR;
								STATE<=ST_GETBUS;
								BUSREQi<='0';
							elsif(CAPD='1' and capTEXTEN='1' and XREQ='1' and rTMODE='1' and (DMAONr='1' or V1SN='0'))then
								--24kHz, 15kHz with one row: the request for the bytes alone.
								XREQ<='0';
								HOLDONLY<='1';
								STATE<=ST_GETBUS;
								BUSREQi<='0';
							elsif(CAPD='1' and BLANKD='0')then
								--24kHz, 15kHz: a due row request goes first (few rows and a short retrace
								--can leave no time to clear first), then the clearing continues
								--where it stopped.
								if(capROWS>=LEND)then
									BLANKD<='1';
								elsif(BLANKR='1')then
									STATE<=ST_BLANK;
								else
									BLKADR<=capROWS*LINECHARS*2;
									BLANKR<='1';
									STATE<=ST_BLANK;
								end if;
							end if;
						elsif(lVRET='1' and VRETr='0')then
							PKQ<='0';
							STXTADR<=FSA;
							SDSTADR<=(others=>'0');
							FOL<=F0OK;
							RREM<=F0R;
							RLA<=F0B;
							RLR<=F0C;
							REPOCH<=EPOCH;
							SPLON<='0';
							RRLA<='0';
							if(SPE/=EPOCH)then
								SPP<='0';
							end if;
							if(RRE/=EPOCH)then
								RRP<='0';
							end if;
							if(QLE/=EPOCH)then
								QLP<='0';
							end if;
							if(RSE/=EPOCH)then
								RSP<='0';
							end if;
							SDSTADR<=(others=>'0');
							CDSTADR<=(others=>'0');
							rTVRMODE<=TVRMODE;
							rTMODE<=TMODE;
							-- rCOLOR<=COLOR;
							TVRAM_ADR_q<=(others=>'0');
							LINECNT<=0;
							CURATR<=ATRCARRY;
							RSTP<='0';
							LINESKIP<='0';
						elsif(QLP='1' and QLE=REPOCH and capROWS<=LINECNT)then
							--A restart frame: its last row shows row 0 of the next frame
							LINECNT<=capROWS-1;
							if(F0OK='1')then
								STXTADR<=F0A;
							else
								STXTADR<=TADR_TOP;
							end if;
							RREM<=F0R;
							RLA<=F0B;
							RLR<=F0C;
							FOL<=F0OK;
							SDSTADR<=conv_std_logic_vector((capROWS-1)*LINECHARS*2,TVAW);
							CDSTADR<=conv_std_logic_vector((capROWS-1)*LINECHARS*2,TVAW);
							--the attribute the frame started with (the blank rows still decode theirs)
							CURATR<='0' & ATRK0(6) & '0' & ATRK0(5 downto 0);
							LINESKIP<='0';
							RRLA<='1';
							QLP<='0';
							--a mark for this frame's rows would only blank them again: drop it so
							--that it cannot take the place of this read
							if(RRE=REPOCH)then
								RRP<='0';
							end if;
						elsif(SPP='1' and SPE=REPOCH and SPK<LINECNT and FOL='1')then
							--Read again from row SPK, which changed over to a written address in its middle
							LINECNT<=irk;
							STXTADR<=SPRA;
							RREM<=SPRR;
							RLA<=SPRB;
							RLR<=SPRC;
							SDSTADR<=conv_std_logic_vector(irk*LINECHARS*2,TVAW);
							CDSTADR<=conv_std_logic_vector(irk*LINECHARS*2,TVAW);
							CURATR<='0' & ATRQ(6) & '0' & ATRQ(5 downto 0);
							LINESKIP<='0';
							SPP<='0';
							SPLON<='1';
							SPLMa<=SPMr;
							SPLAa<=SPAr;
							if(capV1S='0')then
								PSL<=PSLK(irk);
							end if;
						elsif(RRP='1' and RRE=REPOCH and RRK<LINECNT and FOL='1' and not (STP='1' and STK<RRK))then
							--Read again from row RRK: the rows the 8257 moves after a write to 64h or 65h (none after a
							--stop: those rows stay as drawn from the row buffers)
							LINECNT<=irk;
							STXTADR<=RRA;
							RREM<=RRR;
							RLA<=RRB;
							RLR<=RRC;
							SDSTADR<=conv_std_logic_vector(irk*LINECHARS*2,TVAW);
							CDSTADR<=conv_std_logic_vector(irk*LINECHARS*2,TVAW);
							CURATR<='0' & ATRQ(6) & '0' & ATRQ(5 downto 0);
							LINESKIP<='0';
							RRP<='0';
							if(capV1S='0')then
								PSL<=PSLK(irk);
							end if;
						elsif(lHRET='1' and HRETr='0' and TEXTENr='1')then
							CHARCNT<=0;
							ATRCNT<=0;
							if(LINECNT<LEND)then
		--					if(LINECNT<LINES-1)then
								LINECNT<=LINECNT+1;
								ATWE<='1';
								ATWA<=LINECNT;
								ATWD<=CURATR(7) & CURATR(5 downto 0);
								if(LINECNT=0)then
									ATRK0<=CURATR(7) & CURATR(5 downto 0);
								end if;
								PSLK(LINECNT)<=PSL;
								if(EVOK='1' and EPOCH=REPOCH and EVK=LINECNT and FOL='1')then
									--This row is moved after the write to 64h, 65h seen now: from the new values
									STXTADR<=DMNXA;
									RREM<=sat(conv_integer(DMNXR));
									RLA<=DMRLA;
									RLR<=sat(conv_integer(DMRLR));
									RRP<='0';
									evu:=true;
									SPLON<='0';
									--a mark for this row from an earlier write would read it again over the new values
									if(SPK=LINECNT)then
										SPP<='0';
									end if;
								elsif(RSP='1' and RSE=REPOCH and LINECNT=0 and FOL='1')then
									STXTADR<=RSA;
									RREM<=RSR;
									RLA<=RSB;
									RLR<=RSC;
									RSP<='0';
								elsif(SPP='1' and SPE=REPOCH and SPK=LINECNT and FOL='1')then
									--This row changed over to a written address in its middle
									STXTADR<=SPRA;
									RREM<=SPRR;
									RLA<=SPRB;
									RLR<=SPRC;
									SPP<='0';
									SPLON<='1';
									SPLMa<=SPMr;
									SPLAa<=SPAr;
								elsif(RRP='1' and RRE=REPOCH and RRK=LINECNT and FOL='1')then
									--This row is moved after an earlier write to 64h, 65h: from the values taken then
									STXTADR<=RRA;
									RREM<=RRR;
									RLA<=RRB;
									RLR<=RRC;
									RRP<='0';
								end if;
								if((DMA0='0' and RRLA='0') or (STPR='1' and SRPT='0'))then
									BLKR<='1';
								else
									BLKR<='0';
								end if;
								SBLK<=STPR and not SRPT;
								RPTR<=STPR and SRPT;
								if(rTMODE='1' and STPR='0')then
									STATE<=ST_GETBUS;
									BUSREQi<='0';
								elsif(rTVRMODE='1')then
									STATE<=ST_IDLE;
								else
									STATE<=ST_RDTXT;
								end if;

							elsif(LINECNT=LEND)then
								DONE<='1';
							end if;
							for iCOUNTER in 0 to 79 loop
								fATTR(iCOUNTER)<='0';
							end loop;
							if(LINECNT>LINES)then
								LINESKIP<='1';
							end if;
						elsif(PKQ='1' and LINECNT=LEND)then
							--Read the last attribute pair of row 0 of the next frame, moved just now
							PKQ<='0';
							if(rTMODE='0' and capV1S='0')then
								--(where the 8257 moved it from, followed or not)
								PKS<=STXTADR;
								PKR<=RREM;
								PKL<=RLA;
								STXTADR<=F0A;
								RREM<=F0R;
								RLA<=F0B;
								AOFF<=ABASE+(x"00" & "00" & ATTRLEN & "0");
								PKM<='1';
								PKP<='1';
								STATE<=ST_STPCK;
							end if;
						end if;
					when ST_GETBUS =>
						if(BFW='1')then
							BUSREQi<='1';
							AOFF<=(others=>'0');
							BFD<='0';
							PRX<='0';
							if(PRX='1')then
								--Its first bytes are in the buffer, if they did not run past TC. Else (PRC is 0 if it starts elsewhere
								--after a write to 64h to 67h) the row is moved from its start.
								if(PRF=FOLL and (FOLL='0' or RREM>=PRC))then
									AOFF<=conv_std_logic_vector(PRC,16);
								end if;
							elsif(PRL='1')then
								waitcount<=prw;
							elsif(VT15s='1')then
								waitcount<=BFST15;
							else
								waitcount<=BFST24;
							end if;
							STATE<=ST_BF;
						elsif(BUSACKnr='0' and BUSACKn='0' and rqc=2)then
							--(not before the CPU has seen the request: it may be stopped for the window of GVRAM and go on)
							STATE<=ST_RDTXT;
							BUS_USE_q<='1';
						end if;
					when ST_BF =>
						--a byte of the row, when the bus is there for it
						BFGO<='1';
						if(BFGT/=lBFGT)then
							lBFGT<=BFGT;
							BUS_USE_q<='1';
							MRAM_RDn_q<='0';
							RDADR<=RDA;
							waitcount<=3;
							STATE<=ST_BF1;
						elsif((BNDPEND='1' and (PFROW='0' or CAPD='1' or V1SN='0')) or TXEu='0')then
							--a new frame, or no more rows, while the 8257 holds the rest of the row (the read-ahead of
							--row 0 may end in the retrace, before the settings are taken)
							BFGO<='0';
							STATE<=ST_BFA;
						end if;
					when ST_BFA =>
						--drop the row once no byte is under way (one on its way is not read), and step to the next one
						if(BFGT/=lBFGT)then
							lBFGT<=BFGT;
							BFDN<=BFGT;
						elsif(brst=0)then
							if(HOLDONLY='0')then
								if(SMODE='1' and LINESKIP='0')then
									LINESKIP<='1';
								else
									STXTADR<=nxs(STXTADR,LINEADD,RREM,RLA,FOLL and RDAT1,SPLON and FOLL,SPLMa,SPLAa);
									SPLON<='0';
									RREM<=nxr(LINEADD,RREM,RLR,FOLL and RDAT1);
									LINESKIP<='0';
								end if;
								CDSTADR<=SDSTADR+x"0a0";
								SDSTADR<=SDSTADR+x"0a0";
							end if;
							HOLDONLY<='0';
							PFROW<='0';
							STATE<=ST_IDLE;
						end if;
					when ST_BF1 =>
						if(MRAM_WAITr='0')then
							MRAM_RDn_q<='1';
							BUS_USE_q<='0';
							PBWE<=not (HOLDONLY or BLKR or LINESKIP);
							PBWA<=PSL & AOFF(7 downto 0);
							PBWD<=RDDAT;
							BFDN<=lBFGT;
							AOFF<=AOFF+1;
							if(RDDAT(6 downto 4)="110")then
								PRLP<='1';
							else
								PRLP<='0';
							end if;
							PRNO<=PRLP and RDDAT(0) and not SPCHR and not LINESKIP;
							if(conv_integer(AOFF(7 downto 0))+1>=RBYTES)then
								BFGO<='0';
								STATE<=ST_BFE;
							else
								STATE<=ST_BF;
							end if;
						end if;
					when ST_PR =>
						--a byte of the next row
						lBFGT<=BFGT;
						BUS_USE_q<='1';
						MRAM_RDn_q<='0';
						RDADR<=RDA;
						if(PRC=0)then
							PRF<=FOLL;
						end if;
						waitcount<=3;
						STATE<=ST_PR1;
					when ST_PR1 =>
						if(MRAM_WAITr='0')then
							MRAM_RDn_q<='1';
							BUS_USE_q<='0';
							PBWE<='1';
							PBWA<=(not PSL) & conv_std_logic_vector(PRC,8);
							PBWD<=RDDAT;
							BFDN<=lBFGT;
							PRC<=PRC+1;
							case PRS is
							when PR_TXT =>	STATE<=ST_RDTXT;
							when PR_ATR =>	STATE<=ST_RDATR;
							when others =>	STATE<=ST_SETATR;
							end case;
						end if;
					when ST_BFE =>
						if(HOLDONLY='1')then
							HOLDONLY<='0';
							STATE<=ST_IDLE;
						else
							BFD<='1';
							STATE<=ST_RDTXT;
						end if;
					when ST_RDTXT =>
						--(no read for a column past the CRTC characters: it is shown blank)
						if(CHARCNT<HCHR and BFD='0')then
							MRAM_RDn_q<='0';
						end if;
						PBRA<=PSL & '0' & conv_std_logic_vector(CHARCNT,7);
						RDADR<=RDA;
						STATE<=ST_RDTXT1;
						if(rTMODE='1' and CHARCNT<HCHR and BFD='0')then
							--One cycle more, to pay back the cycle spent registering MRAM_WAIT.
							waitcount<=3;
						end if;
						if(PRX='1' and BFGT/=lBFGT)then
							--a byte of the next row first
							PRS<=PR_TXT;
							STATE<=ST_PR;
						end if;
					when ST_RDTXT1 =>
						if(rTMODE='0' or MRAM_WAITr='0' or SBLK='1' or RPTR='1' or BFD='1' or CHARCNT>=HCHR)then
							MRAM_RDn_q<='1';
							PBWE<=not (RPTR or BFD or BLKR or LINESKIP);
							PBWA<=PSL & '0' & conv_std_logic_vector(CHARCNT,7);
							PBWD<=RDDAT;
							TVRAM_ADR_q<=CDSTADR;
							--(a column past the CRTC characters is shown blank)
							if (LINESKIP='1' or BLKR='1' or CHARCNT>=HCHR)then
								TVRAM_WDAT_q<='0' & x"00";
							else
								TVRAM_WDAT_q<='0' & RDDAT;
							end if;
							STATE<=ST_WRTXT;
						end if;
					when ST_WRTXT =>
						TVRAM_WR_q<='1';
						if(CHARCNT<LINECHARS-1)then
							CDSTADR<=CDSTADR+x"002";
							STATE<=ST_RDTXT;
							CHARCNT<=CHARCNT+1;
						else
							CDSTADR<=SDSTADR+"001";
							CHARCNT<=0;
							AOFF<=ABASE;
							if (LINESKIP='1' or SBLK='1')then
								STATE<=ST_SKIPATR;
							elsif (SPCHR='1')then
								STATE<=ST_NOATTR;
							else
								STATE<=ST_RDATR;
							end if;
						end if;
					when ST_NOATTR =>
						FIXATR<='1';
						FIXVAL<='0' & x"07";
						STATE<=ST_SETATR;
					when ST_SKIPATR =>
						FIXATR<='1';
						FIXVAL<='0' & x"80";
						STATE<=ST_SETATR;
					when ST_RDATR =>
						MRAM_RDn_q<=BFD;
						PBRA<=PSL & AOFF(7 downto 0);
						RDADR<=RDA;
						STATE<=ST_RDATR1;
						if(rTMODE='1' and BFD='0')then
							--One cycle more, to pay back the cycle spent registering MRAM_WAIT.
							waitcount<=3;
						end if;
						if(PRX='1' and BFGT/=lBFGT)then
							PRS<=PR_ATR;
							STATE<=ST_PR;
						end if;
					when ST_RDATR1 =>
						if(rTMODE='0' or MRAM_WAITr='0' or RPTR='1' or BFD='1')then
							PBWE<=not (RPTR or BFD or BLKR or LINESKIP);
							PBWA<=PSL & AOFF(7 downto 0);
							PBWD<=RDDAT;
							case(RDDAT(6 downto 4))is
								when o"0"|o"1"|o"2"|o"3"|o"4" =>
									--The column is the lower 7 bits.
									iATTRCUL:=conv_integer(RDDAT(6 downto 0));
									fATTR(iATTRCUL)<='1';
								when others =>
									iATTRCUL:=80;
							end case;
							MRAM_RDn_q<='1';
							if (ATRCNT=iATTRLEN)then
								ATRCNT<=0;
								if(RDDAT(6 downto 4)="110" and STEL='1')then
									--The last pair may stop the rows after this one: read its value
									AOFF<=AOFF+1;
									STATE<=ST_STPCK;
								else
									if(STP='1' and STK=STRI and STEL='1')then
										--(this row, read again, no longer stops them)
										STP<='0';
									end if;
									AOFF<=ABASE+1;
									if (fATTR(0)='1' or iATTRCUL=0)then
										STATE<=ST_RDATR2;
									else
										STATE<=ST_SETATR;
									end if;
								end if;
							else
								AOFF<=AOFF+2;
								ATRCNT<=ATRCNT+1;
								STATE<=ST_RDATR;
							end if;
						end if;
					when ST_RDATR2 =>
						PBRA<=PSL & AOFF(7 downto 0);
						RDADR<=RDA;
						MRAM_RDn_q<=BFD;
						STATE<=ST_RDATR3;
						if(rTMODE='1' and BFD='0')then
							--One cycle more, to pay back the cycle spent registering MRAM_WAIT.
							waitcount<=3;
						end if;
					when ST_RDATR3 =>
						if(rTMODE='0' or MRAM_WAITr='0' or RPTR='1' or BFD='1')then
							PBWE<=not (RPTR or BFD or BLKR or LINESKIP);
							PBWA<=PSL & AOFF(7 downto 0);
							PBWD<=RDDAT;
							if(COLOR='0' or ATTRCOLOR='0')then
								CURATR(0)<='1';
								CURATR(1)<='1';
								CURATR(2)<='1';
							elsif(RDDAT(3)='1')then
								CURATR(0)<=RDDAT(5);
								CURATR(1)<=RDDAT(6);
								CURATR(2)<=RDDAT(7);
							end if;
							if(ATTRCOLOR='0')then
								CURATR(3)<=RDDAT(1);
								CURATR(4)<=RDDAT(2);
								CURATR(5)<=RDDAT(0);
								CURATR(6)<=RDDAT(5);
								CURATR(7)<=RDDAT(7);
								CURATR(8)<=RDDAT(4);
							elsif(RDDAT(3)='0')then
								CURATR(3)<=RDDAT(1);
								CURATR(4)<=RDDAT(2);
								CURATR(5)<=RDDAT(0);
								CURATR(6)<=RDDAT(5);
								CURATR(8)<=RDDAT(4);
							else
								CURATR(7)<=RDDAT(4);
							end if;
							AOFF<=AOFF+2;
							ATRCNT<=ATRCNT+1;
							MRAM_RDn_q<='1';
							STATE<=ST_SETATR;
						end if;
					when ST_STPCK =>
						if(PKM='1')then
							PKA<=RDA(11 downto 0);
						else
							MRAM_RDn_q<=BFD;
							RDADR<=RDA;
						end if;
						PBRA<=PSL & AOFF(7 downto 0);
						STATE<=ST_STPCK1;
						if(rTMODE='1' and BFD='0')then
							waitcount<=3;
						end if;
					when ST_STPCK1 =>
						if(rTMODE='0' or MRAM_WAITr='0' or BFD='1')then
							MRAM_RDn_q<='1';
							if(PKP='1')then
								--row 0 of the next frame: its column, then its value
								PKP<='0';
								if(RDDAT(6 downto 4)="110")then
									AOFF<=AOFF+1;
									STATE<=ST_STPCK;
								else
									PKM<='0';
									STXTADR<=PKS;
									RREM<=PKR;
									RLA<=PKL;
									STATE<=ST_IDLE;
								end if;
							elsif(PKM='1')then
								PKM<='0';
								STXTADR<=PKS;
								RREM<=PKR;
								RLA<=PKL;
								if(RDDAT(0)='1')then
									STP<='1';
									STK<=0;
									SRPT<=not RDDAT(1);
								end if;
								STATE<=ST_IDLE;
							else
								if(RDDAT(0)='1')then
									STP<='1';
									STK<=STRI;
									SRPT<=not RDDAT(1);
								elsif(STP='1' and STK=STRI)then
									STP<='0';
								end if;
								AOFF<=ABASE+1;
								if (fATTR(0)='1')then
									STATE<=ST_RDATR2;
								else
									STATE<=ST_SETATR;
								end if;
							end if;
						end if;
					when ST_SETATR =>
						TVRAM_ADR_q<=CDSTADR;
						if(BLKR='1')then
							TVRAM_WDAT_q<='0' & x"80";
						elsif(FIXATR='1')then
							TVRAM_WDAT_q<=FIXVAL;
						else
							TVRAM_WDAT_q<=CURATR;
						end if;
						--(a column past the CRTC characters: plain, as a blank row)
						if(CHARCNT>=HCHR)then
							TVRAM_WDAT_q<='0' & x"80";
						end if;
						STATE<=ST_SETATR1;
						if(PRX='1' and BFGT/=lBFGT)then
							PRS<=PR_SET;
							STATE<=ST_PR;
						end if;
					when ST_SETATR1 =>
						TVRAM_WR_q<='1';
						CHARCNT<=CHARCNT+1;
						STATE<=ST_SETATR2;
					when ST_SETATR2 =>
						if(CHARCNT<LINECHARS)then
							CDSTADR<=CDSTADR+x"002";
							if((fATTR(CHARCNT)='1') and (ATRCNT<iATTRLEN+1))then
								STATE<=ST_RDATR2;
							else
								STATE<=ST_SETATR;
							end if;
						else
							if(SMODE='1' and LINESKIP='0')then
								LINESKIP<='1';
							else
								STXTADR<=nxs(STXTADR,LINEADD,RREM,RLA,FOLL and RDAT1,SPLON and FOLL,SPLMa,SPLAa);
								SPLON<='0';
								RREM<=nxr(LINEADD,RREM,RLR,FOLL and RDAT1);
								LINESKIP<='0';
							end if;
							CDSTADR<=SDSTADR+x"0a0";
							SDSTADR<=SDSTADR+x"0a0";
							CHARCNT<=0;
							ATRCNT<=0;
							--the other row buffer for the next row (a black or skipped row was not received: the
							--buffers keep the last two rows moved)
							if(BLKR='0' and LINESKIP='0')then
								PSL<=not PSL;
							end if;
							--The over and under lines end with the row.
							CURATR(8)<='0';
							CURATR(6)<='0';
							FIXATR<='0';
							--A row read ahead, or the last row of a restart frame, leaves it as it is.
							if(PFROW='0' and RSTP='0' and RRLA='0')then
								ATRCARRY<='0' & CURATR(7) & '0' & CURATR(5 downto 0);
							end if;
							if(PFROW='1')then
								PFROW<='0';
								--Not when a format setting changed while it ran.
								if(PFDIRTY='1'
									or SMODE/=pfSMODE or SPCHR/=pfSPCHR or ATTRLEN/=pfATTRLEN or COLOR/=pfCOLOR or ATTRCOLOR/=pfATTRCOLOR or HCHR/=pfHCHR)then
									PFOK<='0';
								else
									PFOK<='1';
								end if;
							end if;
							if(rTMODE='1' and BUSREQi='1')then
								--the bus went back after the last byte, or was not taken
								BFD<='0';
								SBLK<='0';
								RPTR<='0';
								STATE<=ST_IDLE;
							else
								STATE<=ST_RELBUS;
							end if;
						end if;
					when ST_BLANK =>
						TVRAM_ADR_q<=conv_std_logic_vector(BLKADR,TVAW);
						if(BLKADR mod 2=0)then
							TVRAM_WDAT_q<='0' & x"00";
						else
							TVRAM_WDAT_q<='0' & x"80";
						end if;
						STATE<=ST_BLANK1;
					when ST_BLANK1 =>
						TVRAM_WR_q<='1';
						STATE<=ST_BLANK2;
					when ST_BLANK2 =>
						if(BLKADR=BLANKEND)then
							BLANKD<='1';
							STATE<=ST_IDLE;
						else
							BLKADR<=BLKADR+1;
							if(VT24s='1' and (BNDPEND='1' or XREQ='1' or (capTEXTEN='1' and LINECNT<REQ and (DMAONr='1' or DMA0='0' or V1SN='0'))))then
								--(a short frame can end before the clearing does)
								STATE<=ST_IDLE;
							else
								STATE<=ST_BLANK;
							end if;
						end if;
					when ST_NBR =>
						--A row the 8257 does not move: blank, without the bus and without
						--stepping the row address or the attribute carry.
						TVRAM_ADR_q<=CDSTADR;
						TVRAM_WDAT_q<='0' & x"00";
						STATE<=ST_NBR1;
					when ST_NBR1 =>
						TVRAM_WR_q<='1';
						STATE<=ST_NBR2;
					when ST_NBR2 =>
						TVRAM_ADR_q<=CDSTADR+"001";
						TVRAM_WDAT_q<='0' & x"80";
						STATE<=ST_NBR3;
					when ST_NBR3 =>
						TVRAM_WR_q<='1';
						if(CHARCNT<LINECHARS-1)then
							CHARCNT<=CHARCNT+1;
							CDSTADR<=CDSTADR+x"002";
							STATE<=ST_NBR;
						else
							if(SMODE='1' and LINESKIP='0')then
								LINESKIP<='1';
							else
								LINESKIP<='0';
							end if;
							CDSTADR<=SDSTADR+x"0a0";
							SDSTADR<=SDSTADR+x"0a0";
							CHARCNT<=0;
							ATRCNT<=0;
							STATE<=ST_IDLE;
						end if;
					when ST_RELBUS =>
						SBLK<='0';
						RPTR<='0';
						BUSREQi<='1';
						BUS_USE_q<='0';
						stuckcnt<=0;
						if(rTMODE='1')then
							STATE<=ST_WAITREL;
						else
							STATE<=ST_IDLE;
						end if;
					when ST_WAITREL =>
						--Wait until the CPU has taken the bus back and can no longer grant
						--the request just withdrawn.
						if(BUSACKnr='0')then
							stuckcnt<=0;
						elsif(stuckcnt=RELQUIET)then
							STATE<=ST_IDLE;
						else
							stuckcnt<=stuckcnt+1;
						end if;
					when others=>
						STATE<=ST_RELBUS;
					end case;
					--Keep VRET/HRET edges that arrive while the bus is being released.
					if(STATE/=ST_WAITREL and (STATE/=ST_RELBUS or rTMODE='0'))then
						lVRET<=VRETr;
						lHRET<=HRETr;
					end if;
				end if;

				--The next row is due while this one is made from its buffer (not one with TC in its first bytes)
				if(BFD='1' and PRX='0' and PRNO='0' and PFROW='0' and BLKR='0' and LINESKIP='0' and prw=0 and (FOLL='0' or RREM<=conv_integer(LINEADD) or RREM-conv_integer(LINEADD)>32) and (STATE=ST_RDTXT or STATE=ST_RDATR or STATE=ST_SETATR)
					and (PRN='1' or PRZ='1') and DMAONr='1')then
					PRX<='1';
					PRC<=0;
					BFGO<='1';
				elsif(BFD='1' and PRX='1' and PRN='0' and PRZ='0')then
					--not to be moved after all: ST_IDLE ends it
					BFGO<='0';
				end if;
				--V1S: count rasters and row requests.
				if(TXEu='0')then
					STP<='0';
					PKQ<='0';
					DMXF<='0';
					DMA0<='0';
					F0OK<='0';
					RRP<='0';
					QLP<='0';
					RSP<='0';
					SPP<='0';
					PDR<='0';
				end if;
				pVRET<=VRETr;
				pHRET<=HRETr;
				--31kHz keeps 25 rows: a 24kHz or 15kHz set taken before a switch to 31kHz
				if(VT24s='0' and capROWS>MAXLINES)then
					capROWS<=MAXLINES;
				end if;
				if(pVRET='0' and VRETr='1')then
					RASTER<=0;
					REQ<=0;
					XREQ<='0';
					BNDPEND<='1';
					CAPD<='0';
					BLANKD<='0';
					BLANKR<='0';
					SINCEBND<=0;
					DMAX<='0';
					DMXF<='0';
					DMA0<=DMXF;
					if(DMXF='0')then
						F0OK<='0';
					end if;
				else
					if(SINCEBND<3)then
						SINCEBND<=SINCEBND+1;
					end if;
					--HRET rises with VRET at raster 0; skip that edge.
					if(pHRET='0' and HRETr='1' and SINCEBND=3)then
						if(RASTER<VWMAX-1)then
							RASTER<=RASTER+1;
						end if;
						if(RASTER+1=CAPLINE)then
							capV1S<=V1S;
							capTEXTEN<=TXCu;
							capCPUMD<=CPUMD;
							if(TXLr2=TXLr3)then
								if(conv_integer(TXLr3)<MAXLINES)then
									capROWS<=conv_integer(TXLr3)+1;
								else
									capROWS<=MAXLINES;
								end if;
							end if;
							if(VT24s='1')then
								capROWS<=conv_integer(TSok(18 downto 13))+1;
								capCHRL<=conv_integer(TSok(12 downto 8))+1;
								capLN<=lnclk;
								REQLINE<=conv_integer(TSok(7 downto 0));
							elsif(VMODEs='1')then
								capCHRL<=16;
								REQLINE<=VIV-16;
							else
								capCHRL<=20;
								REQLINE<=VIV-20;
							end if;
							CAPD<='1';
							--a read-ahead still running is not used
							if(PFROW='1')then
								PFDIRTY<='1';
								PFOK<='0';	-- (it may end in this step)
							end if;
							DUTQ<='1';
							--A read-ahead taken with other screen settings is not used.
							if((PFOK='1' or PFHOLD='1') and (V1S='0' or VT24s/=pfVT24 or VT15s/=pfVT15 or TXCu/=pfTEXTEN
								or (VT24s='1' and (conv_integer(TSok(18 downto 13))+1/=pfROWS or conv_integer(TSok(12 downto 8))+1/=pfCHRL))))then
								PFRST<='1';
							end if;
						elsif(CAPD='1' and RASTER+1=REQLINE and REQ<capROWS)then
							REQ<=REQ+1;
							rqn:=true;
							REQLINE<=REQLINE+capCHRL;
						elsif(CAPD='1' and RASTER+1=REQLINE and VT24s='1' and capV1S='1')then
							--One row after the last row: the read-ahead of row 0, or the bytes alone (HOLDONLY).
							XREQ<='1';
							rqn:=true;
							REQLINE<=REQLINE+capCHRL;
						end if;
						if(CAPD='1' and RASTER+1=REQLINE and TXEu='1'
							and ((REQ>0 and REQ<capROWS and DMA0='1') or (REQ>=capROWS and DMAX='0'))
							and (STP='0' or REQ<=STK or REQ>=capROWS)
							and (PRNO='0' or (BFD='0' and STATE/=ST_BFE) or REQ>=capROWS)	-- (STP is set when the row is made)
							and (SMODE='0' or REQ>=capROWS or (REQ mod 2)=0))then
							DMAT<=DMAT+1;
							DMAN<=LINEADD(7 downto 0);
							if(REQ>=capROWS and SMODE='1')then
								DNX<=2;
							elsif(REQ>=capROWS)then
								DNX<=1;
							elsif(SMODE='1')then
								DNX<=REQ+2;
							else
								DNX<=REQ+1;
							end if;
							if(REQ>=capROWS)then
								EPOCH<=EPOCH+1;
								--the rows stopped end here; read the last pair of the row moved now
								STP<='0';
								PKQ<=not capV1S and not SPCHR;
								--V2, a restart frame: its last row shows the row 0 moved now
								if(DMA0='0' and capV1S='0' and capROWS>=2)then
									QLP<='1';
									QLE<=REPOCH;
								end if;
								DMXF<='1';
								F0A<=DMNXA;
								F0R<=sat(conv_integer(DMNXR));
								F0B<=DMRLA;
								F0C<=sat(conv_integer(DMRLR));
								if(DMOK='1' and conv_integer(DMRLR)>=conv_integer(LINEADD) and LFOL='1')then
									F0OK<='1';
									FATL<=ATTRLEN;
									FHCH<=HCHR;
								else
									F0OK<='0';
								end if;
							end if;
						end if;
						if(CAPD='1' and RASTER+1=REQLINE and REQ>=capROWS)then
							DMAX<='1';
						end if;
					end if;
				end if;

				if(rqn)then
					if(VT24s='1' and (BFD='1' or STATE=ST_BF or STATE=ST_BF1 or STATE=ST_BFE))then
						PRL<='1';
					else
						PRL<='0';
					end if;
					if(VT15s='1')then
						prw<=BFST15;
					else
						prw<=BFST24;
					end if;
				end if;

				--CRTC RESET: white and no decoration from now on; the next frame starts so. A row 0 read ahead
				--with the old attribute is not used: one still running or ended before
				--CAPLINE is dropped, and one already taken is read again at its row.
				rCRTRST<=CRTRST;
				if(CRTRST/=rCRTRST)then
					--white, the decoration cleared (fhp15 RK: a reverse carried from the rows ends at a reset)
					ATRCARRY<="000000111";
					CURATR<="000000111";
					RSTP<='1';
					PFDIRTY<='1';
					PFOK<='0';
					if(PFHOLD='1')then
						PFRST<='1';
					end if;
				end if;
				--A write to 64h or 65h: the rows the 8257 moves from now on come from the new values
				lDMWE<=DMWE;
				--The toggle comes with a change of DMWE, so it is taken with the first change seen
				if(DMWE/=lDMWE)then
					lDMSPL<=DMSPL;
				end if;
				--V2: the row just moved changed over to the written address in its middle (fhp5): read it
				--again from its start, the rest of it from the new address (also the last row)
				if(SPOK='1' and not evu)then
					SPP<='1';
					SPK<=EVK-1;
					SPE<=EPOCH;
					SPRA<=DMRSA;
					--(DMSPX: the run from DMSPA ran out again in the row, at byte DMNXR+LINEADD-DMRLR, TDMAREGS)
					SPRR<=sat(conv_integer(DMNXR)+conv_integer(LINEADD)-SPXR);
					SPRB<=DMRLA;
					SPRC<=sat(conv_integer(DMRLR));
					SPMr<=DMSPM;
					SPAr<=DMSPA;
				end if;
				--(a write taken at a row start, evu, is one to follow: it ends the wait too)
				if(DMWE/=lDMWE and TEXTENr='1' and evu and EVOK='1')then
					PDR<='0';
				end if;
				if(DMWE/=lDMWE and TEXTENr='1' and not evu)then
					iRRK:=EVK;
					if(EVOK='1')then
						PDR<='0';
					end if;
					if(EVOK='1' and iRRK=0 and not (capV1S='1' and PFROW='1'))then
						--row 0 of the next frame, still waiting to be moved
						RSP<='1';
						RSE<=EPOCH;
						RSA<=DMNXA;
						RSR<=sat(conv_integer(DMNXR));
						RSB<=DMRLA;
						RSC<=sat(conv_integer(DMRLR));
					elsif(EVOK='1')then
						RRP<='1';
						RRK<=iRRK;
						RRE<=EPOCH;
						RRA<=DMNXA;
						RRR<=sat(conv_integer(DMNXR));
						RRB<=DMRLA;
						RRC<=sat(conv_integer(DMRLR));
						--V1S has started reading that row (with the bus, not read again): the new values
						--take effect one row later
						if(capV1S='1' and EPOCH=REPOCH and ((PFROW='1' and iRRK=0) or (PFROW='0' and iRRK+1=LINECNT)))then
							--(S=1: the next row with text, as the blank row between moves the address on)
							if(PFROW='1' and SMODE='1')then
								RRK<=2;
							elsif(PFROW='1')then
								RRK<=1;
							elsif(SMODE='1')then
								RRK<=LINECNT+1;
							else
								RRK<=LINECNT;
							end if;
							RRA<=nxa(DMNXA,LINEADD,conv_integer(DMNXR),DMRLA,'1');
							RRR<=sat(nxr(LINEADD,conv_integer(DMNXR),conv_integer(DMRLR),'1'));
						end if;
					elsif(iRRK<capROWS and DMCF='1' and conv_integer(DMRLR)<conv_integer(LINEADD) and LFOL='1')then
						--channel 3 shorter than a row: may be for a moment (PDR)
						PDR<='1';
					elsif(iRRK<capROWS)then
						--Not one to follow: the rest is drawn as before (this frame and the next, as
						--a frame may start in this same step)
						RRP<='0';
						RSP<='0';
						SPP<='0';
						FOL<='0';
						F0OK<='0';
						PDR<='0';
					end if;
				end if;
				--Still so at the next row request: not one to follow, as above
				PDQ<=DMAT;
				if(PDR='1' and PDQ/=DMAT and not (DMWE/=lDMWE and EVOK='1'))then
					RRP<='0';
					RSP<='0';
					SPP<='0';
					FOL<='0';
					F0OK<='0';
					PDR<='0';
				end if;
				--Rows that cannot be followed, or whose length changed, stop following the 8257 for the rest of the frame
				--(last, so a frame start in the same step does not set it again)
				if(LFOL='0' or (FOL='1' and ATTRLEN/=FATL))then
					FOL<='0';
					SPP<='0';
					SPLON<='0';
				end if;
				--(a row is HCHR characters too: its change does the same)
				if(FOL='1' and HCHR/=FHCH)then
					FOL<='0';
					SPP<='0';
					SPLON<='0';
				end if;
			end if;
		end if;
	end process;

	--V1S: channel 2 off through dulim clocks of the display (the count waits over the
	--retrace) while the CRTC runs is an underrun. It lasts until the next CRTC command.
	DU<=DUL or DUT;
	V1SN<=V1S and capV1S;
	TXCu<=TXC when V1SN='1' else TEXTENr;
	TXEu<=TXE when V1SN='1' else TEXTENr and not (DUT or DUTH or DUTH2);

	--24kHz, 15kHz: judged on each set taken while the CRTC shows; the rows still convert
	--(blank) but no row is moved. It lasts until the next CRTC command or a change of the
	--mode, scan or clock. A command in the retrace before CAPLINE skips the next judgement
	--(a FH shows one frame after START, then underruns again).
	DUTLN<=capLN;
	DUTBY<=RBYTES;
	DUTTB<=	TBYTES4 when capV1S='1' and capCPUMD='0' else
			TBYTES8 when capV1S='1' else
			TBYTEH4 when capCPUMD='0' else
			TBYTEH8;
	DUTX<='1' when capCHRL*DUTLN < DUTBY*DUTTB else '0';
	DMAROW<=conv_std_logic_vector(capCHRL*DUTLN,18) when VT24s='1' else (others=>'1');
	DUTM<=V1SN & VT24s & VT15s & CPUMD;
	process(clk,rstn)begin
		if(rstn='0')then
			DUT<='0';
			DUTH<='0';
			DUTH2<='0';
			DUSKIP<='0';
			lDUTQ<='0';
			lCMDT<='0';
			lVRETT<='0';
			INRET<='0';
			lDUTM<=(others=>'0');
		elsif(clk' event and clk='1')then
			if(DIRSet='1')then
				DUT<=DIR(1758);
				DUTH<=DIR(1759);
				DUTH2<=DIR(1760);
				DUSKIP<=DIR(1761);
				lDUTQ<=DIR(1762);
				lCMDT<=DIR(1763);
				lVRETT<=DIR(1764);
				INRET<=DIR(1765);
				lDUTM<=DIR(1769 downto 1766);
			elsif(HOLD='0')then
				lDUTQ<=DUTQ;
				lCMDT<=CRTCMD;
				lVRETT<=VRET;
				lDUTM<=DUTM;
				if(VRET='1' and lVRETT='0')then
					INRET<='1';
				elsif(DUTQ='1' or VRET='0')then
					INRET<='0';
				end if;
				if(ce='1')then
					DUTH<='0';
					DUTH2<=DUTH;
				end if;
				if(CRTCMD/=lCMDT)then
					DUT<='0';
					--a command on the clock the set is taken skips that frame only
					if((INRET='1' or (VRET='1' and lVRETT='0')) and not (DUTQ='1' and lDUTQ='0'))then
						DUSKIP<='1';
					else
						DUSKIP<='0';
					end if;
				elsif(DUTM/=lDUTM or VT24s='0')then
					DUT<='0';
					DUSKIP<='0';
				elsif(DUTQ='1' and lDUTQ='0')then
					DUSKIP<='0';
					if(DUSKIP='0' and CRTCON='1' and DUTX='1')then
						DUT<='1';
						DUTH<='1';
					end if;
				end if;
			end if;
		end if;
	end process;
	dulim<=DUCLK4 when CPUMD='0' and VT24='1' and VT15='1' else DUCLK;
	process(clk,rstn)begin
		if(rstn='0')then
			DUL<='0';
			DUH<='0';
			DUH2<='0';
			ducnt<=0;
			lCMD<='0';
		elsif(clk' event and clk='1')then
			if(DIRSet='1')then
				DUL<=DIR(1770);
				DUH<=DIR(1771);
				DUH2<=DIR(1772);
				ducnt<=conv_integer(DIR(1787 downto 1773));
				lCMD<=DIR(1788);
			elsif(HOLD='0')then
				lCMD<=CRTCMD;
				if(V1SN='0')then
					DUH<='0';
					DUH2<='0';
				elsif(ce='1')then
					DUH<='0';
					DUH2<=DUH;
				end if;
				if(CRTCMD/=lCMD or capV1S='0' or V1S='0')then
					DUL<='0';
					ducnt<=0;
				elsif(CRTCON='0' or DMAON='1' or DMA0='0')then
					--a frame the 8257 does not move (just after a restart) asks for nothing: no underrun
					ducnt<=0;
				elsif(DUL='0' and VRET='0')then
					if(ducnt>=dulim-1)then
						DUL<='1';
						DUH<='1';
					else
						ducnt<=ducnt+1;
					end if;
				end if;
			end if;
		end if;
	end process;
end MAIN;
						
			
				
					