-- Copyright (C) 2026 Yoshiaki Okuyama
-- SPDX-License-Identifier: GPL-2.0-or-later
--
-- The video side is saved only inside a window of the vertical retrace (WIN, ANDed into ss_fzbnd:
-- a save waits for it): the line before the first text row request (L), after GRAPHSCR has read that
-- line, with TRAMCONV resting (idle, or clearing the rows below the screen in V1S) and the text DMA
-- not moving a row. The bits that window fixes are not in the words (SS_*_KEEP in ss_index_pkg):
-- a load takes SS_*_IDLE for them, or the values made here from what is saved. Where the window
-- leaves a register unfixed but nothing reads it before it is set again, IDLE is that value too.
--   CRT: VTIMING's vcounter and VCOUNTo are L, the COMP strobes 0; GRAPHSCR is idle (BUFSTATE 0,
--     GRAMRD 0; BUFCNT, the bytes a line reads less one, is saved); CRTCP's pVCOMP and aDEF are 0.
--   TCNV: TSr, TSr2, TSr3, TSok are TSET (taken at line 0); RASTER is L, REQLINE L+1, REQ 0; VRET is
--     high, HRET low; the bus is not requested or held and no byte of a V1S row is under way; lDMWE is TDMAREGS's count (no write pending);
--     the text VRAM write stage is the clearing's (BLKADR, a write in ST_BLANK2) or not written.
--   TDMA: not moving a row (BUSY 0, WAF 0, CCW 0; BCNT, BLEN and the row's registers are set again when
--     the next row starts) and no request pending: lDMAREQ is TRAMCONV's count.
--   TOPR: HRTCr 0, VRTCr 1. TSR: BRQs both 1 (the bus not requested).
-- L is TSET's first request line less one (24kHz, 15kHz), or VIV-17 / VIV-21 by the row height (31kHz).
-- The window is decided on the values before an edge and the machine stops after it: the line
-- position keeps a margin, and in the window a step of TRAMCONV changes none of the bits left out
-- (no row starts before REQLINE, HRET does not move, no row is read again from its middle: sppok).
-- Made values that read another region (lc: TCNV's VT24s and VMODEs; lDMAREQ: TRAMCONV's DMAT) rely on
-- ss_ctl writing every word twice on a load: the regions are written in the order of their base
-- (CRT and TDMA before TCNV), so the first pass reads TCNV as it was before the load and only the
-- second, with TCNV already back, gives the saved values.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.ss_index_pkg.all;
use work.VIDEO_TIMING_pkg.all;

entity ss_vwin is
	port(
		VT24	:in std_logic;	-- 24kHz or 15kHz timing (CRTCP's)
		TSET	:in std_logic_vector(18 downto 0);	-- CRTCP's parameter set
		DMWE	:in std_logic_vector(1 downto 0);	-- TDMAREGS: the count of the writes to 64h, 65h
		DMPD	:in std_logic;						-- TDMAREGS: a row request has not started yet
		DMREQ	:in std_logic_vector(1 downto 0);	-- TRAMCONV: the count of the row requests
		WIN		:out std_logic;

		CRT_REG		:in std_logic_vector(247 downto 0);
		CRT_CREG	:out std_logic_vector(SS_CRT_N-1 downto 0);
		CRT_CDIR	:in std_logic_vector(SS_CRT_N-1 downto 0);
		CRT_DIR		:out std_logic_vector(247 downto 0);
		TCNV_REG	:in std_logic_vector(1934 downto 0);
		TCNV_CREG	:out std_logic_vector(SS_TCNV_N-1 downto 0);
		TCNV_CDIR	:in std_logic_vector(SS_TCNV_N-1 downto 0);
		TCNV_DIR	:out std_logic_vector(1934 downto 0);
		TDMA_REG	:in std_logic_vector(366 downto 0);
		TDMA_CREG	:out std_logic_vector(SS_TDMA_N-1 downto 0);
		TDMA_CDIR	:in std_logic_vector(SS_TDMA_N-1 downto 0);
		TDMA_DIR	:out std_logic_vector(366 downto 0);
		TOPR_REG	:in std_logic_vector(14 downto 0);
		TOPR_CREG	:out std_logic_vector(SS_TOPR_N-1 downto 0);
		TOPR_CDIR	:in std_logic_vector(SS_TOPR_N-1 downto 0);
		TOPR_DIR	:out std_logic_vector(14 downto 0);
		TSR_REG		:in std_logic_vector(5 downto 0);
		TSR_CREG	:out std_logic_vector(SS_TSR_N-1 downto 0);
		TSR_CDIR	:in std_logic_vector(SS_TSR_N-1 downto 0);
		TSR_DIR		:out std_logic_vector(5 downto 0)
	);
end ss_vwin;

architecture rtl of ss_vwin is
	-- L: the line of the window (VIV is 125 in 31kHz timing: the first request is VIV-16 or VIV-20)
	function vl(vt24s, vmodes :std_logic; req0 :std_logic_vector(7 downto 0)) return unsigned is
	begin
		if(vt24s='1')then
			return "00" & (unsigned(req0)-1);
		elsif(vmodes='1')then
			return to_unsigned(108,10);
		else
			return to_unsigned(104,10);
		end if;
	end vl;
	signal	lw,lc,lt	:unsigned(9 downto 0);
	signal	hu			:unsigned(6 downto 0);
	signal	hiv,hue		:unsigned(6 downto 0);	-- CRTCP's aHIV and aHUEND (24kHz, 15kHz)
	signal	hok			:std_logic;
	signal	stv			:std_logic_vector(4 downto 0);
	signal	cu			:std_logic_vector(247 downto 0);
	signal	tu			:std_logic_vector(1934 downto 0);
	signal	du			:std_logic_vector(366 downto 0);
	signal	twr			:std_logic;
	signal	sppok,pkok	:std_logic;
	signal	lnc,crw		:unsigned(6 downto 0);
begin
	-- the window: CRTCP's VCOUNTo (REG 76-85) is L and HUCOUNTo (86-92) is past the horizontal retrace
	-- (HRTC low) and two units before the end of the line (no wrap on the edge; in 24kHz and 15kHz
	-- the line is aHIV retrace and aHUEND+1 in all, CRTCP's 234-247); GRAPHSCR's BUFSTATE
	-- (112-114) is idle; TRAMCONV has CAPD (336), is in ST_IDLE or ST_BLANK..ST_BLANK2 (145-149),
	-- moves no byte of a V1S row (brst, 7-8) nor of the next one (PRX, 21), SPLON (1134) is low, no row is about to be read again from its middle (sppok) and lDMWE (1201-1202)
	-- has taken DMWE; TDMAREGS is not BUSY (175) and has no request pending
	lw<=vl(TCNV_REG(142),TCNV_REG(138),TSET(7 downto 0));
	hu<=unsigned(CRT_REG(92 downto 86));
	hiv<=unsigned(CRT_REG(240 downto 234) xor std_logic_vector(to_unsigned(HIV24,7)));
	hue<=unsigned(CRT_REG(247 downto 241) xor std_logic_vector(to_unsigned(HUWIDTH24-1,7)));
	hok<=	'1' when VT24='1' and hu>=hiv+1 and hu<=hue-2 else
			'1' when VT24='0' and hu>=21 and hu<=97 else
			'0';
	stv<=TCNV_REG(149 downto 145);
	-- a row is not read again from its middle on the next step: SPP (1143) low, or its frame (SPE, 1103-1104)
	-- not the one being read (REPOCH, 921-922), or FOL (917) low, or V1S (capV1S, 339: the rows start it)
	sppok<='1' when TCNV_REG(1143)='0' or TCNV_REG(1104 downto 1103)/=TCNV_REG(922 downto 921) or TCNV_REG(917)='0' or
		TCNV_REG(339)='1' else '0';
	-- the last attribute pair of the next frame's row 0 is not read on the next step (it takes AOFF, not saved): PKQ
	-- (1601) low, or LINECNT (1261-1262, 198-202) not at LEND (capROWS, 1268-1269, 343-347, 25 at least)
	lnc<=unsigned(TCNV_REG(1262 downto 1261) & TCNV_REG(202 downto 198));
	crw<=unsigned(TCNV_REG(1269 downto 1268) & TCNV_REG(347 downto 343));
	pkok<='0' when TCNV_REG(1601)='1' and stv="00000" and ((crw>25 and lnc=crw) or (crw<=25 and lnc=25)) else '1';
	WIN<='1' when CRT_REG(230)='0' and unsigned(CRT_REG(85 downto 76))=lw and hok='1' and CRT_REG(114 downto 112)="000" and
		TCNV_REG(336)='1' and TCNV_REG(8 downto 7)="00" and TCNV_REG(21)='0' and (stv="00000" or stv="10001" or stv="10010" or stv="10011") and TCNV_REG(1134)='0' and sppok='1' and pkok='1' and
		TCNV_REG(1202 downto 1201)=DMWE and DMPD='0' and TDMA_REG(175)='0' else '0';

	-- CRT: vcounter (54-63) and VCOUNTo (76-85) are L (from its own aREQ0, 30-37); their bit 10 (229, 230)
	-- is 0 (L is below 256: IDLE)
	CRT_CREG<=ss_pack(CRT_REG,SS_CRT_KEEP,SS_CRT_N);
	cu<=ss_unpack(CRT_CDIR,SS_CRT_KEEP,SS_CRT_IDLE,248);
	lc<=vl(TCNV_REG(142),TCNV_REG(138),cu(37 downto 30));
	CRT_DIR<=cu(247 downto 86) & std_logic_vector(lc) & cu(75 downto 64) & std_logic_vector(lc) & cu(53 downto 0);

	-- TCNV: TSr..TSok (251-322) TSET, RASTER (325-334) L, REQLINE (358-367) L+1, lDMWE (1201-1202) DMWE,
	-- TVRAM_ADR_q (1203-1214) BLKADR (490-501), TVRAM_WDAT_q (1215-1223) 00h or 80h by its bit 0,
	-- TVRAM_WR_q (1224) in ST_BLANK2 (19); above 1259: bit 18 of TSr..TSok
	-- (1264-1267) TSET's, bits 12-13 of TVRAM_ADR_q (1303-1304) BLKADR's (1275-1276), bit 10 of RASTER
	-- (1263) and REQLINE (1272) 0 (IDLE)
	TCNV_CREG<=ss_pack(TCNV_REG,SS_TCNV_KEEP,SS_TCNV_N);
	tu<=ss_unpack(TCNV_CDIR,SS_TCNV_KEEP,SS_TCNV_IDLE,1935);
	lt<=vl(tu(142),tu(138),TSET(7 downto 0));
	twr<='1' when tu(149 downto 145)="10011" else '0';
	TCNV_DIR<=tu(1934 downto 1305) & tu(1276 downto 1275) & tu(1302 downto 1268) &
		TSET(18) & TSET(18) & TSET(18) & TSET(18) & tu(1263 downto 1260) &
		tu(1259 downto 1225) & twr & '0' & tu(490) & "0000000" & tu(501 downto 490) &
		DMWE & tu(1200 downto 368) & std_logic_vector(lt+1) & tu(357 downto 335) & std_logic_vector(lt) & tu(324 downto 323) &
		TSET(17 downto 0) & TSET(17 downto 0) & TSET(17 downto 0) & TSET(17 downto 0) & tu(250 downto 0);

	-- TDMA: lDMAREQ (320-321) is TRAMCONV's count
	TDMA_CREG<=ss_pack(TDMA_REG,SS_TDMA_KEEP,SS_TDMA_N);
	du<=ss_unpack(TDMA_CDIR,SS_TDMA_KEEP,SS_TDMA_IDLE,367);
	TDMA_DIR<=du(366 downto 322) & DMREQ & du(319 downto 0);

	TOPR_CREG<=ss_pack(TOPR_REG,SS_TOPR_KEEP,SS_TOPR_N);
	TOPR_DIR<=ss_unpack(TOPR_CDIR,SS_TOPR_KEEP,SS_TOPR_IDLE,15);
	TSR_CREG<=ss_pack(TSR_REG,SS_TSR_KEEP,SS_TSR_N);
	TSR_DIR<=ss_unpack(TSR_CDIR,SS_TSR_KEEP,SS_TSR_IDLE,6);
end rtl;
