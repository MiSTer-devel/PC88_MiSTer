-- Copyright (C) 2026 Yoshiaki Okuyama
-- SPDX-License-Identifier: GPL-2.0-or-later
--
-- The save-state words of the machine: one region per part instance, from its base. The word
-- at the base is the part's version. A number is never moved or used again. ss_index.vh holds
-- the same table for ss_ctl: the two must agree.

library IEEE;
use IEEE.std_logic_1164.all;

package ss_index_pkg is
	constant SS_WORDS		:natural	:=1024;

	-- A region X: SS_X its base (the version word), SS_X_W its words with the version word,
	-- SS_X_C the clock of its words (0 rclk, 1 clk21m)

	-- the CPUs (ss_vec, 188 bits: REG and REGX of T80a_ce, then the register file, 4 words from +4 through
	-- its ports (ss_t80rf)). NMI_n is tied to '1' for both, so NMICycle and NMI_s (bits 129, 130) are 0 and
	-- OldNMI_n (131) is 1 in every run: their bits carry and load those values (PC88MiSTer.vhd, SUBunitsMiSTer.vhd)
	constant SS_CPU_MAIN	:natural	:=16;
	constant SS_CPU_MAIN_W	:natural	:=8;
	constant SS_CPU_MAIN_C	:natural	:=0;
	constant SS_CPU_SUB		:natural	:=24;
	constant SS_CPU_SUB_W	:natural	:=8;
	constant SS_CPU_SUB_C	:natural	:=0;
	-- the 8251 (ss_vec, 140 bits). A load gives fereset and oereset the bit of pereset (42), and ltxcn and txce
	-- those of lrxcn and rxce (32-33, 29: TxCn and RxCn are both COM_clk), which always hold the same values;
	-- the words still carry the copies
	constant SS_USART		:natural	:=32;
	constant SS_USART_W		:natural	:=4;
	constant SS_USART_C		:natural	:=1;
	-- the calendar clock's serial side (ss_vec, 68 bits)
	constant SS_RTC			:natural	:=40;
	constant SS_RTC_W		:natural	:=3;
	constant SS_RTC_C		:natural	:=1;
	-- the interrupt controller (ss_vec, 71 bits). INT3n and INT5n-INT7n are tied to '1' and the mask bits 3-7 are
	-- written by nothing: the bits of those lines (INTbn, INTRQ, lINTbn), INTmsk(7 downto 3) and MSKCLR(7 downto 3)
	-- carry and load the values they hold in every run (SS_INTC_FIXM, SS_INTC_FIXV)
	constant SS_INTC		:natural	:=44;
	constant SS_INTC_W		:natural	:=3;
	constant SS_INTC_C		:natural	:=0;
	-- the interrupt lines into rclk (intsync, ss_vec, 13 bits)
	constant SS_INTS		:natural	:=48;
	constant SS_INTS_W		:natural	:=2;
	constant SS_INTS_C		:natural	:=1;
	-- the video side in CRTCP (ss_vec, 248 bits: VTIMING, TEXTSCR2, GRAPHSCR, rampalette and
	-- CRTCP's own registers; not the font RAMs and the line buffers, nor what makes only the
	-- picture). SS_CRT_N of them are in the words, saved only in the window of ss_vwin: see the end
	constant SS_CRT			:natural	:=320;
	constant SS_CRT_W		:natural	:=5;
	constant SS_CRT_C		:natural	:=0;
	-- the CRTC's registers (CRTCREGS, ss_vec, 113 bits)
	constant SS_CREG		:natural	:=336;
	constant SS_CREG_W		:natural	:=3;
	constant SS_CREG_C		:natural	:=0;
	-- the DMA channel registers and channel 2 as it moves (TDMAREGS, ss_vec, 367 bits: SS_TDMA_N of them, see
	-- the end)
	constant SS_TDMA		:natural	:=344;
	constant SS_TDMA_W		:natural	:=5;
	constant SS_TDMA_C		:natural	:=0;
	-- the graphics ALU's last read (GraphALU, ss_vec, 24 bits)
	constant SS_GALU		:natural	:=352;
	constant SS_GALU_W		:natural	:=2;
	constant SS_GALU_C		:natural	:=0;
	-- the text DMA (TRAMCONV, ss_vec, 1935 bits: SS_TCNV_N of them, see the end). The text RAM it writes and the
	-- attribute at each row start (ATRK) are memory areas; row 0's copy of it and the pending write are in the words
	constant SS_TCNV		:natural	:=608;
	constant SS_TCNV_W		:natural	:=15;
	constant SS_TCNV_C		:natural	:=0;
	-- the 8255 between the CPUs: the main side (PPIFD) and the sub side (in SUBunitsMiSTer)
	-- (ss_vec, 61 bits each)
	constant SS_PPIM		:natural	:=376;
	constant SS_PPIM_W		:natural	:=2;
	constant SS_PPIM_C		:natural	:=0;
	constant SS_PPIS		:natural	:=380;
	constant SS_PPIS_W		:natural	:=2;
	constant SS_PPIS_C		:natural	:=0;
	-- the wait models (FMWAIT, TRAMWAIT, KNJWAIT, M1WAIT, MEMWAIT, GVSWAIT, GVWQ, GVWAIT from bit 0, joined at
	-- the top, then JISW (KNJWAIT of the dictionary ROM); ss_vec, 107 bits; 20-23 are 0)
	constant SS_WAIT		:natural	:=384;
	constant SS_WAIT_W		:natural	:=3;
	constant SS_WAIT_C		:natural	:=0;
	-- the I/O latches (IO_WRS at 10h, 30h, 31h, IO_RWS at 32h, 33h, IO_WRS at 34h, 35h, 40h, 53h,
	-- AAh from bit 0, joined at the top; ss_vec, 106 bits)
	constant SS_IOL			:natural	:=388;
	constant SS_IOL_W		:natural	:=3;
	constant SS_IOL_C		:natural	:=0;
	-- the main memory map's latches (memorymaps, then RAMFILL's RAM type, EXTTYPE, at 29-30; ss_vec, 31 bits)
	constant SS_MMAP		:natural	:=392;
	constant SS_MMAP_W		:natural	:=2;
	constant SS_MMAP_C		:natural	:=0;
	-- the kanji ROM address latches (KANJIROM KNJ1 then KNJ2, joined at the top; ss_vec, 32 bits)
	constant SS_KNJ			:natural	:=396;
	constant SS_KNJ_W		:natural	:=2;
	constant SS_KNJ_C		:natural	:=0;
	-- the posted write to the SDRAM port (WRPOST, ss_vec, 79 bits with RAMAWIDTH 24). No address of the map has
	-- bit 20 or 23 (addressmap_MiSTer_pkg, memorymaps, trammaps, ramfill): padr(20), padr(23) (bits 41, 44) carry
	-- and load 0
	constant SS_WRP			:natural	:=400;
	constant SS_WRP_W		:natural	:=3;
	constant SS_WRP_C		:natural	:=0;
	-- the top's own registers on rclk (PC88MiSTer.vhd: topr_reg; ss_vec, 15 bits: SS_TOPR_N of them, see the end)
	constant SS_TOPR		:natural	:=404;
	constant SS_TOPR_W		:natural	:=2;
	constant SS_TOPR_C		:natural	:=0;
	-- the OSD settings crossing to rclk (CFGX, cdc_hs): side A on clk21m (ss_vec, 18 bits) and
	-- side B on rclk (ss_vec, 19 bits)
	constant SS_CFGA		:natural	:=412;
	constant SS_CFGA_W		:natural	:=2;
	constant SS_CFGA_C		:natural	:=1;
	constant SS_CFGB		:natural	:=416;
	constant SS_CFGB_W		:natural	:=2;
	constant SS_CFGB_C		:natural	:=0;
	-- the top's clk21m parts with a phase the CPU sees: the 600Hz timer (TIMP600, sftclk) and the
	-- 8251 clock divider (COMB, clkdiv), then RAMTYPECTL's RAM type at 38-39 (so the next reset
	-- fills the RAM again only when the OSD has another type); ss_vec, 40 bits. TIMP600 has sel "0", so its selcounter (bit 25) is 0
	-- in every run: it carries and loads 0
	constant SS_TOPC		:natural	:=420;
	constant SS_TOPC_W		:natural	:=2;
	constant SS_TOPC_C		:natural	:=1;
	-- the side of the SDRAM controller that takes the requests (sdramcde0cvDEMU2: their registers, the
	-- read data and the CPU clock shifts; the engine runs on; ss_vec, 6*RAMAWIDTH+266 = 410 bits)
	constant SS_SDR			:natural	:=424;
	constant SS_SDR_W		:natural	:=4;
	constant SS_SDR_C		:natural	:=0;
	-- (saved only while quiet: no job, no wait, no request pending or starting, SS_QUIET; the jobs
	-- and the waits of the CPUs and the video side are 0 then, the other waits, the edge detectors and the address
	-- and write data latches (the CPU's write data is kept all the same) are set again before they are read, and the sub CPU's side never moves (its lines are tied off): only the bits of
	-- SS_SDR_KEEP are in the words (with the refresh count, which counts down while quiet too), the
	-- others take the value of ss_sdr_idle, VIDADRb's top bits those of its area: PC88MiSTer.vhd)
	constant SS_SDR_N		:natural	:=161;
	constant SS_SDR_KEEP	:std_logic_vector(411 downto 0):=
		x"0000000000000000000000000000000000001FFFFFFFFFFFFFFF80003FFFFFFFFFFFFFFFFFFFC000000000003FFFC0000000380";
	-- the bridges of the clk21m clients to the SDRAM controller (sdrbridge FDEB, FECB, SNDB, then the
	-- ACK synchronizers, on clk21m; ss_vec, 3*(2*RAMAWIDTH+39)+6 = 267 bits) and their REQ
	-- synchronizers (rclk; ss_vec, 6 bits)
	constant SS_BRG			:natural	:=432;
	constant SS_BRG_W		:natural	:=3;
	constant SS_BRG_C		:natural	:=1;
	-- (saved only while each bridge is quiet: not busy, its client's RD and WR low and, for FDEB, the
	-- address its last read was for: of a bridge only REQb, the read data and FDEB's ADRb are in the
	-- words, with the ACK synchronizers; the others are 0 then or loaded again before they are read)
	constant SS_BRG_N		:natural	:=81;
	constant SS_BRG_KEEP	:std_logic_vector(267 downto 0):=
		x"7E000000000001FFFE000004000000000003FFFC000008000007FFFFFFFFF800001";
	constant SS_BRQ			:natural	:=440;
	constant SS_BRQ_W		:natural	:=2;
	constant SS_BRQ_C		:natural	:=0;
	-- the top's synchronizers inside the machine: BRQs (the text DMA's bus request), DCDs (the tape's
	-- DCD), CDIs (the calendar's data) on rclk (ss_vec, 6 bits: SS_TSR_N of them, see the end);
	-- RTCSTBs and RTCCKs (the calendar's strobe and clock) on clk21m (ss_vec, 4 bits)
	constant SS_TSR			:natural	:=444;
	constant SS_TSR_W		:natural	:=2;
	constant SS_TSR_C		:natural	:=0;
	constant SS_TSC			:natural	:=448;
	constant SS_TSC_W		:natural	:=2;
	constant SS_TSC_C		:natural	:=1;
	-- the mouse (ps2mouse) and its strobe synchronizer MSTBs (clk21m; ss_vec, 68 bits)
	constant SS_MOU			:natural	:=452;
	constant SS_MOU_W		:natural	:=3;
	constant SS_MOU_C		:natural	:=1;
	-- the read registers of the RAMs on rclk: TRAM, TVRAM (TEXTRAM ra_a, ra_b) and the sub CPU memory
	-- (SUBMEM romra, ramra, selrom, selram); their contents are copied apart (ss_vec, 81 bits)
	constant SS_RMA			:natural	:=456;
	constant SS_RMA_W		:natural	:=3;
	constant SS_RMA_C		:natural	:=0;
	-- the rest of the sub CPU side on rclk (SUBunitsMiSTer: M1WAIT, IO_WRS at F4h and F8h, IO_DETAC at
	-- F8h, INTSUB, and the FDC port's cclk side; ss_vec, 68 bits)
	constant SS_SUBR		:natural	:=460;
	constant SS_SUBR_W		:natural	:=3;
	constant SS_SUBR_C		:natural	:=0;
	-- the small parts of the sub CPU board on clk21m (SUBunitsMiSTer: the motor spin-up counts, FDCBUSY,
	-- MTsave x2, the half-ms tick of FDtiming, four synchronizers, FECcont, the FDC port's fclk side;
	-- ss_vec, 198 bits). A load leaves FECcont (138-155, the image's track buffer mover) as it is
	constant SS_SUBC		:natural	:=464;
	constant SS_SUBC_W		:natural	:=4;
	constant SS_SUBC_C		:natural	:=1;
	-- Not in the words:
	-- - the bits of the half-ms tick's count above its range (119-128: the register is 14 bits wide with this
	--   SYSCLK, maxlen sysclk/2-1): 0 in REG, and 0 loads the same count
	-- - FECcont (138-155), which a load leaves as it is
	-- - b_validb of the FDC port's tcs (193): cdc_hs sets and clears it with bget (191), and a load gives it that
	--   bit. In every cdc_hs b_validb loads bget's bit; the regions without KEEP still carry the copy
	constant SS_SUBC_N		:natural	:=169;
	constant SS_SUBC_KEEP	:std_logic_vector(197 downto 0):="11" &
		x"DFFFFFFFFF00003FE007FFFFFFFFFFFFFFFFFFFFFFFFFFFFF";
	constant SS_SUBC_LOAD	:std_logic_vector(197 downto 0):="11" &
		x"FFFFFFFFFF00003FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF";
	constant SS_SUBC_IDLE	:std_logic_vector(197 downto 0):="00" & x"0000000000000000000000000000000000000000000000000";
	-- the FDC (FDCs: its registers, then its parts: the filters, the clock transfers, the seek and
	-- head controls, the CRC, the FM and MFM (de)modulators, the ready detector, the extenders;
	-- clk21m; ss_vec, 1956 bits)
	constant SS_FDC			:natural	:=472;
	constant SS_FDC_W		:natural	:=15;
	constant SS_FDC_C		:natural	:=1;
	-- A save waits until the FDC runs no command, seeks no drive, its write modulators send nothing and
	-- its write gate has been off for 7 clocks (SSIDLE). Every bit is in the words (SS_FDC_KEEP) but:
	-- - the write modulators FMM (1668-1734) and MFMM (1735-1800, all but lastlsb): QUIET says nxtemp 1,
	--   bitcount 0, txend 1, which make writeen, getnext and bitout 0, and cursft and nxtsft are loaded
	--   before they are read (IDLE: the reset values)
	-- - the bits of integer registers above their range: a register of an integer range is as wide as the range, the
	--   bits above are 0 in REG, and 0 there loads the same value (the CRC's COUNT, 0 to 8, above bit 3 too; in the
	--   read demodulators FMD and MFMD, 1276-1635, those of lencount, curwidth and synccount; those of resdcnt and
	--   of sgen's count). The widths follow from SYSCLK and the generic maps
	-- - the write extenders wbext and weext (1835-1898: SSIDLE waits for both outputs to be 0, and an output 0
	--   holds the count 0) and execstate (183-188), which SSIDLE says is es_idle (0)
	-- - bits 0 and 1 of the 14 clktx (621-662), txpend and txdone, which no register drives with oneclk
	--   (SUBunitsMiSTer) and no register takes back
	-- - the DMA side (DMARDx, DMAWRx, lDMAWR, lDMARD 13-16, lDMARDx, lDMAWRx 175-178, DMARDxf, DMAWRxf 181-182:
	--   DACKn is tied to '1' in SUBunitsMiSTer, so they are 0), bit 7 of each drive's ST0 (sisst0 372, 380, 388,
	--   396: IC is only set to 00 or 01) and PCN (sispcn 404, 412, 420, 428: the head positions are 0 to maxtrack,
	--   85), and bit 1 of nturns (438: it is only set to 0 and 1), IDLE 0. (sisPCNl(7), 170, is 0 too, but has no
	--   reset: kept)
	-- - the registers that always hold the value of another, which a load gives them: SISclr (162, that of DxBclr,
	--   158), setR and setN (262, 265: setC's, 258), DxBclrd (550: SISclrd's, 433) and sqnr (330-333: readyv, a
	--   constant, of the drive numbers sqdrv, 318-325)
	constant SS_FDC_N		:natural	:=857;
	constant SS_FDC_KEEP	:std_logic_vector(1955 downto 0):=
		x"C0000007FFFFFF8000000000000000000007FFE00000000000000000000000000000000080007FFF8000000FFFFFFFFFFFF8000003FF000000FE000001FFF800" &
		x"0000FFFFFFFFFFFFE0000007F000001FE000003FFFF8000001FFF000000FFF0000003FFE000001FFE0000007FFC000003FFC000000FFF8000007FFFFFF800000" &
		x"07FF000000FE000001FC000003F8000007F000000FE000001FC000003F8000007FFC9249249249F800007FF00000FFFBFE00001FFFFE0001FFFF00000003FEFE" &
		x"FEFEFEFEFEFEFE0000001C3FFFFFFFFFFFFFFFDBFFFFFFFFFFFFFFFFFE0187FFBFFF8000001FFFFFFFFFFFFFFFFFFFFFFFFFE1FFF";
	constant SS_FDC_IDLE	:std_logic_vector(1955 downto 0):=
		x"000000000000000000000000000000000000001000000007FFF0000C00000001FFFC000100000000000000000000000000000000000000000000000000000000" &
		x"00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" &
		x"00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" &
		x"000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000";
	-- the disk emulator (diskemu_mister: its registers and variables, then wrotecont, the CRC and
	-- FDemu with its parts; clk21m; 4127 bits). A save waits until it loads or writes back no image
	-- (SSIDLE, held two clocks; ss_ctl refuses otherwise). The images are not in the save, so a load gives only
	-- the drive mechanics (SS_DEMU_LOAD): the head positions (FDemu's curtrack0/1, lSTEPn, settle and xstop of
	-- drives 0 and 1, tcnt; diskemu_mister's fdtrk1/2 and headpos), the rotation (txwr, curpos, tpos, ltsel,
	-- rebase, idxmask, lidxz) and the read side (wsftfm, wsftmfm, fmtx, mfmtx, wdatext). Every other bit keeps
	-- the value it has, as the image does: the load writes them their own REG. The write protect lookup (wpsel,
	-- wpselq, wpq, wpval, ovlwpb) and FDemu's fdenbl and l1fdenable are not even held: when a load lets go they
	-- follow the heads and the drive it selected.
	-- Of the drive mechanics these are not in the words (SS_DEMU_KEEP), and a load gives them SS_DEMU_IDLE:
	-- - the bits of integer registers above their range, 0
	-- - FDemu's second lSTEPn (3488: the first's, 3208) and bits 1, 3, 5, 7 and 13 of its fmmod's nxtsft (3557,
	--   3559, 3561, 3563, 3569: those of bits 15 and 11, 3571 and 3567), which always hold the value of another
	-- - bit 0 of FDemu's wsftfm count (3491: it starts at 256 and moves by 256 and by bitlenrf, which is
	--   cellf4000 or cellf2000, both even with the SYSCLK of the core; an assert in FDemu checks it)
	constant SS_DEMU		:natural	:=504;
	constant SS_DEMU_W		:natural	:=5;
	constant SS_DEMU_C		:natural	:=1;
	constant SS_DEMU_N		:natural	:=249;
	constant SS_DEMU_KEEP	:std_logic_vector(4127 downto 0):=
		x"0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000010000000F8000000FFFFFFFFFE0" &
		x"000003FFFFFDF55C0003FFFC0003FFF600000FFE000000000000000000000FF000001FE000000000000000000003FF000007FF00003FFF000000000000000FFF" &
		x"FFFFFFF80000000000000000000000000000000000000FFFFFFFFC00000000000000000000000000000000000000000000000000000000000000000000000000" &
		x"00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" &
		x"00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" &
		x"00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" &
		x"00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" &
		x"00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" &
		x"00000000";
	-- the bits a load writes (the rest keep the value they have: ss_load_a)
	constant SS_DEMU_LOAD	:std_logic_vector(4127 downto 0):=
		x"000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001FFFFFFFFFFFFFFFFFFFFFFFFFF" &
		x"FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFE0000000000000007FFFFFFFFFFFFFFE0000000000000007FFFFFFFFFFFFFFF00003FFF000000000000000FFF" &
		x"FFFFFFF80000000000000000000000000000000000000FFFFFFFFC00000000000000000000000000000000000000000000000000000000000000000000000000" &
		x"00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" &
		x"00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" &
		x"00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" &
		x"00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" &
		x"00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" &
		x"00000000";
	constant SS_DEMU_IDLE	:std_logic_vector(4127 downto 0):=
		x"00000000000000000000000000000000000000000000000000000004000000000000000000000000000000000000000000004000000000000000000000000000" &
		x"00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" &
		x"0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000007F" &
		x"FFFFFF80000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" &
		x"00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" &
		x"00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" &
		x"00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" &
		x"00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" &
		x"00000000";
	-- The tape is not in the save: it only pauses while the machine is held
	-- the sound chips (opn_ss): the internal OPN and the board OPNA
	constant SS_OPN			:natural	:=64;
	constant SS_OPN_W		:natural	:=63;
	constant SS_OPN_C		:natural	:=1;
	constant SS_OPNA		:natural	:=192;
	constant SS_OPNA_W		:natural	:=106;
	constant SS_OPNA_C		:natural	:=1;

	-- The memory areas: the contents of the block RAMs, copied through the memory port of ss_ctl
	-- apart from the words. An area X: SS_MA_X its id (MS_ID of its wrapper, below 255), SS_MA_X_V
	-- its version (raised when the meaning of its words changes) and SS_MA_X_N its length in 16-bit
	-- words (the depth of the RAM, 1 to 65536). ss_index.vh holds the same list for ss_ctl.
	-- the text RAM (TRAM, 4096 x 8), the text VRAM (TVRAM, 16384 x 9) and the sub CPU RAM (SUBMEM's RAM at
	-- 4000h-7FFFh, 16384 x 8; its ROM is the loader's and is not copied)
	constant SS_MA_TRAM		:natural	:=0;
	constant SS_MA_TRAM_V	:natural	:=1;
	constant SS_MA_TRAM_N	:natural	:=4096;
	constant SS_MA_TVRAM	:natural	:=1;
	constant SS_MA_TVRAM_V	:natural	:=2;
	constant SS_MA_TVRAM_N	:natural	:=16384;
	constant SS_MA_SUBRAM	:natural	:=2;
	constant SS_MA_SUBRAM_V	:natural	:=1;
	constant SS_MA_SUBRAM_N	:natural	:=16384;
	-- TRAMCONV's row buffers (PBUF, 512 x 8: the two rows read again after a stop), then from 512 the
	-- attribute at each row start (ATRK, 64 x 7)
	constant SS_MA_PBUF		:natural	:=8;
	constant SS_MA_PBUF_V	:natural	:=2;
	constant SS_MA_PBUF_N	:natural	:=576;

	-- The video side is saved only in a window of the vertical retrace (ss_vwin.vhd, a save waits for it):
	-- of CRT, TCNV, TDMA, TOPR and TSR only the SS_X_N bits of SS_X_KEEP are in the words, the others
	-- load SS_X_IDLE or a value ss_vwin makes from what is saved.
	-- CRT: not aVRET's bits 9 and 10 (19, 232: it is at most 256); bits 2-1 of each of the palette's background
	--   R, G, B (221-222, 224-225, 227-228: always their bit 0, and a load gives them that bit); bit 10 of
	--   vcounter and VCOUNTo (229-230: L); 99-103 (always 0). GRAPHSCR's BUFCNT (130-136) is kept: idle it is
	--   the bytes a line reads less one.
	-- TCNV: not ATRCARRY's bits 6 and 8 (186, 188: it takes CURATR's with those bits 0) and SDSTADR's bits 0-4
	--   (1236-1240: it moves by rows of 160 bytes), IDLE 0; bit 10 of RASTER (1263) and REQLINE (1272), bit 18 of
	--   TSr..TSok (1264-1267) and bits 12-13 of TVRAM_ADR_q (1303-1304), which ss_vwin makes; PBQ (1789-1796: 0 in
	--   REG, read again from PBRA each clock). Of ATRK's bits (665-839, 1309-1581) only 665-685, row 0's copy and
	--   the pending write: the rows are in the memory area SS_MA_PBUF.
	--   Of what moves the V1S rows (0-45) only brp (0), the 8257's clock at 8MHz. The window waits for no byte
	--   under way (brst, 7-8) and no next row being moved (PRX, 21); then BFGO and BFD are 0, BRQ is high, BFGT,
	--   lBFGT and BFDN are alike (only whether they differ is read), the counts of CPU T (brt, brk, brg, rqc) are
	--   at their ends before the next request, and prw, PRL, PRC, PRF, PRS, PRLP, PRNO and waitcount are set by the
	--   next row before they are read.
	-- TDMA: not MEN2 (168): it takes DAT(2) of the same writes as TDMAEN (132), and a load sets it from that bit. Of
	--   the bits from 323 up only SPX (366): the others (CC0's bit 14, BBURST, CCW, SGF, C3W, SP1M, SP1A) are used
	--   only while a row moves (BUSY, 175, is 0 in the window), IDLE 0.
	constant SS_CRT_N	:natural	:=203;
	constant SS_CRT_KEEP	:std_logic_vector(247 downto 0):=
		x"FFFE849FFFFFFFFFFFFFFFFFFFFFFDFFF8FF04FFC003FF003FFF3FFFF7FFFF";
	constant SS_CRT_IDLE	:std_logic_vector(247 downto 0):=
		x"00000000000000000000000000000000000000000000000000000000000000";
	constant SS_TCNV_N	:natural	:=855;
	constant SS_TCNV_KEEP	:std_logic_vector(1934 downto 0):=
		"111" & x"FFC000FFFFFFFFFFFFFE0000001FFFFFFE01FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFC00000000000000000000000000000000000000000000000000000000000000000001E7FFFFFFEF07FFFFE0000000001FFFFFFFFFFFFFFFF8000003FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFE601000000000000000000000000000000000000003FFFFE0000000000000000000000000001FFFFFFFFFEE43FFC0000000000000000000000000000000001FFBE8000000000000000000007FFFF00002067C06BFFF83FFFFFE60000000000000000000000000000000001";
	constant SS_TCNV_IDLE	:std_logic_vector(1934 downto 0):=
		"000" & x"000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000C00000000000000000000000000000000000000001000800000000000000000000006000000800000000000000000000000000000000000000000000000000";
	constant SS_TDMA_N	:natural	:=216;
	constant SS_TDMA_KEEP	:std_logic_vector(366 downto 0):=
		"100" & x"00000000000FFFFFFFFFF800000000000000000000000007EFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF";
	constant SS_TDMA_IDLE	:std_logic_vector(366 downto 0):=
		"000" & x"0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000";
	constant SS_TOPR_N	:natural	:=13;
	constant SS_TOPR_KEEP	:std_logic_vector(14 downto 0):=
		"111" & x"FFC";
	constant SS_TOPR_IDLE	:std_logic_vector(14 downto 0):=
		"000" & x"002";
	constant SS_TSR_N	:natural	:=4;
	constant SS_TSR_KEEP	:std_logic_vector(5 downto 0):=
		"11" & x"C";
	constant SS_TSR_IDLE	:std_logic_vector(5 downto 0):=
		"00" & x"3";

	-- the interrupt controller's bits that hold one value in every run (see SS_INTC), and that value
	constant SS_INTC_FIXM	:std_logic_vector(70 downto 0):=(3|5|6|7|12|14|15|16|20|22|23|24|45|46|47|48|49|65|66|67|68|69=>'1',others=>'0');
	constant SS_INTC_FIXV	:std_logic_vector(70 downto 0):=(3|5|6|7|20|22|23|24|45|46|47|48|49=>'1',others=>'0');

	-- r with the bits where m is 1 taken from v: a part's REG and DIR with the bits its logic holds at one value
	-- replaced by that value, so that synthesis can see they do not change
	function ss_fix(r, m, v :std_logic_vector) return std_logic_vector;
	-- the bits of r where keep is 1, from bit 0 (n of them)
	function ss_pack(r, keep :std_logic_vector; n :natural) return std_logic_vector;
	-- r'length bits: where keep is 1 the next bit of c from bit 0, elsewhere the bit of idle
	function ss_unpack(c, keep, idle :std_logic_vector; w :natural) return std_logic_vector;
	-- what a load writes: d where load is 1, elsewhere cur (the part's own REG, so those bits keep their value)
	function ss_load_a(d, cur, load :std_logic_vector) return std_logic_vector;
	-- the value a load gives the bits of the SDRAM controller's REG (410 bits) that are not in the words:
	-- 0 (the refresh count, bits 42 to 49, is in the words since #297)
	function ss_sdr_idle return std_logic_vector;
end ss_index_pkg;

package body ss_index_pkg is
	function ss_pack(r, keep :std_logic_vector; n :natural) return std_logic_vector is
		variable rr	:std_logic_vector(r'length-1 downto 0):=r;
		variable kk	:std_logic_vector(keep'length-1 downto 0):=keep;
		variable v	:std_logic_vector(n-1 downto 0):=(others=>'0');
		variable k	:natural:=0;
	begin
		for j in 0 to r'length-1 loop
			if(kk(j)='1')then
				v(k):=rr(j); k:=k+1;
			end if;
		end loop;
		return v;
	end ss_pack;

	function ss_fix(r, m, v :std_logic_vector) return std_logic_vector is
		variable rr	:std_logic_vector(r'length-1 downto 0):=r;
		variable mm	:std_logic_vector(m'length-1 downto 0):=m;
		variable vv	:std_logic_vector(v'length-1 downto 0):=v;
	begin
		for j in 0 to r'length-1 loop
			if(mm(j)='1')then
				rr(j):=vv(j);
			end if;
		end loop;
		return rr;
	end ss_fix;

	function ss_unpack(c, keep, idle :std_logic_vector; w :natural) return std_logic_vector is
		variable cc	:std_logic_vector(c'length-1 downto 0):=c;
		variable kk	:std_logic_vector(keep'length-1 downto 0):=keep;
		variable ii	:std_logic_vector(idle'length-1 downto 0):=idle;
		variable v	:std_logic_vector(w-1 downto 0);
		variable k	:natural:=0;
	begin
		for j in 0 to w-1 loop
			if(kk(j)='1')then
				v(j):=cc(k); k:=k+1;
			else
				v(j):=ii(j);
			end if;
		end loop;
		return v;
	end ss_unpack;

	function ss_load_a(d, cur, load :std_logic_vector) return std_logic_vector is
		variable dn	:std_logic_vector(d'length-1 downto 0):=d;
		variable cn	:std_logic_vector(d'length-1 downto 0):=cur;
		variable ln	:std_logic_vector(load'length-1 downto 0):=load;
		variable v	:std_logic_vector(d'length-1 downto 0);
	begin
		for i in 0 to d'length-1 loop
			if(ln(i)='1')then v(i):=dn(i); else v(i):=cn(i); end if;
		end loop;
		return v;
	end ss_load_a;

	function ss_sdr_idle return std_logic_vector is
		variable v	:std_logic_vector(409 downto 0):=(others=>'0');
	begin
		return v;
	end ss_sdr_idle;
end package body ss_index_pkg;
