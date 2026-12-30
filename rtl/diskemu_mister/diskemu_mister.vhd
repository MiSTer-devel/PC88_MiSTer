LIBRARY	IEEE;
USE	IEEE.STD_LOGIC_1164.ALL;
USE	IEEE.STD_LOGIC_UNSIGNED.ALL;
USE	IEEE.NUMERIC_STD.ALL;

entity diskemu_mister is
generic(
	fclkfreq		:integer	:=30000;
	sclkfreq		:integer	:=10000;
	fdwait	:integer	:=10;
	sramuse	:boolean	:=true;		-- false: no SRAM image (sram_ld and sram_st unused), no buffer
	sasiuse	:boolean	:=true		-- false: no SASI (its bus inputs are tied off)
);
port(

--SASI
	sasi_din	:in std_logic_vector(7 downto 0)	:=(others=>'0');
	sasi_dout:out std_logic_vector(7 downto 0);
	sasi_sel	:in std_logic						:='0';
	sasi_bsy	:out std_logic;
	sasi_req	:out std_logic;
	sasi_ack	:in std_logic						:='0';
	sasi_io	:out std_logic;
	sasi_cd	:out std_logic;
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
	mist_held		:in std_logic_vector(1 downto 0)	:="00";	-- a drive has a mount notice still to come ('1' up to the clock after the notice): no write-back of either starts

	mist_lba		:out std_logic_vector(31 downto 0);
	mist_rd		:out std_logic_vector(3 downto 0);
	mist_wr		:out std_logic_vector(3 downto 0);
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

	-- save and restore: while HOLD is '1' every register keeps its value; REG has them all
	-- (the layout is in REG<= below), and DIRSet loads DIR back. Not so for the write protection of the
	-- tracks at the heads (REG bits 2924 to 2933): it is looked up again all the time, also while HOLD is
	-- '1', and follows a load within 6 clocks. FDemu has more of these. sasidev, sasi_cap and sramcont are
	-- not in REG. A mount notice is not taken while HOLD is '1'
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(4127-1 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(4127-1 downto 0)	:=(others=>'0');
	-- '1' while no image is being loaded or written back (and no SASI or SRAM transfer). The track table
	-- and the scan's tables are then not needed: a transfer reads them again first. The buffers (sectbuf,
	-- fecbuf) can still hold words to write, and ovlram goes with the images: a restore that leaves the
	-- images alone must load the registers of the images and of these buffers (wrote_ss, cur_lba,
	-- wrote_ss2, curfbhaddr and so on) with their own value from REG, not with the saved one
	SSIDLE	:out std_logic;
	SSWRIDLE	:out std_logic;	-- '1' while the emulated drives have nothing of a write left to put in an image
	-- the drives, two bits each (drive 1, then 0): high density image and high density writes; a 2DD/2HD
	-- image (bits 3 and 2); an image in the drive (bits 1 and 0; without one the other bits mean nothing)
	SSDK	:out std_logic_vector(7 downto 0);
	-- what tells the disk in each drive (drive 1 in the top half; 0 without one, SSDK says if there is one) from another: made of the
	-- name in its image and the CRCs of the IDs and data of track 0, taken as they are loaded and written back
	-- (a load leaves out the data of a sector longer than the track)
	SSSIG	:out std_logic_vector(31 downto 0)
);
end diskemu_mister;

architecture rtl of diskemu_mister is

type emustate_t is (
	es_IDLE,
	es_fload0,
	es_fload1,
	es_fsave0,
	es_fsave1,
	es_sasi,
	es_sload,
	es_ssave
);
signal	emustate	:emustate_t;

type fdstate_t is (
	fs_idle,
	fs_loadtbl0,
	fs_loadtbl1,
	fs_loadmode,
	fs_loadshead,
	fs_loadsheadw,
	fs_loadsectorsl,
	fs_loadsectorsh,
	fs_psinit,
	fs_psden,
	fs_pslenl,
	fs_pslenh,
	fs_psadd,
	fs_pschk,
	fs_gap0,
	fs_syncp,
	fs_am0,
	fs_am1,
	fs_gap1,
	fs_synci,
	fs_iam0,
	fs_iam1,
	fs_iam2,
	fs_C,
	fs_H,
	fs_R,
	fs_N,
	fs_crci0,
	fs_crci1,
	fs_ssizel,
	fs_ssizeh,
	fs_gap2,
	fs_syncd,
	fs_dam0,
	fs_dam1,
	fs_dam2,
	fs_dat,
	fs_crcd0,
	fs_crcd1,
	fs_gap3,
	fs_gap4,
	fs_nxtsector,
	fs_nxttrack,
	fs_scantrack,
	fs_scaniam,
	fs_crciam0,
	fs_crciam1,
	fs_crciam2,
	fs_stC,
	fs_stH,
	fs_stR,
	fs_stN,
	fs_chkicrch,
	fs_chkicrcl,
	fs_stmod,
	fs_stsectsizel,
	fs_stsectsizeh,
	fs_scandam,
	fs_crcdam0,
	fs_crcdam1,
	fs_crcdam2,
	fs_stdat,
	fs_chkdatcrc,
	fs_ststatus,
	fs_svmode,
	fs_svsize,
	fs_allot,
	fs_allotchk,
	fs_reloc,
	fs_phscan,
	fs_phclrw,
	fs_phnext,
	fs_relocw,
	fs_putgo,
	fs_savenexttrack,
	fs_ovs0,
	fs_ovs1,
	fs_ovs2,
	fs_ovm0,
	fs_ovm1,
	fs_ovm2,
	fs_ovm3,
	fs_ovm4,
	fs_ovm5,
	fs_ovm6,
	fs_ovm6s,
	fs_ovm7,
	fs_ovi0,
	fs_ovi1s,
	fs_ovi1,
	fs_ovi2,
	fs_ovi3,
	fs_ovi4,
	fs_ovi5,
	fs_ovn0,
	fs_ovn1,
	fs_ovres,
	fs_pl0,
	fs_plh0,
	fs_plh1,
	fs_plh2,
	fs_plh3,
	fs_plh4,
	fs_plh5,
	fs_plh6,
	fs_plh7,
	fs_plf0,
	fs_plf1,
	fs_plf2,
	fs_plf2b,
	fs_plf3,
	fs_pls0,
	fs_pls1,
	fs_plf6,
	fs_plr0,
	fs_plr1,
	fs_plr2,
	fs_plf8,
	fs_plend,
	fs_plfill,
	fs_saveend
);
signal	fdstate	:fdstate_t;

constant allzero	:std_logic_vector(63 downto 0)	:=(others=>'0');

signal	storef0	:std_logic;
signal	storef1	:std_logic;
signal	fddone	:std_logic;
signal	sasidone :std_logic;
signal	sramdone :std_logic;
signal	proc_begin	:std_logic;

signal	lba_fdd	:std_logic_vector(31 downto 0);

signal	fec_curaddr	:std_logic_vector(31 downto 0);

constant bit_fd0	:integer	:=0;
constant bit_fd1	:integer	:=1;
constant bit_sasi	:integer	:=2;
constant bit_sram	:integer	:=3;

signal	wrprot	:std_logic_vector(1 downto 0);
signal	diskmode0	:std_logic_vector(1 downto 0);
signal	diskmode1	:std_logic_vector(1 downto 0);
signal	diskmode		:std_logic_vector(1 downto 0);
signal	ddmode			:std_logic;
signal	dstep0,dstep1	:std_logic;		-- 1: 2D image in the drive
signal	fde_wrmode	:std_logic_vector(7 downto 0);	-- the media mode of each drive (bit 1: the density written)
signal	fde_modeset	:std_logic_vector(1 downto 0);

-- signal	fde_wrote	:std_logic_vector(3 downto 0);

signal	tblramwr	:std_logic;
signal	tblramsel	:std_logic;

signal	tbladdr	:std_logic_vector(7 downto 0);
signal	haddr	:std_logic_vector(31 downto 0);

signal	sectwr		:std_logic;

signal	sbufaddr	:std_logic_vector(8 downto 0);
signal	sbufwr		:std_logic;

signal	trackno	:std_logic_vector(7 downto 0);
signal	track_curaddr	:std_logic_vector(13 downto 0);
signal	track_fmwords	:std_logic_vector(13 downto 0);
signal	scan_fmwords	:std_logic_vector(13 downto 0);
signal	tracklen	:std_logic_vector(31 downto 0);
signal	tracks		:std_logic_Vector(7 downto 0);

signal	img_curaddr	:std_logic_vector(31 downto 0);
signal	img_unit	:std_logic;
signal	img_addr	:std_logic_vector(31 downto 0);
signal	img_rd		:std_logic;
signal	img_wr		:std_logic;
signal	img_sync		:std_logic;
signal	img_busy	:std_logic;
signal	img_rddat	:std_logic_vector(7 downto 0);
signal	img_wrdat	:std_logic_vector(7 downto 0);

signal	cur_lba		:std_logic_vector(31 downto 0);
signal	cur_unit	:std_logic;

signal	trackaddr	:std_logic_vector(22 downto 0);
signal	trackwrdat	:std_logic_vector(15 downto 0);
signal	trackrddat	:std_logic_vector(15 downto 0);
signal	trackwr		:std_logic;
signal	trackrd		:std_logic;
signal	tracksync	:std_logic;
signal	trackbusy	:std_logic;
signal	curfbhaddr	:std_logic_vector(14 downto 0);
signal	fdsectwr		:std_logic;

signal	bytecount	:integer range 0 to 2047;
signal	mfm		:std_logic;
-- signal	mfm0		:std_logic;
-- signal	mfm1		:std_logic;
-- signal	mfm0m		:std_logic;
-- signal	mfm1m		:std_logic;
signal	numsect	:std_logic_vector(15 downto 0);
signal	sectcount:std_logic_vector(15 downto 0);
signal	cursecthead	:std_logic_vector(31 downto 0);
signal	nxtsecthead	:std_logic_vector(31 downto 0);
signal	disksize	:std_logic_vector(31 downto 0);
signal	disksize0	:std_logic_vector(31 downto 0);
signal	newlen	:std_logic_vector(31 downto 0);
signal	bound	:std_logic_vector(31 downto 0);
signal	idcnt	:integer range 0 to 4;
signal	allotidx	:std_logic_vector(7 downto 0);
signal	wbyte	:integer range 0 to 7;
signal	sizechg	:std_logic;
signal	phdone	:std_logic;
signal	fsize0	:std_logic_vector(31 downto 0);
signal	fsize1	:std_logic_vector(31 downto 0);
signal	scanlim	:std_logic_vector(31 downto 0);
signal	tracklenm	:std_logic_vector(31 downto 0);
signal	curfsize	:std_logic_vector(31 downto 0);
signal	svfsize	:std_logic_vector(31 downto 0);	-- fsize0 or fsize1, for the drive being saved
signal	svmount	:std_logic;
signal	relok	:std_logic;
signal	relfit	:std_logic;
signal	ssidle_c,ssidle_d	:std_logic;	-- idle now, and on the clock before (SSIDLE)
signal	sectlen	:std_logic_vector(15 downto 0);
--a long sector followed by sectors is laid out as on the real disk; the sectors behind it
--are placed where their ID marks appear inside its data, and the track keeps the normal turn
signal	ovl		:std_logic;	-- this track has such a long sector
signal	ovlseen	:std_logic;	-- a sector of 6144 bytes or more was seen in this track
--a sector of 4096 to 6143 bytes with a data CRC error is also taken as a long sector when sectors follow it,
--but only if the IDs of all of them are found in its data and no sector with a good CRC would be cut
--by the next one; otherwise the track is laid out as before
signal	ovlsmall	:std_logic;	-- the long sector is such a sector (less than 6144 bytes)
signal	fcnt	:integer range 0 to 64;	-- number of the d88 sectors behind it whose ID was found
signal	ovlkeep	:std_logic;	-- an earlier long sector of this track kept the no-write-back mark
signal	ovlcopy	:std_logic;	-- copying the long sector's data
signal	ovlimg	:std_logic_vector(31 downto 0);	-- image address of the long sector's data
signal	ovlstart	:std_logic_vector(13 downto 0);	-- track address of its first data byte
signal	ovllen	:std_logic_vector(15 downto 0);	-- size of the long sector's data
--IDs found in the long sector's data (prescan) and where the d88 sectors behind it go
--the tables are block RAMs, read one entry at a time (the read data comes 2 clocks after the address)
type ovtram_t is array(0 to 31) of std_logic_vector(45 downto 0);	-- C H R N & position of an ID found
type ovfpram_t is array(0 to 63) of std_logic_vector(14 downto 0);	-- placed & position of a d88 sector behind
type ovfhram_t is array(0 to 63) of std_logic_vector(23 downto 0);	-- image address of its header (below 16MB: ia24)
signal	tram	:ovtram_t;
signal	fpram	:ovfpram_t;
signal	fhram	:ovfhram_t;
--tracks with a long sector, per drive and track: not written back (the image keeps the long sector as it is)
type ovlram_t is array(0 to 511) of std_logic;
signal	ovlram	:ovlram_t:=(others=>'0');
-- (a copy written with it, so that each of its two reads is a RAM with one read port)
signal	ovlram_b	:ovlram_t:=(others=>'0');
-- ovl_q is the RAM read ovl_qr, except after a clock with DIRSet or HOLD: then the value loaded or kept
-- (ovl_ov), as the register it was (a read register a load or a hold overrides is not taken as a RAM output)
signal	ovl_qr,ovl_of,ovl_ov	:std_logic:='0';
signal	ovl_we	:std_logic;
signal	ovl_wd	:std_logic;
signal	ovl_q	:std_logic;
signal	sram_ldreqg, sram_streqg	:std_logic;
--the FDC's current track of each drive is such a track: writes to it are refused as write-protected.
--The marks of both sides of both drives at their head positions are looked up in turn, so a change of
--drive or side selects the right one at once (SENSE DRIVE STATUS takes ST3 one clock after it)
signal	ddm	:std_logic_vector(1 downto 0);	-- 2DD/2HD image in the drive (one track per head step)
signal	fdtrk1,fdtrk2	:std_logic_vector(9 downto 0);
signal	sig0,sig1	:std_logic_vector(15 downto 0);	-- SSSIG of each drive (these four are not in REG: they go with the images)
signal	sigw	:std_logic_vector(15 downto 0);	-- the one being made
signal	sigup	:std_logic;	-- a write-back that writes track 0
type headpos_t is array(0 to 1) of std_logic_vector(6 downto 0);
signal	headpos	:headpos_t:=(others=>(others=>'1'));	-- head position of each drive, as last selected
signal	wpsel,wpselq	:std_logic_vector(1 downto 0):="00";	-- drive & side looked up now / one clock ago
signal	wpval	:std_logic;
signal	wpq		:std_logic;
signal	wp_ra	:std_logic_vector(8 downto 0);	-- the row of ovlram looked up for wpsel (one read port)
signal	ovlwpb	:std_logic_vector(3 downto 0):=(others=>'0');	-- index drive & side
signal	ovlwp	:std_logic_vector(1 downto 0);	-- of the side selected now, per drive
signal	t_we,fp_we,fh_we	:std_logic;
signal	t_wa,t_ra	:std_logic_vector(4 downto 0);
signal	fp_wa,fp_ra,fh_wa,fh_ra	:std_logic_vector(5 downto 0);
signal	t_wd,t_q	:std_logic_vector(45 downto 0);
signal	fp_wd,fp_q	:std_logic_vector(14 downto 0);
signal	fh_wd,fh_q	:std_logic_vector(31 downto 0);
signal	prevok	:std_logic;
signal	ovacc	:std_logic_vector(20 downto 0);	-- at most 16383 + 65*16383
--(the signals below are also the scan of the planned track, fs_pl*: tn the marks found, soff and sr the scan, mj and mq the sectors, mk a mark;
--see mhead)
signal	tn		:integer range 0 to 64;
signal	fn		:integer range 0 to 64;
signal	fany	:std_logic;
signal	sr		:std_logic_vector(63 downto 0);
signal	sbyte	:std_logic_vector(7 downto 0);
signal	sbit	:integer range 0 to 7;
signal	soff	:std_logic_vector(15 downto 0);
signal	mj,mk,mq	:integer range 0 to 64;
--(the long sector's sectors behind (fs_ov*) and the planned track (fs_pl*) never come in one track: the plan is
--made only with no sector of 4096 bytes or more, and each sets mhead at its start, so they share these)
signal	mhead	:std_logic_vector(31 downto 0);
signal	mchrn	:std_logic_vector(31 downto 0);
signal	mlen16	:std_logic_vector(15 downto 0);	-- size of the d88 sector being matched
signal	mstb0	:std_logic;	-- its d88 status is B0h
signal	pgood	:std_logic;	-- the sector matched last is built with a good data CRC (its d88 status is not b0)
signal	pend	:std_logic_vector(16 downto 0);	-- where its data and CRC end if built at its ID
signal	ovlbad	:std_logic;	-- a sector with a good CRC would be cut by the next one
signal	minstep	:std_logic_vector(13 downto 0);
signal	ilo,ihi	:integer range 0 to 64;
signal	ilopos	:std_logic_vector(13 downto 0);	-- in fs_ovi1s/fs_ovi1 the place of the entry ilo (the step search), from fs_ovi2 on that of the last found one
signal	inum	:std_logic_vector(6 downto 0);	-- an entry number, 0 to 64
signal	iq		:std_logic_vector(13 downto 0);
signal	ifill	:std_logic_vector(13 downto 0);
signal	bj		:integer range 0 to 64;
signal	bpos	:std_logic_vector(13 downto 0);	-- where the next d88 sector behind goes
signal	bcapn	:std_logic_vector(13 downto 0);	-- where the one after it goes
signal	bcap	:std_logic_vector(13 downto 0);	-- end of the sector being built
--a track with no sector of 4096 bytes or more that does not fit even in the long track in order: sectors with a
--data CRC error, or recorded as good, may hold the ID marks of the sectors written over them on the real disk, as
--the FDC read them.
--The track is planned first and each sector's ID goes where its marks are recorded, the same idea as for the long
--sector above (rules 1 to 3 below, where the sectors are placed)
signal	ovmode	:std_logic;	-- this track is built at the planned places
signal	psov	:std_logic;	-- a sector of 6144 bytes or more is in the track (laid out as above)
signal	ps4k	:std_logic;	-- a sector of 4096 to 6143 bytes is in the track
signal	pssum2	:std_logic_vector(13 downto 0);	-- length of the track built in order with GAP3 26; stops once past 8032
type plmark_t is array(0 to 63) of std_logic_vector(51 downto 0);	-- marks found: sector & place in its data & C H R N
type plsect_t is array(0 to 63) of std_logic_vector(55 downto 0);	-- C H R N & size & status of each sector
type plpos_t is array(0 to 63) of std_logic_vector(22 downto 0);	-- ID position & placed in a parent & parent & rule
type plhead_t is array(0 to 63) of std_logic_vector(23 downto 0);	-- image address of its header (below 16MB: ia24)
signal	ctram	:plmark_t;
signal	csiram	:plsect_t;
signal	cspram	:plpos_t;
signal	cfhram	:plhead_t;
signal	ct_we,csi_we,csp_we,cfh_we	:std_logic;
signal	ct_wa,ct_ra,csi_wa,csi_ra,csp_wa,csp_ra,cfh_wa,cfh_ra	:std_logic_vector(5 downto 0);
signal	ct_wd,ct_q	:std_logic_vector(51 downto 0);
signal	csi_wd,csi_q	:std_logic_vector(55 downto 0);
signal	csp_wd,csp_q	:std_logic_vector(22 downto 0);
signal	cfh_wd,cfh_q	:std_logic_vector(31 downto 0);
signal	pn		:integer range 0 to 64;	-- sectors in the track
signal	ptstart	:integer range 0 to 64;	-- first mark of sector mj
signal	ichrn	:std_logic_vector(31 downto 0);	-- C H R N of sector mq
signal	pst		:std_logic_vector(7 downto 0);
signal	ppos,pnxt,ipos,plast	:std_logic_vector(15 downto 0);
signal	pset,pfound,pany	:std_logic;
signal	ppar,mpar	:std_logic_vector(5 downto 0);
signal	mrel	:std_logic_vector(13 downto 0);
signal	phow	:std_logic_vector(1 downto 0);
-- GAP3: standard format values when the whole track fits in one revolution, else 26/13 as before
signal	usestd	:std_logic;
signal	gap3sel	:integer range 0 to 127;
signal	pscnt	:std_logic_vector(15 downto 0);
signal	psaddr	:std_logic_vector(31 downto 0);
--The image addresses are kept below 16MB (a disk of a D88 is a few MB): the upper 8 bits are cleared where one is set
--(not the sizes newlen, disksize0 and bound: they are compared with the 4MB limit and the room, as before)
function ia24(a :std_logic_vector(31 downto 0)) return std_logic_vector is
begin
	return x"00" & a(23 downto 0);
end function;
signal	pslen	:std_logic_vector(15 downto 0);
signal	pssum	:std_logic_vector(17 downto 0);
signal	pslimit	:std_logic_vector(17 downto 0);
signal	fdeturn	:std_logic_vector(17 downto 0);
function stdgap(len :std_logic_vector(15 downto 0)) return integer is
begin
	if(len<=x"0080")then		-- 0 is written as 128
		return 26;
	elsif(len<=x"0100")then
		return 54;
	elsif(len<=x"0200")then
		return 80;
	else
		return 116;
	end if;
end stdgap;
function efflen(len :std_logic_vector(15 downto 0)) return std_logic_vector is
begin
	if(len=x"0000")then
		return x"0080";
	else
		return len;
	end if;
end efflen;
function sectbytes(n :std_logic_vector(7 downto 0)) return std_logic_vector is
begin
	case n is
	when x"00" => return x"00000090";
	when x"01" => return x"00000110";
	when x"02" => return x"00000210";
	when x"03" => return x"00000410";
	when x"04" => return x"00000810";
	when x"05" => return x"00001010";
	when x"06" => return x"00002010";
	when x"07" => return x"00004010";
	when others => return x"00000011";
	end case;
end sectbytes;
function byteof(v :std_logic_vector(31 downto 0); i :integer range 0 to 3) return std_logic_vector is
begin
	case i is
	when 0 => return v(7 downto 0);
	when 1 => return v(15 downto 8);
	when 2 => return v(23 downto 16);
	when others => return v(31 downto 24);
	end case;
end byteof;
signal	deleted	:std_logic;
signal	crcwrdat	:std_logic_vector(7 downto 0);
signal	crcwr		:std_logic;
signal	crcclr		:std_logic;
signal	crcdat		:std_logic_vector(15 downto 0);
signal	crcbusy		:std_logic;
signal	sectrd		:std_logic;
signal	sectstatus	:std_logic_vector(7 downto 0);
signal	sbuf_odat	:std_logic_vector(7 downto 0);

signal	fbaddr		:std_logic_vector(7 downto 0);
signal	fbwr		:std_logic;

signal	fde_track0n	:std_logic;
signal	fde_indexn	:std_logic;
signal	fde_rdbitn	:std_logic;

signal	fde_ramaddrw	:std_logic_vector(23 downto 0);
signal	fdc_usel		:std_logic_vector(1 downto 0);
signal	fdc_indiskb	:std_logic_vector(1 downto 0);
signal	fdc_motoren	:std_logic;
signal	trackwrote	:std_logic;
signal	statusaddr	:std_logic_vector(13 downto 0);

signal	sramen		:std_logic;
signal	fstore		:std_logic_vector(1 downto 0);

type sbufstate_t is (
	ss_idle,
	ss_rwrite,
	ss_rwrite2,
	ss_read,
	ss_read2,
	ss_wread,
	ss_wread2,
	ss_write,
	ss_write2,
	ss_sync,
	ss_sync2
);
signal	sbufstate	:sbufstate_t;
signal	fbufstate	:sbufstate_t;
signal	sasibufstate:sbufstate_t;

--SASI
signal	sasien		:std_logic;
signal	sasi_idsel	:std_logic_vector(7 downto 0);
signal	sasi_cap		:std_logic_vector(63 downto 0);
signal	sasi_lba		:std_logic_vector(20 downto 0);
signal	sasi_sectaddr	:std_logic_vector(7 downto 0);
signal	sasisectwr	:std_logic;
signal	sasibufwr	:std_logic;
signal	sasi_rdreq	:std_logic;
signal	sasi_wrreq	:std_logic;
signal	sasi_syncreq:std_logic;
signal	sasi_bufbusy	:std_logic;
signal	sasi_sectwrdat	:std_logic_vector(7 downto 0);
signal	sasi_sectrddat	:std_logic_vector(7 downto 0);
signal	sasi_rdreq2	:std_logic;
signal	sasi_wrreq2	:std_logic;
signal	sasi_syreq2	:std_logic;
signal	sasi_bufodat	:std_logic_vector(7 downto 0);
signal	lba_sasi		:std_logic_vector(31 downto 0);
signal	cur_slba		:std_logic_vector(31 downto 0);

--SRAM
signal	lba_sram		:std_logic_vector(31 downto 0);
signal	sram_bufwr	:std_logic;
signal	sram_bufout	:std_logic_Vector(7 downto 0);
signal	sramwr	:std_logic_vector(1 downto 0);
signal	sram_ldreq	:std_logic;
signal	sram_streq	:std_logic;

component tracktable
port(
	wraddr	:in std_logic_vector(9 downto 0);
	wrdat	:in std_logic_vector(7 downto 0);
	wr		:in std_logic;
	
	table	:in std_logic_vector(7 downto 0);
	haddr	:out std_logic_vector(31 downto 0);
	
	clk		:in std_logic
);
end component;

component CRCGENN
	generic(
		DATWIDTH :integer	:=10;
		WIDTH	:integer	:=3
	);
	port(
		POLY	:in std_logic_vector(WIDTH downto 0);
		DATA	:in std_logic_vector(DATWIDTH-1 downto 0);
		DIR		:in std_logic;
		WRITE	:in std_logic;
		BITIN	:in std_logic;
		BITWR	:in std_logic;
		CLR		:in std_logic;
		CLRDAT	:in std_logic_vector(WIDTH-1 downto 0);
		CRC		:out std_logic_vector(WIDTH-1 downto 0);
		BUSY	:out std_logic;
		DONE	:out std_logic;
		CRCZERO	:out std_logic;

		clk		:in std_logic;
		rstn	:in std_logic;
	SS_HOLD	:in std_logic	:='0';
	SS_REG		:out std_logic_vector(((WIDTH-1)-(0)+1)+((DATWIDTH-1)-(0)+1)+33-1 downto 0);
	SS_DIRSet	:in std_logic	:='0';
	SS_DIR		:in std_logic_vector(((WIDTH-1)-(0)+1)+((DATWIDTH-1)-(0)+1)+33-1 downto 0)	:=(others=>'0')
);
end component;

component sectram
	PORT
	(
		address_a		: IN STD_LOGIC_VECTOR (8 DOWNTO 0);
		address_b		: IN STD_LOGIC_VECTOR (8 DOWNTO 0);
		clock		: IN STD_LOGIC  := '1';
		data_a		: IN STD_LOGIC_VECTOR (7 DOWNTO 0);
		data_b		: IN STD_LOGIC_VECTOR (7 DOWNTO 0);
		wren_a		: IN STD_LOGIC  := '0';
		wren_b		: IN STD_LOGIC  := '0';
		q_a		: OUT STD_LOGIC_VECTOR (7 DOWNTO 0);
		q_b		: OUT STD_LOGIC_VECTOR (7 DOWNTO 0)
	);
END component;

component fecbuf
	PORT
	(
		address_a		: IN STD_LOGIC_VECTOR (7 DOWNTO 0);
		address_b		: IN STD_LOGIC_VECTOR (7 DOWNTO 0);
		clock_a		: IN STD_LOGIC  := '1';
		clock_b		: IN STD_LOGIC ;
		data_a		: IN STD_LOGIC_VECTOR (15 DOWNTO 0);
		data_b		: IN STD_LOGIC_VECTOR (15 DOWNTO 0);
		wren_a		: IN STD_LOGIC  := '0';
		wren_b		: IN STD_LOGIC  := '0';
		q_a		: OUT STD_LOGIC_VECTOR (15 DOWNTO 0);
		q_b		: OUT STD_LOGIC_VECTOR (15 DOWNTO 0)
	);
END component;

component FDemu
generic(
	sysclk		:integer	:=20000;
	fdwait		:integer	:=10
);
port(
	ramaddr	:out std_logic_vector(23 downto 0);
	ramrdat	:in std_logic_vector(15 downto 0);
	ramwdat	:out std_logic_vector(15 downto 0);
	ramwr	:out std_logic;
	ramwait	:in std_logic;

	rdfdmode	:in std_logic_vector(7 downto 0);
	curfdmode	:out std_logic_vector(7 downto 0);
	modeset		:in std_logic_vector(3 downto 0);
	dstep		:in std_logic_vector(3 downto 0);
	wrote		:out std_logic_vector(3 downto 0);
	wprot		:in std_logic_vector(3 downto 0);
	tracklen	:out std_logic_vector(13 downto 0);
	fdenable	:in std_logic_vector(3 downto 0);
	
	USEL	:in std_logic_vector(1 downto 0);
	MOTOR	:in std_logic;
	READY	:out std_logic;
	WRENn	:in std_logic;		--pin24
	WRBITn	:in std_logic;		--pin22
	WRFDMODE:in std_logic_vector(1 downto 0);
	WRMFM	:in std_logic;
	RDBITn	:out std_logic;		--pin30
	STEPn	:in std_logic;		--pin20
	SDIRn	:in std_logic;		--pin18
	track0n	:out std_logic;		--pin26
	indexn	:out std_logic;		--pin8
	siden	:in std_logic;		--pin32

	clk		:in std_logic;
	rstn	:in std_logic;
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(1068-1 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(1068-1 downto 0)	:=(others=>'0');
	WRIDLE	:out std_logic
);
end component;

component sasidev
port(
	IDAT		:in std_logic_vector(7 downto 0);
	ODAT		:out std_logic_vector(7 downto 0);
	SEL		:in std_logic;
	BSY		:out std_logic;
	REQ		:out std_logic;
	ACK		:in std_logic;
	IO			:out std_logic;
	CD			:out std_logic;
	MSG		:out std_logic;
	RST		:in std_logic;
	
	idsel		:in std_logic_vector(7 downto 0);
	
	id			:out std_logic_vector(2 downto 0);
	unit		:out std_logic_vector(2 downto 0);
	capacity	:in std_logic_vector(63 downto 0);
	lba		:out std_logic_vector(20 downto 0);
	rdreq		:out std_logic;
	wrreq		:out std_logic;
	syncreq	:out std_logic;
	sectaddr	:out std_logic_vector(7 downto 0);
	rddat		:in std_logic_vector(7 downto 0);
	wrdat		:out std_logic_vector(7 downto 0);
	sectbusy	:in std_logic;
	
	clk		:in std_logic;
	rstn		:in std_logic
);
end component;

component wrotecont
generic(
	sysfreq	:integer	:=20;	--kHz
	delay	:integer	:=3		--msec
);
port(
	wrgate	:in std_logic;
	usel	:in std_logic_vector(1 downto 0);
	
	busy	:out std_logic;
	save	:out std_logic_vector(1 downto 0);
	done	:in std_logic;
	
	clk		:in std_logic;
	rstn	:in std_logic;
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(68-1 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(68-1 downto 0)	:=(others=>'0')
);
end component;

component sramcont
port(
	addr	:in std_logic_vector(12 downto 0);
	rdat	:out std_logic_vector(15 downto 0);
	wdat	:in std_logic_vector(15 downto 0)	:=(others=>'0');
	wr		:in std_logic_vector(1 downto 0)	:="00";
	
	ldreq	:in std_logic;
	streq	:in std_logic;
	done	:out std_logic;

	mist_rd	:out std_logic;
	mist_wr	:out std_logic;
	mist_ack:in std_logic;
	
	mist_lba	:out std_logic_vector(31 downto 0);
	mist_addr	:in std_logic_vector(8 downto 0);
	mist_wdat	:in std_logic_vector(7 downto 0);
	mist_rdat	:out std_logic_vector(7 downto 0);
	mist_we		:in std_logic;
	
	clk		:in std_logic;
	rstn	:in std_logic
);
end component;

signal	fdloading_ss	:std_logic;	-- fdloading, read back by the save and restore
signal	mist_rd_ss	:std_logic_vector(3 downto 0);	-- mist_rd, read back by the save and restore
signal	mist_wr_ss	:std_logic_vector(3 downto 0);	-- mist_wr, read back by the save and restore
signal	fec_ramrd_ss	:std_logic;	-- fec_ramrd, read back by the save and restore
signal	fec_ramwr_ss	:std_logic;	-- fec_ramwr, read back by the save and restore
signal	fec_ramaddrh_ss	:std_logic_vector(14 downto 0);	-- fec_ramaddrh, read back by the save and restore
signal	lmount_ss	:std_logic_vector(3 downto 0);	-- a copy of the variable lmount, for the save
signal	fdload_ss	:std_logic_vector(1 downto 0);	-- a copy of the variable fdload, for the save
signal	fdstore_ss	:std_logic_vector(1 downto 0);	-- a copy of the variable fdstore, for the save
signal	sstore_ss	:std_logic;	-- a copy of the variable sstore, for the save
signal	sload_ss	:std_logic;	-- a copy of the variable sload, for the save
signal	sasiwpend_ss	:std_logic;	-- a copy of the variable sasiwpend, for the save
signal	sasirpend_ss	:std_logic;	-- a copy of the variable sasirpend, for the save
signal	sasispend_ss	:std_logic;	-- a copy of the variable sasispend, for the save
signal	wrote_ss	:std_logic;	-- a copy of the variable wrote, for the save
signal	swait_ss	:integer range 0 to 3;	-- a copy of the variable swait, for the save
signal	ambuf0_ss	:std_logic_vector(9 downto 0);	-- a copy of the variable ambuf0, for the save
signal	ambuf1_ss	:std_logic_vector(9 downto 0);	-- a copy of the variable ambuf1, for the save
signal	ambuf2_ss	:std_logic_vector(9 downto 0);	-- a copy of the variable ambuf2, for the save
signal	ambuf3_ss	:std_logic_vector(9 downto 0);	-- a copy of the variable ambuf3, for the save
signal	wrote_ss2	:std_logic;	-- a copy of the variable wrote, for the save
signal	wrote_ss3	:std_logic;	-- a copy of the variable wrote, for the save
signal	swait_ss2	:integer range 0 to 2;	-- a copy of the variable swait, for the save
begin
	fdloading<=fdloading_ss;
	mist_rd<=mist_rd_ss;
	mist_wr<=mist_wr_ss;
	fec_ramrd<=fec_ramrd_ss;
	fec_ramwr<=fec_ramwr_ss;
	fec_ramaddrh<=fec_ramaddrh_ss;

	svfsize<=fsize0 when emustate=es_fsave0 else fsize1;
	relfit<='1' when disksize0<=x"00400000" and ((disksize+newlen+x"000001ff") and x"fffffe00")<=x"00400000" else '0';

	
	initdone<=rstn;
	
	wc	:wrotecont generic map(sclkfreq,3000) port map(
		wrgate	=>not fdc_wrenn,
		usel	=>not fdc_useln,
		
		busy	=>busy,
		save	=>fstore,
		done	=>fddone,
		
		clk		=>sclk,
		rstn	=>rstn
	,HOLD=>HOLD,REG=>REG(3001 downto 2934),DIRSet=>DIRSet,DIR=>DIR(3001 downto 2934));

	storef0<=fec_fdsync(0) or fstore(0);
	storef1<=fec_fdsync(1) or fstore(1);
	
	process(sclk,rstn)
	variable lmount	:std_logic_vector(3 downto 0);
	variable fdload	:std_logic_vector(1 downto 0);
	variable fdstore :std_logic_vector(1 downto 0);
	variable sstore	:std_logic;
	variable sload	:std_logic;
	variable sasiwpend	:std_logic;
	variable sasirpend	:std_logic;
	variable sasispend	:std_logic;
	variable newmount	:std_logic_vector(1 downto 0);
	variable fdstart	:std_logic;
	begin
		if(rstn='0')then
			lmount:=(others=>'0');
			lmount_ss<=(others=>'0'); fdload_ss<=(others=>'0'); fdstore_ss<=(others=>'0');
			sstore_ss<='0'; sload_ss<='0'; sasiwpend_ss<='0'; sasirpend_ss<='0'; sasispend_ss<='0';
			emustate<=es_IDLE;
			proc_begin<='0';
			fdload:=(others=>'0');
			fdstore:=(others=>'0');
			sstore:='0';
			sload:='0';
			fdc_indiskb<="00";
			fdloading_ss<='0';
			sasiwpend:='0';
			sasirpend:='0';
			sasispend:='0';
			sasi_bufbusy<='0';
			sasi_rdreq2<='0';
			sasi_wrreq2<='0';
			sasi_syreq2<='0';
			sram_ldreq<='0';
			sram_streq<='0';
			sramen<='0';
			sasien<='0';
			svmount<='0';
		elsif(sclk' event and sclk='1')then
			proc_begin<='0';
			sasi_rdreq2<='0';
			sasi_wrreq2<='0';
			sasi_syreq2<='0';
			sram_ldreq<='0';
			sram_streq<='0';
			fdstart:='0';
			newmount:=mist_mounted(bit_fd1 downto bit_fd0) and not lmount(bit_fd1 downto bit_fd0);
			if(mist_mounted(bit_fd0)='1' and lmount(bit_fd0)='0')then
				if(mist_imgsize(63 downto 32)=x"00000000")then
					fsize0<=mist_imgsize(31 downto 0);
				else
					fsize0<=(others=>'1');
				end if;
				if(emustate=es_fsave0)then
					svmount<='1';
				end if;
				if(mist_imgsize=x"00000000")then
					fdc_indiskb(0)<='0';
				else
					fdc_indiskb(0)<='0';
					fdload(0):='1';
				end if;
			end if;
			if(mist_mounted(bit_fd1)='1' and lmount(bit_fd1)='0')then
				if(mist_imgsize(63 downto 32)=x"00000000")then
					fsize1<=mist_imgsize(31 downto 0);
				else
					fsize1<=(others=>'1');
				end if;
				if(emustate=es_fsave1)then
					svmount<='1';
				end if;
				if(mist_imgsize=x"00000000")then
					fdc_indiskb(1)<='0';
				else
					fdc_indiskb(1)<='0';
					fdload(1):='1';
				end if;
			end if;
			
			if(mist_mounted(bit_sasi)='1' and lmount(bit_sasi)='0')then
				if(mist_imgsize=x"00000000")then
					sasien<='0';
				else
					sasien<='1';
				end if;
				sasi_cap<=mist_imgsize;
			end if;
			
			if(mist_mounted(bit_sram)='1' and lmount(bit_sram)='0')then
				if(mist_imgsize=x"00000000")then
					sramen<='0';
				else
					sramen<='1';
				end if;
			end if;
			
			if(storef0='1')then
				fdstore(0):='1';
			end if;
			if(storef1='1')then
				fdstore(1):='1';
			end if;
			
			if(sram_ld='1' and sramen='1')then
				sload:='1';
			end if;
			if(sram_st='1' and sramen='1')then
				sstore:='1';
			end if;
			
			if(fdc_eject(0)='1' and fdc_indiskb(0)='1')then
				fdstore(0):='1';
				fdc_indiskb(0)<='0';
			end if;
			if(fdc_eject(1)='1' and fdc_indiskb(1)='1')then
				fdstore(1):='1';
				fdc_indiskb(1)<='0';
			end if;
			
			if(sasi_rdreq='1')then
				sasirpend:='1';
				sasi_bufbusy<='1';
			elsif(sasi_wrreq='1')then
				sasiwpend:='1';
				sasi_bufbusy<='1';
			elsif(sasi_syncreq='1')then
				sasispend:='1';
			end if;
			
			lmount:=mist_mounted;
			case emustate is
			when es_IDLE =>
				if(sasirpend='1')then
					sasirpend:='0';
					emustate<=es_sasi;
					sasi_rdreq2<='1';
				elsif(sasiwpend='1')then
					sasiwpend:='0';
					emustate<=es_sasi;
					sasi_wrreq2<='1';
				elsif(sasispend='1')then
					sasispend:='0';
					emustate<=es_sasi;
					sasi_syreq2<='1';
				elsif(fdload(0)='1')then
					emustate<=es_fload0;
					proc_begin<='1';
					fdload(0):='0';
					fdstart:='1';
				elsif(fdload(1)='1')then
					emustate<=es_fload1;
					proc_begin<='1';
					fdload(1):='0';
					fdstart:='1';
				elsif(fdstore(0)='1' and fdc_indiskb(0)='1' and mist_held="00")then
					emustate<=es_fsave0;
					proc_begin<='1';
					fdstore(0):='0';
				elsif(fdstore(1)='1' and fdc_indiskb(1)='1' and mist_held="00")then
					emustate<=es_fsave1;
					proc_begin<='1';
					fdstore(1):='0';
				elsif(sload='1')then
					emustate<=es_sload;
					sram_ldreq<='1';
					sload:='0';
				elsif(sstore='1')then
					emustate<=es_ssave;
					sram_streq<='1';
					sstore:='0';
				end if;
			when es_fload0 | es_fload1 | es_fsave0 | es_fsave1 =>
				if(fddone='1')then
					emustate<=es_IDLE;
					svmount<='0';
					case emustate is
					when es_fload0 =>
						fdc_indiskb(0)<='1';
					when es_fload1 =>
						fdc_indiskb(1)<='1';
					when es_fsave0 =>
						if(sizechg='1' and svmount='0' and newmount(0)='0')then
							fsize0<=disksize;
						end if;
					when es_fsave1 =>
						if(sizechg='1' and svmount='0' and newmount(1)='0')then
							fsize1<=disksize;
						end if;
					when others =>
					end case;
				end if;
			when es_sasi =>
				if(sasidone='1')then
					sasi_bufbusy<='0';
					emustate<=es_IDLE;
				end if;
			when es_sload | es_ssave =>
				if(sramdone='1')then
					emustate<=es_IDLE;
				end if;
			when others =>
				emustate<=es_IDLE;
			end case;
			if(fdload/="00" or fdstart='1' or emustate=es_fload0 or emustate=es_fload1)then
				fdloading_ss<='1';
			else
				fdloading_ss<='0';
			end if;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				case to_integer(unsigned(DIR(2 downto 0))) is when 1 => emustate<=es_fload0; when 2 => emustate<=es_fload1; when 3 => emustate<=es_fsave0; when 4 => emustate<=es_fsave1; when 5 => if(sasiuse)then emustate<=es_sasi; else emustate<=es_IDLE; end if; when 6 => if(sramuse)then emustate<=es_sload; else emustate<=es_IDLE; end if; when 7 => if(sramuse)then emustate<=es_ssave; else emustate<=es_IDLE; end if; when others => emustate<=es_IDLE; end case;
				proc_begin<=DIR(3);
				fdc_indiskb<=DIR(5 downto 4);
				fdloading_ss<=DIR(6);
				-- SASI and the SRAM image: with sasiuse/sramuse false these are always 0 (their requests are tied off), so
				-- they are restored as 0 and synthesis can remove them as in a build without the save
				if(sasiuse)then
					sasi_bufbusy<=DIR(7);
					sasi_rdreq2<=DIR(8);
					sasi_wrreq2<=DIR(9);
					sasi_syreq2<=DIR(10);
					sasiwpend:=DIR(90);
					sasirpend:=DIR(91);
					sasispend:=DIR(92);
				else
					sasi_bufbusy<='0';
					sasi_rdreq2<='0';
					sasi_wrreq2<='0';
					sasi_syreq2<='0';
					sasiwpend:='0';
					sasirpend:='0';
					sasispend:='0';
				end if;
				if(sramuse)then
					sram_ldreq<=DIR(11);
					sram_streq<=DIR(12);
					sstore:=DIR(88);
					sload:=DIR(89);
				else
					sram_ldreq<='0';
					sram_streq<='0';
					sstore:='0';
					sload:='0';
				end if;
				sramen<=DIR(13);
				sasien<=DIR(14);
				svmount<=DIR(15);
				fsize0<=DIR(47 downto 16);
				fsize1<=DIR(79 downto 48);
				lmount:=DIR(83 downto 80);
				fdload:=DIR(85 downto 84);
				fdstore:=DIR(87 downto 86);
			elsif(HOLD='1')then
				emustate<=emustate;
				proc_begin<=proc_begin;
				fdc_indiskb<=fdc_indiskb;
				fdloading_ss<=fdloading_ss;
				sasi_bufbusy<=sasi_bufbusy;
				sasi_rdreq2<=sasi_rdreq2;
				sasi_wrreq2<=sasi_wrreq2;
				sasi_syreq2<=sasi_syreq2;
				sram_ldreq<=sram_ldreq;
				sram_streq<=sram_streq;
				sramen<=sramen;
				sasien<=sasien;
				svmount<=svmount;
				fsize0<=fsize0;
				fsize1<=fsize1;
				lmount:=lmount_ss;
				fdload:=fdload_ss;
				fdstore:=fdstore_ss;
				if(sramuse)then
					sstore:=sstore_ss;
					sload:=sload_ss;
				else
					sstore:='0';
					sload:='0';
				end if;
				if(sasiuse)then
					sasiwpend:=sasiwpend_ss;
					sasirpend:=sasirpend_ss;
					sasispend:=sasispend_ss;
				else
					sasiwpend:='0';
					sasirpend:='0';
					sasispend:='0';
				end if;
			end if;
			lmount_ss<=lmount;
			fdload_ss<=fdload;
			fdstore_ss<=fdstore;
			sstore_ss<=sstore;
			sload_ss<=sload;
			sasiwpend_ss<=sasiwpend;
			sasirpend_ss<=sasirpend;
			sasispend_ss<=sasispend;
		end if;
	end process;
	
	mist_lba<=	lba_fdd when emustate=es_fload0 else
				lba_fdd when emustate=es_fload1 else
				lba_fdd when emustate=es_fsave0 else
				lba_fdd when emustate=es_fsave1 else
				lba_sasi when emustate=es_sasi else
				lba_sram when emustate=es_sload else
				lba_sram when emustate=es_ssave else
				(others=>'0');
	
	tblramsel<=	'0' when fdstate=fs_loadtbl0 else
				'1' when fdstate=fs_loadtbl1 else
				'0';
	tblramwr<=	mist_buffwr when fdstate=fs_loadtbl0 else
				mist_buffwr when fdstate=fs_loadtbl1 else
				'0';
	
	tblram	:tracktable port map(
		wraddr	=>tblramsel & mist_buffaddr,
		wrdat	=>mist_buffdout,
		wr		=>tblramwr,
		
		table	=>tbladdr,
		haddr	=>haddr,
		
		clk		=>sclk
	);
	
	fdsectwr<=	mist_buffwr when emustate=es_fload0 else
					mist_buffwr when emustate=es_fload1 else
					mist_buffwr when emustate=es_fsave0 else
					mist_buffwr when emustate=es_fsave1 else
					'0';
					
	sectbuf	:sectram port map(
		address_a		=>mist_buffaddr,
		address_b		=>sbufaddr,
		clock				=>sclk,
		data_a			=>mist_buffdout,
		data_b			=>img_wrdat,
		wren_a			=>fdsectwr,
		wren_b			=>sbufwr,
		q_a				=>sbuf_odat,
		q_b				=>img_rddat
	);
	
	sbufaddr<=	img_addr(8 downto 0);

	process(sclk,rstn)
	variable wrote	:std_logic;
	begin
		if(rstn='0')then
			sbufstate<=ss_idle;
			lba_fdd<=(others=>'0');
			mist_rd_ss(bit_fd1 downto bit_fd0)<=(others=>'0');
			mist_wr_ss(bit_fd1 downto bit_fd0)<=(others=>'0');
			cur_lba<=(others=>'1');
			cur_unit<='0';
			sbufwr<='0';
			wrote:='0';
			wrote_ss<='0';
		elsif(sclk' event and sclk='1')then
			sbufwr<='0';
			if(svmount='1')then
				wrote:='0';
			end if;
			case sbufstate is
			when ss_idle =>
				if(img_rd='1')then
					-- the track table is always read from the image
					if(img_addr(31 downto 9)/=cur_lba(22 downto 0) or img_unit/=cur_unit or fdstate=fs_loadtbl0 or fdstate=fs_loadtbl1)then
						if(wrote='1')then
							if(img_unit='0')then
								mist_wr_ss(bit_fd0)<='1';
							else
								mist_wr_ss(bit_fd1)<='1';
							end if;
							sbufstate<=ss_rwrite;
						else
							cur_lba<="000000000" & img_addr(31 downto 9);
							cur_unit<=img_unit;
							lba_fdd<="000000000" & img_addr(31 downto 9);
							if(img_unit='0')then
								mist_rd_ss(bit_fd0)<='1';
							else
								mist_rd_ss(bit_fd1)<='1';
							end if;
							sbufstate<=ss_read;
						end if;
					end if;
				elsif(img_wr='1')then
					if(img_addr(31 downto 9)=cur_lba(22 downto 0) and img_unit=cur_unit)then
						sbufwr<='1';
						wrote:='1';
					else
						if(wrote='1')then
							if(cur_unit='0')then
								mist_wr_ss(bit_fd0)<='1';
							else
								mist_wr_ss(bit_fd1)<='1';
							end if;
							sbufstate<=ss_write;
						else
							cur_lba<="000000000" & img_addr(31 downto 9);
							cur_unit<=img_unit;
							lba_fdd<="000000000" & img_addr(31 downto 9);
							if(img_unit='0')then
								mist_rd_ss(bit_fd0)<='1';
							else
								mist_rd_ss(bit_fd1)<='1';
							end if;
							sbufstate<=ss_wread;
						end if;
					end if;
				elsif(img_sync='1')then
					if(wrote='1')then
						if(img_unit='0')then
							mist_wr_ss(bit_fd0)<='1';
						else
							mist_wr_ss(bit_fd1)<='1';
						end if;
						sbufstate<=ss_sync;
					end if;
				end if;
			when ss_rwrite =>
				if(mist_ack(bit_fd1 downto bit_fd0)/="00" or svmount='1')then
					mist_wr_ss(bit_fd1 downto bit_fd0)<="00";
					sbufstate<=ss_rwrite2;
				end if;
			when ss_rwrite2 =>
				if(mist_ack(bit_fd1 downto bit_fd0)="00")then
					wrote:='0';
					cur_lba<="000000000" & img_addr(31 downto 9);
					cur_unit<=img_unit;
					lba_fdd<="000000000" & img_addr(31 downto 9);
					if(img_unit='0')then
						mist_rd_ss(bit_fd0)<='1';
					else
						mist_rd_ss(bit_fd1)<='1';
					end if;
					sbufstate<=ss_read;
				end if;
			when ss_read =>
				if(mist_ack(bit_fd1 downto bit_fd0)/="00")then
					mist_rd_ss(bit_fd1 downto bit_fd0)<="00";
					sbufstate<=ss_read2;
				end if;
			when ss_read2 =>
				if(mist_ack(bit_fd1 downto bit_fd0)="00")then
					sbufstate<=ss_idle;
				end if;
			when ss_write =>
				if(mist_ack(bit_fd1 downto bit_fd0)/="00" or svmount='1')then
					mist_wr_ss(bit_fd1 downto bit_fd0)<="00";
					sbufstate<=ss_write2;
				end if;
			when ss_write2 =>
				if(mist_ack(bit_fd1 downto bit_fd0)="00")then
					lba_fdd<="000000000" & img_addr(31 downto 9);
					cur_lba<="000000000" & img_addr(31 downto 9);
					cur_unit<=img_unit;
					if(img_unit='0')then
						mist_rd_ss(bit_fd0)<='1';
					else
						mist_rd_ss(bit_fd1)<='1';
					end if;
					wrote:='0';
					sbufstate<=ss_wread;
				end if;
			when ss_wread =>
				if(mist_ack(bit_fd1 downto bit_fd0)/="00")then
					mist_rd_ss(bit_fd1 downto bit_fd0)<="00";
					sbufstate<=ss_wread2;
				end if;
			when ss_wread2 =>
				if(mist_ack(bit_fd1 downto bit_fd0)="00")then
					sbufwr<='1';
					wrote:='1';
					sbufstate<=ss_idle;
				end if;
			when ss_sync =>
				if(mist_ack(bit_fd1 downto bit_fd0)/="00" or svmount='1')then
					mist_wr_ss(bit_fd1 downto bit_fd0)<="00";
					sbufstate<=ss_sync2;
				end if;
			when ss_sync2 =>
				if(mist_ack(bit_fd1 downto bit_fd0)="00")then
					wrote:='0';
					sbufstate<=ss_idle;
				end if;
			when others =>
				sbufstate<=ss_idle;
			end case;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				case to_integer(unsigned(DIR(96 downto 93))) is when 1 => sbufstate<=ss_rwrite; when 2 => sbufstate<=ss_rwrite2; when 3 => sbufstate<=ss_read; when 4 => sbufstate<=ss_read2; when 5 => sbufstate<=ss_wread; when 6 => sbufstate<=ss_wread2; when 7 => sbufstate<=ss_write; when 8 => sbufstate<=ss_write2; when 9 => sbufstate<=ss_sync; when 10 => sbufstate<=ss_sync2; when others => sbufstate<=ss_idle; end case;
				lba_fdd<=DIR(128 downto 97);
				mist_rd_ss(bit_fd1 downto bit_fd0)<=DIR(130 downto 129);
				mist_wr_ss(bit_fd1 downto bit_fd0)<=DIR(134 downto 133);
				cur_lba<=DIR(168 downto 137);
				cur_unit<=DIR(169);
				sbufwr<=DIR(170);
				wrote:=DIR(171);
			elsif(HOLD='1')then
				sbufstate<=sbufstate;
				lba_fdd<=lba_fdd;
				mist_rd_ss(bit_fd1 downto bit_fd0)<=mist_rd_ss(bit_fd1 downto bit_fd0);
				mist_wr_ss(bit_fd1 downto bit_fd0)<=mist_wr_ss(bit_fd1 downto bit_fd0);
				cur_lba<=cur_lba;
				cur_unit<=cur_unit;
				sbufwr<=sbufwr;
				wrote:=wrote_ss;
			end if;
			wrote_ss<=wrote;
		end if;
	end process;

	img_busy<=	'1' when img_rd='1' else
				'1' when img_wr='1' else
				'0' when sbufstate=ss_idle else
				'1';

	
	process(sclk,rstn)
	variable swait	:integer range 0 to 3;
	-- the next image address: a base (which register, picked once below) and an offset
	type ia_base_t is (ib_allot,ib_track,ib_cursect,ib_fh,ib_haddr,ib_img,ib_mhead,ib_nxtsect,ib_ovl,ib_ps,ib_zero);
	variable ia_k	:ia_base_t;
	-- and the offset: a constant (ia_oc) or one of the sums, picked the same way
	type ia_off_t is (io_c,io_wb20,io_wbm4,io_wb1c,io_s10,io_s,io_trk);
	variable ia_ok	:ia_off_t;
	variable ia_oc	:std_logic_vector(9 downto 0);
	variable ia_b,ia_o	:std_logic_vector(31 downto 0);
	variable ia_s	:boolean;
	-- the next track address: which of its values, set in the states and taken once below
	type tc_op_t is (tc_hold,tc_inc,tc_zero,tc_csp,tc_bpos,tc_last);
	variable tc_op	:tc_op_t;
	variable ovb	:std_logic_vector(16 downto 0);
	variable csb	:std_logic_vector(63 downto 0);
	variable vpos,vcand	:std_logic_vector(15 downto 0);
	variable vhow	:std_logic_vector(1 downto 0);
	variable ambuf0,ambuf1,ambuf2,ambuf3	:std_logic_vector(9 downto 0);
	variable sigd	:std_logic_vector(15 downto 0);
	variable sigx	:std_logic_vector(7 downto 0);
	variable sig_s	:boolean;	-- a word for SSSIG on this clock
	begin
		if(rstn='0')then
			sig0<=(others=>'0');
			sig1<=(others=>'0');
			sigw<=(others=>'0');
			sigup<='0';
			fdstate<=fs_idle;
			swait:=0;
			swait_ss<=0;
			ovl<='0';
			ovlseen<='0';
			ovlsmall<='0';
			fcnt<=0;
			ovlkeep<='0';
			ovlcopy<='0';
			fn<=0;
			bj<=0;
			bpos<=(others=>'1');
			t_we<='0';
			fp_we<='0';
			fh_we<='0';
			ovl_we<='0';
			t_ra<=(others=>'0');
			fp_ra<=(others=>'0');
			fh_ra<=(others=>'0');
			ovmode<='0';
			ct_we<='0';
			csi_we<='0';
			csp_we<='0';
			cfh_we<='0';
			ct_ra<=(others=>'0');
			csi_ra<=(others=>'0');
			csp_ra<=(others=>'0');
			cfh_ra<=(others=>'0');
			mfm<='0';
			-- mfm0<='0';
			-- mfm1<='0';
			trackno<=(others=>'0');
			track_curaddr<=(others=>'0');
			img_rd<='0';
			img_wr<='0';
			img_sync<='0';
			img_wrdat<=(others=>'0');
			trackrd<='0';
			trackwr<='0';
			tracksync<='0';
			crcclr<='0';
			crcwr<='0';
			crcwrdat<=(others=>'0');
			numsect<=(others=>'0');
			sectcount<=(others=>'0');
			fddone<='0';
			diskmode0<="00";
			diskmode1<="00";
			diskmode<="00";
			ddmode<='0';
			dstep0<='1';
			dstep1<='1';
			ambuf0:=(others=>'0');
			ambuf1:=(others=>'0');
			ambuf2:=(others=>'0');
			ambuf3:=(others=>'0');
			ambuf0_ss<=(others=>'0'); ambuf1_ss<=(others=>'0'); ambuf2_ss<=(others=>'0'); ambuf3_ss<=(others=>'0');
			trackwrote<='0';
			fde_modeset<="00";
		elsif(sclk' event and sclk='1')then
			ia_s:=false;
			sig_s:=false;
			-- (the codes start from a value each clock: kept from the last clock they would be registers)
			ia_k:=ib_zero; ia_ok:=io_c; ia_oc:=(others=>'0');
			tc_op:=tc_hold;
			img_rd<='0';
			img_wr<='0';
			img_sync<='0';
			trackrd<='0';
			trackwr<='0';
			tracksync<='0';
			crcclr<='0';
			crcwr<='0';
			fde_modeset<="00";
			fddone<='0';
			t_we<='0';
			fp_we<='0';
			fh_we<='0';
			ovl_we<='0';
			ct_we<='0';
			csi_we<='0';
			csp_we<='0';
			cfh_we<='0';
			if(swait>0)then
				swait:=swait-1;
			else
				case fdstate is
				when fs_idle =>
					if(proc_begin='1')then
						case emustate is
						when es_fload0 | es_fsave0 =>
							ia_k:=ib_zero; ia_ok:=io_c; ia_oc:="00"&x"00"; ia_s:=true;
							img_unit<='0';
							img_rd<='1';
							fdstate<=fs_loadtbl0;
						when es_fload1 | es_fsave1 =>
							ia_k:=ib_zero; ia_ok:=io_c; ia_oc:="00"&x"00"; ia_s:=true;
							img_unit<='1';
							img_rd<='1';
							fdstate<=fs_loadtbl0;
						when others=>
						end case;
					end if;
				when fs_loadtbl0 =>
					if(img_busy='0')then
						ia_k:=ib_zero; ia_ok:=io_c; ia_oc:="10"&x"00"; ia_s:=true;
						trackno<=(others=>'0');
						img_rd<='1';
						fdstate<=fs_loadtbl1;
					end if;
				when fs_loadtbl1 =>
					if(img_busy='0')then
						swait:=2;
						case emustate is
						when es_fload0 | es_fload1 =>
							tbladdr<=x"06";
							fdstate<=fs_loadmode;
						when es_fsave0 | es_fsave1 =>
							tbladdr<=x"06";
							fdstate<=fs_svmode;
						when others =>
							fdstate<=fs_idle;
						end case;
						trackno<=(others=>'0');
						sectcount<=(others=>'0');
					end if;
				when fs_loadmode =>
					diskmode<=haddr(29) & '0';
					ddmode<=haddr(28) or haddr(29);
					case emustate is
					when es_fload0 | es_fsave0 =>
						wrprot(0)<=haddr(20);
						ddm(0)<=haddr(28) or haddr(29);
						diskmode0<=haddr(29) & '0';
						dstep0<=not (haddr(28) or haddr(29));
						fde_modeset(0)<='1';
					when es_fload1 | es_fsave1 =>
						wrprot(1)<=haddr(20);
						ddm(1)<=haddr(28) or haddr(29);
						diskmode1<=haddr(29) & '0';
						dstep1<=not (haddr(28) or haddr(29));
						fde_modeset(1)<='1';
					when others =>
					end case;
					tbladdr<=trackno+x"08";
					swait:=2;
					fdstate<=fs_loadshead;
				when fs_loadshead =>
					cursecthead<=ia24(haddr);
					ovmode<='0';
					ovl<='0';
					ovlseen<='0';
					ovlsmall<='0';
					fcnt<=0;
					ovlkeep<='0';
					ovl_we<='1';
					ovl_wd<='0';
					ovlcopy<='0';
					fn<=0;
					bj<=0;
					bpos<=(others=>'1');
					case emustate is
					when es_fload0 | es_fsave0 =>
						img_unit<='0';
					when es_fload1 | es_fsave1 =>
						img_unit<='1';
					when others=>
					end case;
					if(haddr=x"00000000")then				-- unformat
						tc_op:=tc_zero;
						trackwrdat<=x"024e";	-- unformatted: fill with MFM so a turn takes as long as a formatted one (FM words play at half speed)
						trackwr<='1';
						fdstate<=fs_gap4;
					else
						ia_k:=ib_haddr; ia_ok:=io_c; ia_oc:="00"&x"06"; ia_s:=true;
						img_rd<='1';
						fdstate<=fs_loadsheadw;
					end if;
				when fs_loadsheadw =>
					if(img_busy='0')then
						mfm<=not img_rddat(6);
						case emustate is
						-- when es_fload0 =>
							-- mfm0<=not img_rddat(6);
						-- when es_fload1 =>
							-- mfm1<=not img_rddat(6);
						when others =>
						end case;
						tc_op:=tc_zero;
						if(img_rddat(6)='0')then
							bytecount<=80;
							trackwrdat<=x"024e";
						else
							bytecount<=40;
							trackwrdat<=x"00ff";
						end if;
						trackwr<='1';
						swait:=1;
						ia_k:=ib_haddr; ia_ok:=io_c; ia_oc:="00"&x"04"; ia_s:=true;
						img_rd<='1';
						fdstate<=fs_loadsectorsl;
					end if;
				when fs_loadsectorsl =>
					if(img_busy='0')then
						numsect(7 downto 0)<=img_rddat;
						ia_k:=ib_haddr; ia_ok:=io_c; ia_oc:="00"&x"05"; ia_s:=true;
						swait:=1;
						fdstate<=fs_loadsectorsh;
					end if;
				when fs_loadsectorsh =>
					if(img_busy='0')then
						numsect(15 downto 8)<=img_rddat;
						sectcount<=(others=>'0');
						fdstate<=fs_psinit;
					end if;
				when fs_psinit =>
					-- pre-scan the sector headers: use the standard GAP3 only if the whole track fits
					pscnt<=numsect;
					psaddr<=ia24(cursecthead);
					pssum<="00" & x"0092";		-- 146: GAP4a, sync, IAM, GAP1
					pssum2<="00" & x"092";
					psov<='0';
					ps4k<='0';
					if(numsect=x"0000")then				-- a header with no sectors: unformatted, like haddr=0
						usestd<='0';
						tc_op:=tc_zero;
						trackwrdat<=x"024e";	-- unformatted: MFM, as above
						trackwr<='1';
						fdstate<=fs_gap4;
					else
						usestd<='1';
						ia_k:=ib_cursect; ia_ok:=io_c; ia_oc:="00"&x"06"; ia_s:=true;
						img_rd<='1';
						swait:=1;
						fdstate<=fs_psden;
					end if;
				when fs_psden =>
					if(img_busy='0')then
						if(img_rddat(6)='1')then	-- FM sector in the track
							usestd<='0';
							fdstate<=fs_gap0;
						else
							ia_k:=ib_ps; ia_ok:=io_c; ia_oc:="00"&x"0e"; ia_s:=true;
							img_rd<='1';
							swait:=1;
							fdstate<=fs_pslenl;
						end if;
					end if;
				when fs_pslenl =>
					if(img_busy='0')then
						pslen(7 downto 0)<=img_rddat;
						ia_k:=ib_ps; ia_ok:=io_c; ia_oc:="00"&x"0f"; ia_s:=true;
						img_rd<='1';
						swait:=1;
						fdstate<=fs_pslenh;
					end if;
				when fs_pslenh =>
					if(img_busy='0')then
						pslen(15 downto 8)<=img_rddat;
						fdstate<=fs_psadd;
					end if;
				when fs_psadd =>
					-- 62 bytes of sync, marks, ID, CRCs and GAP2 per MFM sector
					pssum<=pssum+("00" & efflen(pslen))+std_logic_vector(ieee.numeric_std.to_unsigned(62+stdgap(pslen),18));
					--only read with no sector of 4096 bytes or more, so it is at most 8032+4095+88
					if(pssum2<=std_logic_vector(ieee.numeric_std.to_unsigned(8032,14)))then
						pssum2<=pssum2+std_logic_vector(ieee.numeric_std.resize(ieee.numeric_std.unsigned(efflen(pslen)),14))+std_logic_vector(ieee.numeric_std.to_unsigned(88,14));
					end if;
					if(pslen>=x"1800")then
						psov<='1';
					elsif(pslen>=x"1000")then
						ps4k<='1';
					end if;
					psaddr<=ia24(psaddr+pslen+x"10");
					pscnt<=pscnt-1;
					fdstate<=fs_pschk;
				when fs_pschk =>
					if(pssum>pslimit)then
						usestd<='0';
					end if;
					if(pscnt=x"0000")then
						if(mfm='1' and diskmode(1)='0' and ddmode='0' and numsect<=x"0040" and psov='0' and ps4k='0'
							and pssum2>std_logic_vector(ieee.numeric_std.to_unsigned(8032,14)))then
							--in order it does not fit even in the long track (sectors behind would be lost): plan it
							fdstate<=fs_pl0;
						else
							fdstate<=fs_gap0;
						end if;
					else
						ia_k:=ib_ps; ia_ok:=io_c; ia_oc:="00"&x"06"; ia_s:=true;
						img_rd<='1';
						swait:=1;
						fdstate<=fs_psden;
					end if;
				when fs_gap0 =>
					if(trackbusy='0')then
						if(bytecount>1)then
							bytecount<=bytecount-1;
							tc_op:=tc_inc;
							trackwr<='1';
							swait:=1;
						else
							if(mfm='1')then
								trackwrdat<=x"0200";
								bytecount<=12;
							else
								trackwrdat<=x"0000";
								bytecount<=6;
							end if;
							tc_op:=tc_inc;
							trackwr<='1';
							swait:=1;
							fdstate<=fs_syncp;
						end if;
					end if;
				when fs_syncp =>
					if(trackbusy='0')then
						if(bytecount>1)then
							bytecount<=bytecount-1;
							tc_op:=tc_inc;
							trackwr<='1';
							swait:=1;
						else
							if(mfm='1')then
								trackwrdat<=x"03c2";
								bytecount<=3;
								fdstate<=fs_am0;
							else
								trackwrdat<=x"01fc";
								fdstate<=fs_am1;
							end if;
							tc_op:=tc_inc;
							trackwr<='1';
							swait:=1;
						end if;
					end if;
				when fs_am0 =>
					if(trackbusy='0')then
						if(bytecount>1)then
							bytecount<=bytecount-1;
						else
							trackwrdat<=x"02fc";
							fdstate<=fs_am1;
						end if;
						tc_op:=tc_inc;
						trackwr<='1';
						swait:=1;
					end if;
				when fs_am1 =>
					if(trackbusy='0')then
						if(mfm='1')then
							trackwrdat<=x"024e";
							bytecount<=50;
						else
							trackwrdat<=x"00ff";
							bytecount<=26;
						end if;
						tc_op:=tc_inc;
						trackwr<='1';
						swait:=1;
						fdstate<=fs_gap1;
					end if;
				when fs_gap1 =>
					if(trackbusy='0')then
						if(bytecount>1)then
							bytecount<=bytecount-1;
							tc_op:=tc_inc;
							trackwr<='1';
							swait:=1;
						else
							if(mfm='1')then
								trackwrdat<=x"0200";
								bytecount<=12;
							else
								trackwrdat<=x"0000";
								bytecount<=6;
							end if;
							tc_op:=tc_inc;
							trackwr<='1';
							swait:=1;
							fdstate<=fs_synci;
						end if;
					end if;
				when fs_synci =>
					if(trackbusy='0')then
						if(bytecount>1)then
							bytecount<=bytecount-1;
							tc_op:=tc_inc;
							trackwr<='1';
							swait:=1;
						else
							tc_op:=tc_inc;
							crcclr<='1';
							if(mfm='1')then
								trackwrdat<=x"03a1";
								crcwrdat<=x"a1";
								fdstate<=fs_iam0;
							else
								trackwrdat<=x"01fe";
								crcwrdat<=x"fe";
								fdstate<=fs_C;
							end if;
							trackwr<='1';
							crcwr<='1';
							ia_k:=ib_cursect; ia_ok:=io_c; ia_oc:="00"&x"00"; ia_s:=true;
							img_rd<='1';
							swait:=1;
						end if;
					end if;
				when fs_iam0 =>
					if(trackbusy='0' and crcbusy='0')then
						tc_op:=tc_inc;
						trackwrdat<=x"03a1";
						trackwr<='1';
						crcwrdat<=x"a1";
						crcwr<='1';
						swait:=1;
						fdstate<=fs_iam1;
					end if;
				when fs_iam1 =>
					if(trackbusy='0' and crcbusy='0')then
						tc_op:=tc_inc;
						trackwrdat<=x"03a1";
						trackwr<='1';
						crcwrdat<=x"a1";
						crcwr<='1';
						swait:=1;
						fdstate<=fs_iam2;
					end if;
				when fs_iam2 =>
					if(trackbusy='0' and crcbusy='0')then
						tc_op:=tc_inc;
						trackwrdat<=x"02fe";
						trackwr<='1';
						crcwrdat<=x"fe";
						crcwr<='1';
						swait:=1;
						fdstate<=fs_C;
					end if;
				when fs_C =>
					if(trackbusy='0' and img_busy='0' and crcbusy='0')then
						tc_op:=tc_inc;
						trackwrdat(15 downto 10)<=(others=>'0');
						trackwrdat(9 downto 8)<=mfm & '0';
						trackwrdat(7 downto 0)<=img_rddat;
						trackwr<='1';
						crcwrdat<=img_rddat;
						crcwr<='1';
						fdstate<=fs_H;
						ia_k:=ib_cursect; ia_ok:=io_c; ia_oc:="00"&x"01"; ia_s:=true;
						swait:=1;
					end if;
				when fs_H =>
					if(trackbusy='0' and img_busy='0' and crcbusy='0')then
						tc_op:=tc_inc;
						trackwrdat(15 downto 10)<=(others=>'0');
						trackwrdat(9 downto 8)<=mfm & '0';
						trackwrdat(7 downto 0)<=img_rddat;
						trackwr<='1';
						crcwrdat<=img_rddat;
						crcwr<='1';
						fdstate<=fs_R;
						ia_k:=ib_cursect; ia_ok:=io_c; ia_oc:="00"&x"02"; ia_s:=true;
						swait:=1;
					end if;
				when fs_R =>
					if(trackbusy='0' and img_busy='0' and crcbusy='0')then
						tc_op:=tc_inc;
						trackwrdat(15 downto 10)<=(others=>'0');
						trackwrdat(9 downto 8)<=mfm & '0';
						trackwrdat(7 downto 0)<=img_rddat;
						trackwr<='1';
						crcwrdat<=img_rddat;
						crcwr<='1';
						fdstate<=fs_N;
						ia_k:=ib_cursect; ia_ok:=io_c; ia_oc:="00"&x"03"; ia_s:=true;
						swait:=1;
					end if;
				when fs_N =>
					if(trackbusy='0' and img_busy='0' and crcbusy='0')then
						tc_op:=tc_inc;
						trackwrdat(15 downto 10)<=(others=>'0');
						trackwrdat(9 downto 8)<=mfm & '0';
						trackwrdat(7 downto 0)<=img_rddat;
						trackwr<='1';
						crcwrdat<=img_rddat;
						crcwr<='1';
						fdstate<=fs_crci0;
						ia_k:=ib_cursect; ia_ok:=io_c; ia_oc:="00"&x"08"; ia_s:=true;
						img_rd<='1';
						swait:=1;
					end if;
				when fs_crci0 =>
					if(trackbusy='0' and img_busy='0' and crcbusy='0')then
						tc_op:=tc_inc;
						sectstatus<=img_rddat;
						trackwrdat(15 downto 10)<=(others=>'0');
						trackwrdat(9 downto 8)<=mfm & '0';
						if(img_rddat=x"a0")then
							trackwrdat(7 downto 0)<=not crcdat(15 downto 8);
						else
							trackwrdat(7 downto 0)<=crcdat(15 downto 8);
						end if;
						trackwr<='1';
						ia_k:=ib_cursect; ia_ok:=io_c; ia_oc:="00"&x"07"; ia_s:=true;
						fdstate<=fs_crci1;
						swait:=1;
					end if;
				when fs_crci1 =>
					if(trackbusy='0' and img_busy='0')then
						deleted<=img_rddat(4);
						sig_s:=true;
						tc_op:=tc_inc;
						trackwrdat(15 downto 10)<=(others=>'0');
						trackwrdat(9 downto 8)<=mfm & '0';
						if(sectstatus=x"a0")then
							trackwrdat(7 downto 0)<=not crcdat(7 downto 0);
						else
							trackwrdat(7 downto 0)<=crcdat(7 downto 0);
						end if;
						trackwr<='1';
						ia_k:=ib_cursect; ia_ok:=io_c; ia_oc:="00"&x"0e"; ia_s:=true;
						img_rd<='1';
						fdstate<=fs_ssizel;
						swait:=1;
					end if;
				when fs_ssizel =>
					if(img_busy='0')then
						sectlen(7 downto 0)<=img_rddat;
						ia_k:=ib_cursect; ia_ok:=io_c; ia_oc:="00"&x"0f"; ia_s:=true;
						img_rd<='1';
						fdstate<=fs_ssizeh;
					end if;
				when fs_ssizeh =>
					--wait for the track buffer too: when the ID CRC byte before it is the first word of a new 256-word block,
					--the buffer stores it only after the block move, with the address and data set here
					if(img_busy='0' and trackbusy='0')then
						sectlen(15 downto 8)<=img_rddat;
						ia_k:=ib_cursect; ia_ok:=io_c; ia_oc:="00"&x"10"; ia_s:=true;
						img_rd<='1';
						nxtsecthead<=ia24(cursecthead+(img_rddat & sectlen(7 downto 0))+x"10");
						if(ovlseen='0' and (img_rddat & sectlen(7 downto 0))>=x"1800")then
							ovlseen<='1';
						end if;
						if(mfm='1' and diskmode(1)='0' and ddmode='0' and ovlseen='0' and ovl='0' and ((img_rddat & sectlen(7 downto 0))>=x"1800"
							or ((img_rddat & sectlen(7 downto 0))>=x"1000" and sectstatus=x"b0" and numsect>(sectcount+1)))
							and (numsect-sectcount-1)<=x"0040")then
							ovl<='1';
							if((img_rddat & sectlen(7 downto 0))>=x"1800")then
								ovlsmall<='0';
							else
								ovlsmall<='1';
							end if;
							ovlcopy<='1';
							ovlimg<=ia24(cursecthead+x"10");
							ovl_we<='1';
							ovl_wd<='1';
						end if;
						if(mfm='0')then
							gap3sel<=13;
						elsif(ovmode='1' and csp_q(1 downto 0)/="00" and csp_q(1 downto 0)/="11")then
							gap3sel<=0;	-- placed in the data of a sector before it: that data goes on after it
						elsif(usestd='1')then
							gap3sel<=stdgap(img_rddat & sectlen(7 downto 0));
						else
							gap3sel<=26;
						end if;
						tc_op:=tc_inc;
						if(mfm='1')then
							bytecount<=22;
							trackwrdat<=x"024e";
						else
							bytecount<=11;
							trackwrdat<=x"00ff";
						end if;
						trackwr<='1';
						swait:=1;
						fdstate<=fs_gap2;
					end if;
				when fs_gap2 =>
					if(trackbusy='0')then
						tc_op:=tc_inc;
						if(bytecount>1)then
							bytecount<=bytecount-1;
						else
							if(mfm='1')then
								bytecount<=12;
								trackwrdat<=x"0200";
							else
								bytecount<=6;
								trackwrdat<=x"0000";
							end if;
							fdstate<=fs_syncd;
							if(sectlen=x"0000")then
								sectlen<=x"0080";
							end if;
						end if;
						trackwr<='1';
						swait:=1;
					end if;
				when fs_syncd =>
					if(trackbusy='0')then
						tc_op:=tc_inc;
						if(bytecount>1)then
							bytecount<=bytecount-1;
						else
							crcclr<='1';
							if(mfm='1')then
								trackwrdat<=x"03a1";
								crcwrdat<=x"a1";
								fdstate<=fs_dam0;
							else
								if(deleted='1')then
									trackwrdat<=x"01f8";
									crcwrdat<=x"f8";
								else
									trackwrdat<=x"01fb";
									crcwrdat<=x"fb";
								end if;
								fdstate<=fs_dat;
							end if;
							crcwr<='1';
						end if;
						trackwr<='1';
						swait:=1;
					end if;
				when fs_dam0 =>
					if(trackbusy='0' and crcbusy='0')then
						tc_op:=tc_inc;
						trackwrdat<=x"03a1";
						crcwrdat<=x"a1";
						trackwr<='1';
						crcwr<='1';
						fdstate<=fs_dam1;
						swait:=1;
					end if;
				when fs_dam1 =>
					if(trackbusy='0' and crcbusy='0')then
						tc_op:=tc_inc;
						trackwrdat<=x"03a1";
						crcwrdat<=x"a1";
						trackwr<='1';
						crcwr<='1';
						fdstate<=fs_dam2;
						swait:=1;
					end if;
				when fs_dam2 =>
					if(trackbusy='0' and crcbusy='0')then
						tc_op:=tc_inc;
						if(deleted='1')then
							trackwrdat<=x"02f8";
							crcwrdat<=x"f8";
						else
							trackwrdat<=x"02fb";
							crcwrdat<=x"fb";
						end if;
						trackwr<='1';
						crcwr<='1';
						if(ovlcopy='1')then
							ovlstart<=track_curaddr+2;
							ovllen<=sectlen;
							if(numsect>(sectcount+1))then
								--prescan the long sector's data before writing it
								soff<=(others=>'0');
								sr<=(others=>'0');
								tn<=0;
								fdstate<=fs_ovs0;
							else
								fdstate<=fs_dat;
							end if;
						else
							fdstate<=fs_dat;
						end if;
						swait:=1;
					end if;
				when fs_dat =>
					if(ovmode='1' and trackbusy='0' and img_busy='0' and track_curaddr>="01111101000000")then
						--8000: a long turn reads 0 to 7999 (the buffer is filled up to 8031). The data of a sector is not cut at the end of the turn: in a normal
						--turn the rest is not read (it wraps to the start), and in a long one it reads as recorded in the d88 up to the GAP4 after the last sector
						bytecount<=0;
						csp_ra<=sectcount(5 downto 0)+1;	-- where the next sector goes
						swait:=1;
						fdstate<=fs_gap3;
					elsif(ovlcopy='1' and trackbusy='0' and img_busy='0' and bj<fn and (track_curaddr+1)>=bpos)then
						--the place of the next d88 sector behind the long sector: build it there
						tc_op:=tc_bpos;
						bcap<=bcapn;
						ovlcopy<='0';
						nxtsecthead<=ia24(fh_q);
						sectcount<=numsect-std_logic_vector(ieee.numeric_std.to_unsigned(fn-bj+1,16));
						bj<=bj+1;
						ia_k:=ib_fh; ia_ok:=io_c; ia_oc:="00"&x"06"; ia_s:=true;
						img_rd<='1';
						swait:=1;
						fdstate<=fs_nxtsector;
					elsif(ovl='1' and ovlcopy='0' and trackbusy='0' and img_busy='0' and (track_curaddr+1)>=bcap)then
						--its data runs into the next sector (they overlap on the disk): go on with the long sector's data
						fp_ra<=std_logic_vector(ieee.numeric_std.to_unsigned(bj mod 64,6));
						swait:=1;
						fdstate<=fs_ovn0;
					elsif(ovlcopy='1' and trackbusy='0' and img_busy='0' and (track_curaddr>="01100001101001" or (track_fmwords/=0 and ("0" & track_curaddr)+track_fmwords>="01100001101001")))then
						--the long sector's data runs over its own start on the real disk: stop at the end of the turn (in time, with FM words)
						trackwrdat<=x"024e";
						fdstate<=fs_gap4;
						if(track_curaddr>=tracklen or (track_fmwords/=0 and ("0" & track_curaddr)+track_fmwords>=fdeturn))then
							--the last sector behind it did not fit in the turn: a long track, as for other tracks
							diskmode(0)<='1';
							if(img_unit='0')then
								diskmode0(0)<='1';
								fde_modeset(0)<='1';
							else
								diskmode1(0)<='1';
								fde_modeset(1)<='1';
							end if;
						end if;
					elsif(trackbusy='0' and img_busy='0' and crcbusy='0')then
						tc_op:=tc_inc;
						trackwrdat(15 downto 10)<=(others=>'0');
						trackwrdat(9 downto 8)<=mfm & '0';
						trackwrdat(7 downto 0)<=img_rddat;
						crcwrdat<=img_rddat;
						trackwr<='1';
						crcwr<='1';
						if(sectlen>x"0001")then
							sectlen<=sectlen-1;
							ia_k:=ib_img; ia_ok:=io_c; ia_oc:="00"&x"01"; ia_s:=true;
							img_rd<='1';
						else
							fdstate<=fs_crcd0;
						end if;
						swait:=1;
					end if;
				when fs_crcd0 =>
					if(ovl='1' and ovlcopy='0' and trackbusy='0' and img_busy='0' and (track_curaddr+2)>=bcap)then
						fp_ra<=std_logic_vector(ieee.numeric_std.to_unsigned(bj mod 64,6));
						swait:=1;
						fdstate<=fs_ovn0;
					elsif(trackbusy='0' and crcbusy='0')then
						tc_op:=tc_inc;
						trackwrdat(15 downto 10)<=(others=>'0');
						trackwrdat(9 downto 8)<=mfm & '0';
						if(sectstatus=x"b0")then
							trackwrdat(7 downto 0)<=not crcdat(15 downto 8);
						else
							trackwrdat(7 downto 0)<=crcdat(15 downto 8);
						end if;
						trackwr<='1';
						fdstate<=fs_crcd1;
						swait:=1;
					end if;
				when fs_crcd1 =>
					if(trackbusy='0' and crcbusy='0')then
						sig_s:=true;
						tc_op:=tc_inc;
						trackwrdat(15 downto 10)<=(others=>'0');
						trackwrdat(9 downto 8)<=mfm & '0';
						if(sectstatus=x"b0")then
							trackwrdat(7 downto 0)<=not crcdat(7 downto 0);
						else
							trackwrdat(7 downto 0)<=crcdat(7 downto 0);
						end if;
						trackwr<='1';
						if(ovl='1' and ovlcopy='0')then
							fp_ra<=std_logic_vector(ieee.numeric_std.to_unsigned(bj mod 64,6));
							fdstate<=fs_ovn0;
						else
							fdstate<=fs_gap3;
							bytecount<=gap3sel;
							csp_ra<=sectcount(5 downto 0)+1;	-- where the next sector goes (planned track)
						end if;
						swait:=1;
					end if;
				when fs_gap3 =>
					if(trackbusy='0')then
						tc_op:=tc_inc;
						if(bytecount>0)then
							bytecount<=bytecount-1;
							if(mfm='1')then
								trackwrdat<=x"024e";
							else
								trackwrdat<=x"00ff";
							end if;
							trackwr<='1';
						else
							if(numsect=(sectcount+1))then
								if(mfm='1')then
									trackwrdat<=x"024e";
								else
									trackwrdat<=x"00ff";
								end if;
								trackwr<='1';
								fdstate<=fs_gap4;
								if(ovmode='1' and (track_curaddr+1)<"01100001101010")then
									--the rest of the track after it is GAP, from the end of the turn at least
									tc_op:=tc_last;	-- 6250
								elsif((track_fmwords=0 and track_curaddr>tracklen) or (track_fmwords/=0 and ("0" & track_curaddr)+track_fmwords>fdeturn))then	-- with FM words, in time (an FM word takes the time of 2 MFM words) against the turn of FDemu (fdeturn)
									diskmode(0)<='1';
									if(img_unit='0')then
										diskmode0(0)<='1';
										fde_modeset(0)<='1';
									else
										diskmode1(0)<='1';
										fde_modeset(1)<='1';
									end if;
								end if;
							else
								if(ovmode='1')then
									tc_op:=tc_csp;	-- the sync before its planned ID
								end if;
								ia_k:=ib_nxtsect; ia_ok:=io_c; ia_oc:="00"&x"06"; ia_s:=true;
								img_rd<='1';
								fdstate<=fs_nxtsector;
							end if;
						end if;
					end if;
				when fs_gap4 =>
					if(trackbusy='0')then
						if(track_curaddr<(diskmode(1) & "1111101000000"))then	-- '0'/'1' & x"1F40" -- D=8032, H=16624
							tc_op:=tc_inc;
							trackwr<='1';
						else
							if(trackno<tracks and trackno<x"a3")then	-- the D88 table has 164 entries (0 to 163)
								trackno<=trackno+1;
								tbladdr<=trackno+x"09";
								swait:=2;
								fdstate<=fs_nxttrack;
							else
								tracksync<='1';
								fddone<='1';
								fdstate<=fs_IDLE;
							end if;
						end if;
					end if;
				when fs_nxtsector =>
					if(img_busy='0')then
						sectcount<=sectcount+1;
						cursecthead<=ia24(nxtsecthead);
						mfm<=not img_rddat(6);	-- FM/MFM can be mixed in a track, so reconfigure it here.
						if(img_rddat(6)='0')then
							trackwrdat<=x"0200";
							bytecount<=12;
						else
							trackwrdat<=x"0000";
							bytecount<=6;
						end if;
						trackwr<='1';
						swait:=1;
						fdstate<=fs_synci;
					end if;
				when fs_ovs0 =>
					--prescan: read the long sector's data up to the end of the turn as a bit stream
					if(soff>=ovllen or (ovlstart+soff(13 downto 0))>"01100001101001")then
						mhead<=ia24(nxtsecthead);
						mj<=0;
						mk<=0;
						fn<=conv_integer(numsect-sectcount-1);
						fany<='0';
						fcnt<=0;
						pgood<='0';
						ovlbad<='0';
						fdstate<=fs_ovm0;
					else
						ia_k:=ib_ovl; ia_ok:=io_s; ia_s:=true;
						img_rd<='1';
						swait:=1;
						fdstate<=fs_ovs1;
					end if;
				when fs_ovs1 =>
					if(img_busy='0')then
						sbyte<=img_rddat;
						sbit<=7;
						fdstate<=fs_ovs2;
					end if;
				when fs_ovs2 =>
					sr<=sr(62 downto 0) & sbyte(sbit);
					if(sr(62 downto 31)=x"A1A1A1FE" and tn<32)then
						--A1 A1 A1 FE C H R N ends with this bit: its first A1 starts 63 bits back
						ovb:=(soff(13 downto 0) & "000")+std_logic_vector(ieee.numeric_std.to_unsigned(7-sbit,17))-60;
						t_wa<=std_logic_vector(ieee.numeric_std.to_unsigned(tn,5));
						t_wd<=sr(30 downto 0) & sbyte(sbit) & (ovlstart+ovb(16 downto 3)-12);
						t_we<='1';
						tn<=tn+1;
					end if;
					if(sbit=0)then
						soff<=soff+1;
						fdstate<=fs_ovs0;
					else
						sbit<=sbit-1;
					end if;
				when fs_ovm0 =>
					--match the d88 sectors behind it with the IDs found, in order
					if(mj>=fn)then
						fdstate<=fs_ovi0;
					else
						fh_wa<=std_logic_vector(ieee.numeric_std.to_unsigned(mj mod 64,6));
						fh_wd<=ia24(mhead);
						fh_we<='1';
						ia_k:=ib_mhead; ia_ok:=io_c; ia_oc:="00"&x"00"; ia_s:=true;
						img_rd<='1';
						swait:=1;
						fdstate<=fs_ovm1;
					end if;
				when fs_ovm1 =>
					if(img_busy='0')then
						mchrn(31 downto 24)<=img_rddat; ia_k:=ib_mhead; ia_ok:=io_c; ia_oc:="00"&x"01"; ia_s:=true; img_rd<='1'; swait:=1; fdstate<=fs_ovm2;
					end if;
				when fs_ovm2 =>
					if(img_busy='0')then
						mchrn(23 downto 16)<=img_rddat; ia_k:=ib_mhead; ia_ok:=io_c; ia_oc:="00"&x"02"; ia_s:=true; img_rd<='1'; swait:=1; fdstate<=fs_ovm3;
					end if;
				when fs_ovm3 =>
					if(img_busy='0')then
						mchrn(15 downto 8)<=img_rddat; ia_k:=ib_mhead; ia_ok:=io_c; ia_oc:="00"&x"03"; ia_s:=true; img_rd<='1'; swait:=1; fdstate<=fs_ovm4;
					end if;
				when fs_ovm4 =>
					if(img_busy='0')then
						mchrn(7 downto 0)<=img_rddat; ia_k:=ib_mhead; ia_ok:=io_c; ia_oc:="00"&x"0e"; ia_s:=true; img_rd<='1'; swait:=1; fdstate<=fs_ovm5;
					end if;
				when fs_ovm5 =>
					if(img_busy='0')then
						mlen16(7 downto 0)<=img_rddat; ia_k:=ib_mhead; ia_ok:=io_c; ia_oc:="00"&x"0f"; ia_s:=true; img_rd<='1'; swait:=1; fdstate<=fs_ovm6;
					end if;
				when fs_ovm6 =>
					if(img_busy='0')then
						mhead<=ia24(mhead+(img_rddat & mlen16(7 downto 0))+x"10");
						mlen16(15 downto 8)<=img_rddat;
						ia_k:=ib_mhead; ia_ok:=io_c; ia_oc:="00"&x"08"; ia_s:=true; img_rd<='1'; swait:=1;
						fdstate<=fs_ovm6s;
					end if;
				when fs_ovm6s =>
					if(img_busy='0')then
						if(img_rddat=x"b0")then mstb0<='1'; else mstb0<='0'; end if;
						t_ra<=std_logic_vector(ieee.numeric_std.to_unsigned(mk mod 32,5));
						mq<=mk;
						swait:=1;
						fdstate<=fs_ovm7;
					end if;
				when fs_ovm7 =>
					--the first ID found from mk on that matches; IDs passed over are not used again
					fp_wa<=std_logic_vector(ieee.numeric_std.to_unsigned(mj mod 64,6));
					if(mq<tn and t_q(45 downto 14)=mchrn)then
						fp_wd<='1' & t_q(13 downto 0); fp_we<='1'; fany<='1'; fcnt<=fcnt+1; mk<=mq+1;
						--ID, gap, data mark, data and CRC take 62 bytes more than the data;
						--one more for an ID found off the byte boundary, whose place is rounded down
						if(pgood='1' and ("000" & t_q(13 downto 0))<pend)then
							ovlbad<='1';
						end if;
						if(mstb0='1')then
							pgood<='0';
						else
							pgood<='1';
						end if;
						pend<=("000" & t_q(13 downto 0))+('0' & efflen(mlen16))+63;
						mj<=mj+1;
						fdstate<=fs_ovm0;
					elsif((mq+1)<tn)then
						mq<=mq+1;
						t_ra<=std_logic_vector(ieee.numeric_std.to_unsigned((mq+1) mod 32,5));
						swait:=1;
					else
						fp_wd<=(others=>'0'); fp_we<='1';
						mj<=mj+1;
						fdstate<=fs_ovm0;
					end if;
				when fs_ovi0 =>
					--the smallest distance between two neighbors found
					if(fany='0' or (ovlsmall='1' and (fcnt<fn or ovlbad='1' or (pgood='1' and pend>std_logic_vector(ieee.numeric_std.to_unsigned(6250,17))))))then
						--no ID found (or, for a long sector of less than 6144 bytes, not all of them, one would cut a good sector,
						--or the last one has a good CRC and would run past the end of the turn): lay out the track as before
						--a long sector of 6144 bytes or more is still not written back (sectors past the end of the track would be dropped from the image)
						ovl<='0';
						fn<=0;
						bj<=0;
						bpos<=(others=>'1');
						--a track with a bad-CRC sector of 4096 to 6143 bytes that holds IDs is still not written back:
						--sectors the old layout loses would be dropped from the image
						ovl_we<='1';
						--(a later long sector on the same track does not clear the mark an earlier one kept)
						ovl_wd<=ovlkeep or (not ovlsmall) or fany;
						ovlkeep<=ovlkeep or (not ovlsmall) or fany;
						ovlcopy<='0';
						ia_k:=ib_ovl; ia_ok:=io_c; ia_oc:="00"&x"00"; ia_s:=true;
						img_rd<='1';
						sectlen<=ovllen;
						swait:=1;
						fdstate<=fs_dat;
					else
						minstep<=(others=>'1');
						ilo<=0;
						fp_ra<=(others=>'0');
						swait:=1;
						fdstate<=fs_ovi1s;
					end if;
				when fs_ovi1s =>
					prevok<=fp_q(14);
					ilopos<=fp_q(13 downto 0);
					fp_ra<="000001";
					swait:=1;
					fdstate<=fs_ovi1;
				when fs_ovi1 =>
					--fp_q is the entry ilo+1, prevok/ilopos the entry ilo
					if((ilo+1)>=fn)then
						ilo<=64;
						ihi<=0;
						fp_ra<=(others=>'0');
						swait:=1;
						fdstate<=fs_ovi2;
					else
						if(prevok='1' and fp_q(14)='1' and (fp_q(13 downto 0)-ilopos)<minstep)then
							minstep<=fp_q(13 downto 0)-ilopos;
						end if;
						prevok<=fp_q(14);
						ilopos<=fp_q(13 downto 0);
						ilo<=ilo+1;
						fp_ra<=std_logic_vector(ieee.numeric_std.to_unsigned((ilo+2) mod 64,6));
						swait:=1;
					end if;
				when fs_ovi2 =>
					--fill the d88 sectors whose ID was not found: evenly between the found neighbors
					--fp_q is the entry ihi
					if(ihi>=fn)then
						bj<=0;
						fp_ra<=(others=>'0');
						swait:=1;
						fdstate<=fs_ovn0;
					elsif(fp_q(14)='1')then
						ilo<=ihi; ilopos<=fp_q(13 downto 0); ihi<=ihi+1;
						fp_ra<=std_logic_vector(ieee.numeric_std.to_unsigned((ihi+1) mod 64,6));
						swait:=1;
					elsif(ilo=64)then
						ihi<=ihi+1;	-- nothing found before it: not placed
						fp_ra<=std_logic_vector(ieee.numeric_std.to_unsigned((ihi+1) mod 64,6));
						swait:=1;
					else
						inum<=std_logic_vector(ieee.numeric_std.to_unsigned(ihi,7));	-- ifill is set in fs_ovi3 before fs_ovi4 reads it
						fdstate<=fs_ovi3;
					end if;
				when fs_ovi3 =>
					--look for the next found one (fp_q is the entry inum)
					if(conv_integer(inum)>=fn)then
						iq<=minstep;
						ovacc<=("0000000" & ilopos)+minstep;
						fp_ra<=std_logic_vector(ieee.numeric_std.to_unsigned(ihi mod 64,6));
						swait:=1;
						fdstate<=fs_ovi5;
					elsif(fp_q(14)='1')then
						--step = (fpos(next) - ilopos) / (next - ilo)
						iq<=(others=>'0');
						ifill<=fp_q(13 downto 0)-ilopos;
						inum<=inum-std_logic_vector(ieee.numeric_std.to_unsigned(ilo,7));
						fdstate<=fs_ovi4;
					else
						inum<=inum+1;
						fp_ra<=inum(5 downto 0)+1;
						swait:=1;
					end if;
				when fs_ovi4 =>
					if(ifill>=inum)then
						ifill<=ifill-inum; iq<=iq+1;
					else
						if(iq<minstep)then
							minstep<=iq;
						end if;
						ovacc<=("0000000" & ilopos)+iq;
						fp_ra<=std_logic_vector(ieee.numeric_std.to_unsigned(ihi mod 64,6));
						swait:=1;
						fdstate<=fs_ovi5;
					end if;
				when fs_ovi5 =>
					--place ihi, ihi+1, ... until a found one, iq apart from ilo (ovacc = ilopos + iq*(ihi-ilo))
					if(ihi>=fn or fp_q(14)='1')then
						fdstate<=fs_ovi2;
					else
						if(ovacc<std_logic_vector(ieee.numeric_std.to_unsigned(6250,21)) and iq/="11111111111111")then
							fp_wa<=std_logic_vector(ieee.numeric_std.to_unsigned(ihi mod 64,6));
							fp_wd<='1' & ovacc(13 downto 0);
							fp_we<='1';
						end if;
						ovacc<=ovacc+iq;
						ihi<=ihi+1;
						fp_ra<=std_logic_vector(ieee.numeric_std.to_unsigned((ihi+1) mod 64,6));
						swait:=1;
					end if;
				when fs_ovn0 =>
					--the next sector to build and where the one after it goes (fp_q is the entry bj)
					if(bj>=fn)then
						bpos<=(others=>'1');
						fdstate<=fs_ovn1;
					elsif(fp_q(14)='1')then
						bpos<=fp_q(13 downto 0);
						bcapn<=(others=>'1');	-- the last one is written whole, even past the turn
						ihi<=bj+1;
						fp_ra<=std_logic_vector(ieee.numeric_std.to_unsigned((bj+1) mod 64,6));
						swait:=1;
						fdstate<=fs_ovn1;
					else
						bj<=bj+1;
						fp_ra<=std_logic_vector(ieee.numeric_std.to_unsigned((bj+1) mod 64,6));
						swait:=1;
					end if;
				when fs_ovn1 =>
					--fp_q is the entry ihi
					if(bj>=fn or ihi>=fn)then
						fdstate<=fs_ovres;
					elsif(fp_q(14)='1')then
						bcapn<=fp_q(13 downto 0);
						fdstate<=fs_ovres;
					else
						ihi<=ihi+1;
						fp_ra<=std_logic_vector(ieee.numeric_std.to_unsigned((ihi+1) mod 64,6));
						swait:=1;
					end if;
				when fs_ovres =>
					--write the long sector's data from where the track is now
					if(img_busy='0')then
						ovlcopy<='1';
						mfm<='1';	-- the sector built behind it may have been FM
						ia_k:=ib_ovl; ia_ok:=io_trk; ia_s:=true;
						img_rd<='1';
						sectlen<=x"7FFF";
						fh_ra<=std_logic_vector(ieee.numeric_std.to_unsigned(bj mod 64,6));	-- the header of the sector built next
						swait:=1;
						fdstate<=fs_dat;
					end if;
				when fs_pl0 =>
					--plan the track: read the headers of all its sectors into the tables
					mj<=0;
					pn<=conv_integer(numsect(6 downto 0));
					mhead<=ia24(cursecthead);
					tn<=0;
					pany<='0';
					fdstate<=fs_plh0;
				when fs_plh0 =>
					if(mj>=pn)then
						mj<=0;
						pnxt<=x"009e";	-- 158: the ID of the first sector
						plast<=(others=>'0');
						fdstate<=fs_plf0;
					else
						ia_k:=ib_mhead; ia_ok:=io_c; ia_oc:="00"&x"00"; ia_s:=true;
						img_rd<='1';
						swait:=1;
						fdstate<=fs_plh1;
					end if;
				when fs_plh1 =>
					if(img_busy='0')then
						mchrn(31 downto 24)<=img_rddat; ia_k:=ib_mhead; ia_ok:=io_c; ia_oc:="00"&x"01"; ia_s:=true; img_rd<='1'; swait:=1; fdstate<=fs_plh2;
					end if;
				when fs_plh2 =>
					if(img_busy='0')then
						mchrn(23 downto 16)<=img_rddat; ia_k:=ib_mhead; ia_ok:=io_c; ia_oc:="00"&x"02"; ia_s:=true; img_rd<='1'; swait:=1; fdstate<=fs_plh3;
					end if;
				when fs_plh3 =>
					if(img_busy='0')then
						mchrn(15 downto 8)<=img_rddat; ia_k:=ib_mhead; ia_ok:=io_c; ia_oc:="00"&x"03"; ia_s:=true; img_rd<='1'; swait:=1; fdstate<=fs_plh4;
					end if;
				when fs_plh4 =>
					if(img_busy='0')then
						mchrn(7 downto 0)<=img_rddat; ia_k:=ib_mhead; ia_ok:=io_c; ia_oc:="00"&x"08"; ia_s:=true; img_rd<='1'; swait:=1; fdstate<=fs_plh5;
					end if;
				when fs_plh5 =>
					if(img_busy='0')then
						pst<=img_rddat; ia_k:=ib_mhead; ia_ok:=io_c; ia_oc:="00"&x"0e"; ia_s:=true; img_rd<='1'; swait:=1; fdstate<=fs_plh6;
					end if;
				when fs_plh6 =>
					if(img_busy='0')then
						mlen16(7 downto 0)<=img_rddat; ia_k:=ib_mhead; ia_ok:=io_c; ia_oc:="00"&x"0f"; ia_s:=true; img_rd<='1'; swait:=1; fdstate<=fs_plh7;
					end if;
				when fs_plh7 =>
					if(img_busy='0')then
						csi_wa<=std_logic_vector(ieee.numeric_std.to_unsigned(mj mod 64,6));
						csi_wd<=mchrn & img_rddat & mlen16(7 downto 0) & pst;
						csi_we<='1';
						cfh_wa<=std_logic_vector(ieee.numeric_std.to_unsigned(mj mod 64,6));
						cfh_wd<=ia24(mhead);
						cfh_we<='1';
						mhead<=ia24(mhead+(img_rddat & mlen16(7 downto 0))+x"10");
						mj<=mj+1;
						fdstate<=fs_plh0;
					end if;
				when fs_plf0 =>
					--place the sectors in d88 order
					if(mj>=pn)then
						fdstate<=fs_plend;
					else
						csi_ra<=std_logic_vector(ieee.numeric_std.to_unsigned(mj mod 64,6));
						cfh_ra<=std_logic_vector(ieee.numeric_std.to_unsigned(mj mod 64,6));
						swait:=1;
						fdstate<=fs_plf1;
					end if;
				when fs_plf1 =>
					mchrn<=csi_q(55 downto 24);
					mlen16<=csi_q(23 downto 8);
					pst<=csi_q(7 downto 0);
					mhead<=ia24(cfh_q);
					pset<='0';
					pfound<='0';
					ppar<=(others=>'0');
					mk<=0;
					ct_ra<=(others=>'0');
					swait:=1;
					fdstate<=fs_plf2;
				when fs_plf2 =>
					--rule 1: its ID is recorded in the data of a sector before it: the nearest such place after the ID of the
					--sector before (as in #146, marks passed over are not used)
					if(mk>=tn)then
						fdstate<=fs_plf3;
					elsif(ct_q(31 downto 0)=mchrn)then
						mpar<=ct_q(51 downto 46);
						mrel<=ct_q(45 downto 32);
						csp_ra<=ct_q(51 downto 46);
						swait:=1;
						fdstate<=fs_plf2b;
					else
						mk<=mk+1;
						ct_ra<=std_logic_vector(ieee.numeric_std.to_unsigned((mk+1) mod 64,6));
						swait:=1;
					end if;
				when fs_plf2b =>
					--its first A1 is the data of the parent plus the place of the mark
					vpos:=("00" & csp_q(22 downto 9))+x"0030"+("00" & mrel);
					if(vpos>plast and (pfound='0' or vpos<ppos))then
						pfound<='1';
						ppar<=mpar;
						ppos<=vpos;
					end if;
					mk<=mk+1;
					ct_ra<=std_logic_vector(ieee.numeric_std.to_unsigned((mk+1) mod 64,6));
					swait:=1;
					fdstate<=fs_plf2;
				when fs_plf3 =>
					if(pfound='1')then
						phow<="01";
						pset<='1';
						pany<='1';
					end if;
					--a sector with a data CRC error, or one the d88 records as good, may hold the marks of sectors written over it: scan its data
					if(pst=x"b0" or pst=x"00")then
						ptstart<=tn;
						soff<=(others=>'0');
						sr<=(others=>'0');
						fdstate<=fs_pls0;
					else
						fdstate<=fs_plf8;
					end if;
				when fs_pls0 =>
					--scan its data
					if(soff>=mlen16)then
						fdstate<=fs_plf6;
					else
						ia_k:=ib_mhead; ia_ok:=io_s10; ia_s:=true;
						img_rd<='1';
						swait:=1;
						fdstate<=fs_pls1;
					end if;
				when fs_pls1 =>
					if(img_busy='0')then
						csb:=sr(55 downto 0) & img_rddat;
						if(soff>=x"0008" and tn<64 and csb(63 downto 32)=x"A1A1A1FE")then
							--A1 A1 A1 FE C H R N ends with this byte (on the byte boundaries of the data only)
							ct_wa<=std_logic_vector(ieee.numeric_std.to_unsigned(tn mod 64,6));
							ct_wd<=std_logic_vector(ieee.numeric_std.to_unsigned(mj mod 64,6)) & (soff(13 downto 0)-7) & csb(31 downto 0);
							ct_we<='1';
							tn<=tn+1;
						end if;
						sr(55 downto 0)<=csb(55 downto 0);
						soff<=soff+1;
						fdstate<=fs_pls0;
					end if;
				when fs_plf6 =>
					if(pset='1')then
						fdstate<=fs_plf8;
					else
						mq<=0;
						fdstate<=fs_plr0;
					end if;
				when fs_plr0 =>
					--rule 2: its own data holds the ID of a sector before it, one turn on
					if(mq>=mj)then
						fdstate<=fs_plf8;
					else
						csi_ra<=std_logic_vector(ieee.numeric_std.to_unsigned(mq mod 64,6));
						csp_ra<=std_logic_vector(ieee.numeric_std.to_unsigned(mq mod 64,6));
						swait:=1;
						fdstate<=fs_plr1;
					end if;
				when fs_plr1 =>
					ichrn<=csi_q(55 downto 24);
					ipos<="00" & csp_q(22 downto 9);
					mk<=ptstart;
					ct_ra<=std_logic_vector(ieee.numeric_std.to_unsigned(ptstart mod 64,6));
					swait:=1;
					fdstate<=fs_plr2;
				when fs_plr2 =>
					if(mk>=tn)then
						mq<=mq+1;
						fdstate<=fs_plr0;
					elsif(ct_q(31 downto 0)=ichrn)then
						--its data starts a turn before that ID less the place of the mark; not before the sector before it,
						--and in the turn
						vcand:=ipos+std_logic_vector(ieee.numeric_std.to_unsigned(6250-48,16))-("00" & ct_q(45 downto 32));
						if((("00" & ct_q(45 downto 32))<=ipos+std_logic_vector(ieee.numeric_std.to_unsigned(6250-48,16))) and vcand>=pnxt
							and vcand<=std_logic_vector(ieee.numeric_std.to_unsigned(6249-48,16)))then	-- its data starts in the turn
							ppos<=vcand;
							phow<="10";
							pset<='1';
							pany<='1';
						end if;
						fdstate<=fs_plf8;
					else
						mk<=mk+1;
						ct_ra<=std_logic_vector(ieee.numeric_std.to_unsigned((mk+1) mod 64,6));
						swait:=1;
					end if;
				when fs_plf8 =>
					--rule 3: else after the sector before it, as when laid out in order
					if(pset='1')then
						vpos:=ppos;
						vhow:=phow;
					elsif(mj=0)then
						vpos:=x"009e";
						vhow:="00";
					else
						vpos:=pnxt;
						vhow:="00";
					end if;
					if(vpos>x"1F68")then
						--past the end of the buffer: kept at 8040, so that the positions do not wrap and nothing of it is written below 8000
						vpos:=x"1F68";
					end if;
					vpos(15 downto 13):="000";	-- (the clamp leaves them 0; written out so that plast(15-13) and csp_wd(22) are seen constant)
					csp_wa<=std_logic_vector(ieee.numeric_std.to_unsigned(mj mod 64,6));
					csp_wd<=vpos(13 downto 0) & pfound & ppar & vhow;
					csp_we<='1';
					pnxt<=vpos+efflen(mlen16)+x"0058";	-- 48 to the data, its CRC, GAP3 26 and the sync
					plast<=vpos;
					mj<=mj+1;
					fdstate<=fs_plf0;
				when fs_plend =>
					csp_ra<=(others=>'0');
					if(pany='1')then
						--some sectors are placed in others: build the track at the planned places, not written back
						ovmode<='1';
						ovl_we<='1';
						ovl_wd<='1';
						tc_op:=tc_zero;
						trackwrdat<=x"024e";
						trackwr<='1';
						swait:=1;
						fdstate<=fs_plfill;
					else
						fdstate<=fs_gap0;
					end if;
				when fs_plfill =>
					--the track starts as GAP; the sectors are written over it, each at its place
					if(trackbusy='0')then
						if(track_curaddr<"01111101011111")then	-- 8031
							tc_op:=tc_inc;
							trackwr<='1';
							swait:=1;
						else
							tc_op:=tc_zero;
							bytecount<=80;
							fdstate<=fs_gap0;
						end if;
					end if;
				when fs_nxttrack =>
					if(haddr=x"00000000")then
						if(trackno<tracks)then
							ovl_we<='1';
							ovl_wd<='0';
							tc_op:=tc_zero;
							trackwrdat<=x"024e";	-- unformatted: MFM, as above
							trackwr<='1';
							fdstate<=fs_gap4;
						else
							fddone<='1';
							fdstate<=fs_IDLE;
						end if;
					else
						fdstate<=fs_loadshead;
					end if;
				when fs_svmode =>		-- the drives share diskmode: use the saved drive's mode
					if(emustate=es_fsave0)then
						diskmode<=diskmode0;
					else
						diskmode<=diskmode1;
					end if;
					ddmode<=haddr(28) or haddr(29);
					tbladdr<=x"07";
					swait:=2;
					fdstate<=fs_svsize;
				when fs_svsize =>
					scanlim<=tracklen;
					scan_fmwords<=(others=>'0');
					disksize<=ia24((haddr+x"000001ff") and x"fffffe00");
					disksize0<=haddr;
					curfsize<=svfsize;
					if(svfsize>=x"00000200" and svfsize<=((haddr+x"000001ff") and x"fffffe00"))then relok<='1'; else relok<='0'; end if;
					sizechg<='0';
					phdone<='0';
					tbladdr<=x"08";
					tc_op:=tc_zero;
					trackrd<='1';
					ambuf0:=(others=>'0');
					ambuf1:=(others=>'0');
					ambuf2:=(others=>'0');
					ambuf3:=(others=>'0');
					trackwrote<='0';
					newlen<=(others=>'0');
					idcnt<=0;
					swait:=2;
					fdstate<=fs_scantrack;
				when fs_scantrack =>
					if(trackbusy='0')then
						if((scan_fmwords=0 and track_curaddr<scanlim) or (scan_fmwords/=0 and ("0" & track_curaddr)+scan_fmwords<fdeturn))then	-- with FM words, stop at the end of the turn in time, as FDemu does
							ambuf3:=ambuf2;
							ambuf2:=ambuf1;
							ambuf1:=ambuf0;
							ambuf0:=trackrddat(9 downto 0);
							
							if(ambuf3=("11" & x"a1") and ambuf2=("11" & x"a1") and ambuf1=("11" & x"a1") and ambuf0=("10" & x"fe"))then
								idcnt<=1;
								scanlim<=tracklenm;
							elsif(ambuf0=("01" & x"fe"))then
								idcnt<=1;
							elsif(idcnt=4)then
								sectcount<=sectcount+1;
								newlen<=newlen+sectbytes(trackrddat(7 downto 0));
								idcnt<=0;
							elsif(idcnt/=0)then
								idcnt<=idcnt+1;
							end if;
							trackwrote<=trackwrote or trackrddat(10);
							if(trackrddat(9)='0')then
								scan_fmwords<=scan_fmwords+1;
							end if;
							tc_op:=tc_inc;
							trackrd<='1';
							swait:=2;
						else
							tc_op:=tc_zero;
							numsect<=sectcount;
							sectcount<=(others=>'0');
							cursecthead<=ia24(haddr);
							if(trackwrote='0' or ovl_q='1' or sectcount=x"0000")then
								fdstate<=fs_savenexttrack;
							elsif(haddr=x"00000000")then	-- formatted a track the image did not have
								if(relok='1' and relfit='1')then
									fdstate<=fs_reloc;
								else
									fdstate<=fs_savenexttrack;
								end if;
							else
								if(disksize0<curfsize)then
									bound<=disksize0;
								else
									bound<=curfsize;
								end if;
								allotidx<=(others=>'0');
								tbladdr<=x"08";
								swait:=2;
								fdstate<=fs_allot;
							end if;
						end if;
					end if;
				when fs_allot =>
					if(haddr>cursecthead and haddr<bound)then
						bound<=haddr;
					end if;
					if((allotidx+1)<tracks)then
						allotidx<=allotidx+1;
						tbladdr<=allotidx+x"09";
						swait:=2;
					else
						fdstate<=fs_allotchk;
					end if;
				when fs_allotchk =>
					if(bound<=cursecthead or (bound-cursecthead)<newlen)then
						if(relok='1' and relfit='1')then
							fdstate<=fs_reloc;
						else
							fdstate<=fs_savenexttrack;
						end if;
					else
						fdstate<=fs_putgo;
					end if;
				when fs_reloc =>
					if(phdone='0')then		-- first move in this save: write 0 to the entries that point past the data
						phdone<='1';
						allotidx<=(others=>'0');
						tbladdr<=x"08";
						swait:=2;
						fdstate<=fs_phscan;
					else
						cursecthead<=ia24(disksize);
						disksize<=ia24((disksize+newlen+x"000001ff") and x"fffffe00");
						sizechg<='1';
						wbyte<=0;
						fdstate<=fs_relocw;
					end if;
				when fs_phscan =>		-- tracktable reads entries past the disk size as 0, but the image keeps them,
										-- and a moved track would land where they point
					if(haddr=x"00000000" or haddr>=curfsize)then
						wbyte<=0;
						fdstate<=fs_phclrw;
					else
						fdstate<=fs_phnext;
					end if;
				when fs_phclrw =>
					if(img_busy='0')then
						ia_k:=ib_allot; ia_ok:=io_wb20; ia_s:=true;
						img_wrdat<=x"00";
						img_wr<='1';
						swait:=2;
						if(wbyte=3)then
							fdstate<=fs_phnext;
						else
							wbyte<=wbyte+1;
						end if;
					end if;
				when fs_phnext =>
					if((allotidx+1)<tracks)then
						allotidx<=allotidx+1;
						tbladdr<=allotidx+x"09";
						swait:=2;
						fdstate<=fs_phscan;
					else
						fdstate<=fs_reloc;
					end if;
				when fs_relocw =>		-- the new disk size first, then the table entry
					if(img_busy='0')then
						if(wbyte<4)then
							ia_k:=ib_zero; ia_ok:=io_wb1c; ia_s:=true;
							img_wrdat<=byteof(disksize,wbyte);
						else
							ia_k:=ib_track; ia_ok:=io_wbm4; ia_s:=true;
							img_wrdat<=byteof(cursecthead,wbyte-4);
						end if;
						img_wr<='1';
						swait:=2;
						if(wbyte=7)then
							fdstate<=fs_putgo;
						else
							wbyte<=wbyte+1;
						end if;
					end if;
				when fs_putgo =>
					ambuf0:=(others=>'0');
					ambuf1:=(others=>'0');
					ambuf2:=(others=>'0');
					ambuf3:=(others=>'0');
					tc_op:=tc_zero;
					trackrd<='1';
					swait:=2;
					fdstate<=fs_scaniam;
				when fs_scaniam =>
					if(trackbusy='0' and crcbusy='0')then
						ambuf3:=ambuf2;
						ambuf2:=ambuf1;
						ambuf1:=ambuf0;
						ambuf0:=trackrddat(9 downto 0);
						crcclr<='1';
						if(ambuf3=("11" & x"a1") and ambuf2=("11" & x"a1") and ambuf1=("11" & x"a1") and ambuf0=("10" & x"fe"))then
							crcwrdat<=x"a1";
							crcwr<='1';
							fdstate<=fs_crciam0;
						elsif(ambuf0=("01" & x"fe"))then
							crcwrdat<=x"fe";
							crcwr<='1';
							fdstate<=fs_stC;
						end if;
						tc_op:=tc_inc;
						trackrd<='1';
						swait:=2;
					end if;
				when fs_crciam0 =>
					if(crcbusy='0')then
						crcwrdat<=x"a1";
						crcwr<='1';
						fdstate<=fs_crciam1;
					end if;
				when fs_crciam1 =>
					if(crcbusy='0')then
						crcwrdat<=x"a1";
						crcwr<='1';
						fdstate<=fs_crciam2;
					end if;
				when fs_crciam2 =>
					if(crcbusy='0')then
						crcwrdat<=x"fe";
						crcwr<='1';
						fdstate<=fs_stc;
					end if;
				when fs_stC =>
					if(trackbusy='0' and img_busy='0' and crcbusy='0')then
						ia_k:=ib_cursect; ia_ok:=io_c; ia_oc:="00"&x"00"; ia_s:=true;
						img_wrdat<=trackrddat(7 downto 0);
						img_wr<='1';
						crcwrdat<=trackrddat(7 downto 0);
						crcwr<='1';
						tc_op:=tc_inc;
						trackrd<='1';
						swait:=2;
						fdstate<=fs_stH;
					end if;
				when fs_stH =>
					if(trackbusy='0' and img_busy='0' and crcbusy='0')then
						ia_k:=ib_cursect; ia_ok:=io_c; ia_oc:="00"&x"01"; ia_s:=true;
						img_wrdat<=trackrddat(7 downto 0);
						img_wr<='1';
						crcwrdat<=trackrddat(7 downto 0);
						crcwr<='1';
						tc_op:=tc_inc;
						trackrd<='1';
						swait:=2;
						fdstate<=fs_stR;
					end if;
				when fs_stR =>
					if(trackbusy='0' and img_busy='0' and crcbusy='0')then
						ia_k:=ib_cursect; ia_ok:=io_c; ia_oc:="00"&x"02"; ia_s:=true;
						img_wrdat<=trackrddat(7 downto 0);
						img_wr<='1';
						crcwrdat<=trackrddat(7 downto 0);
						crcwr<='1';
						tc_op:=tc_inc;
						trackrd<='1';
						swait:=2;
						fdstate<=fs_stN;
					end if;
				when fs_stN =>
					if(trackbusy='0' and img_busy='0' and crcbusy='0')then
						ia_k:=ib_cursect; ia_ok:=io_c; ia_oc:="00"&x"03"; ia_s:=true;
						img_wrdat<=trackrddat(7 downto 0);
						img_wr<='1';
						crcwrdat<=trackrddat(7 downto 0);
						crcwr<='1';
						case trackrddat(7 downto 0) is
						when x"00" =>
							sectlen<=x"0080";
						when x"01" =>
							sectlen<=x"0100";
						when x"02" =>
							sectlen<=x"0200";
						when x"03" =>
							sectlen<=x"0400";
						when x"04" =>
							sectlen<=x"0800";
						when x"05" =>
							sectlen<=x"1000";
						when x"06" =>
							sectlen<=x"2000";
						when x"07" =>
							sectlen<=x"4000";
						when others =>
							sectlen<=x"0001";
						end case;
						tc_op:=tc_inc;
						trackrd<='1';
						swait:=2;
						fdstate<=fs_chkicrch;
					end if;
				when fs_chkicrch =>
					if(trackbusy='0' and img_busy='0' and crcbusy='0')then
						if(trackrddat(7 downto 0)/=crcdat(15 downto 8))then
							sectstatus<=x"a0";
						else
							sectstatus<=x"00";
						end if;
						ia_k:=ib_cursect; ia_ok:=io_c; ia_oc:="00"&x"04"; ia_s:=true;
						img_wrdat<=numsect(7 downto 0);
						img_wr<='1';
						tc_op:=tc_inc;
						trackrd<='1';
						swait:=2;
						fdstate<=fs_chkicrcl;
					end if;
				when fs_chkicrcl =>
					if(trackbusy='0' and img_busy='0')then
						sig_s:=true;
						if(trackrddat(7 downto 0)/=crcdat(7 downto 0))then
							sectstatus<=x"a0";
						end if;
						ia_k:=ib_cursect; ia_ok:=io_c; ia_oc:="00"&x"05"; ia_s:=true;
						img_wrdat<=numsect(15 downto 8);
						img_wr<='1';
						tc_op:=tc_inc;
						trackrd<='1';
						swait:=2;
						fdstate<=fs_stmod;
					end if;
				when fs_stmod =>
					if(img_busy='0')then
						ia_k:=ib_cursect; ia_ok:=io_c; ia_oc:="00"&x"06"; ia_s:=true;
						if(trackrddat(9)='1')then
							img_wrdat<=x"00";
						else
							img_wrdat<=x"40";
						end if;
						img_wr<='1';
						swait:=2;
						fdstate<=fs_stsectsizel;
					end if;
				when fs_stsectsizel =>
					if(img_busy='0')then
						ia_k:=ib_cursect; ia_ok:=io_c; ia_oc:="00"&x"0e"; ia_s:=true;
						img_wrdat<=sectlen(7 downto 0);
						img_wr<='1';
						swait:=2;
						fdstate<=fs_stsectsizeh;
					end if;
				when fs_stsectsizeh =>
					if(img_busy='0')then
						ia_k:=ib_cursect; ia_ok:=io_c; ia_oc:="00"&x"0f"; ia_s:=true;
						img_wrdat<=sectlen(15 downto 8);
						img_wr<='1';
						swait:=2;
						fdstate<=fs_scandam;
						ambuf0:=(others=>'0');
						ambuf1:=(others=>'0');
						ambuf2:=(others=>'0');
						ambuf3:=(others=>'0');
						crcclr<='1';
					end if;
				when fs_scandam =>
					if(trackbusy='0' and crcbusy='0')then
						ambuf3:=ambuf2;
						ambuf2:=ambuf1;
						ambuf1:=ambuf0;
						ambuf0:=trackrddat(9 downto 0);
						crcclr<='1';
						if(ambuf3=("11" & x"a1") and ambuf2=("11" & x"a1") and ambuf1=("11" & x"a1") and ambuf0=("10" & x"f8"))then
							deleted<='1';
							crcwrdat<=x"a1";
							crcwr<='1';
							fdstate<=fs_crcdam0;
						elsif(ambuf3=("11" & x"a1") and ambuf2=("11" & x"a1") and ambuf1=("11" & x"a1") and ambuf0=("10" & x"fb"))then
							deleted<='0';
							crcwrdat<=x"a1";
							crcwr<='1';
							fdstate<=fs_crcdam0;
						elsif(ambuf0=("01" & x"f8"))then
							deleted<='1';
							fdstate<=fs_stdat;
							crcwrdat<=x"f8";
							crcwr<='1';
						elsif(ambuf0=("01" & x"fb"))then
							deleted<='0';
							fdstate<=fs_stdat;
							crcwrdat<=x"fb";
							crcwr<='1';
						end if;
						tc_op:=tc_inc;
						trackrd<='1';
						swait:=2;
					end if;
				when fs_crcdam0 =>
					if(crcbusy='0')then
						crcwrdat<=x"a1";
						crcwr<='1';
						fdstate<=fs_crcdam1;
					end if;
				when fs_crcdam1 =>
					if(crcbusy='0')then
						crcwrdat<=x"a1";
						crcwr<='1';
						fdstate<=fs_crcdam2;
					end if;
				when fs_crcdam2 =>
					if(crcbusy='0')then
						if(deleted='1')then
							crcwrdat<=x"f8";
						else
							crcwrdat<=x"fb";
						end if;
						crcwr<='1';
						fdstate<=fs_stdat;
					end if;
				when fs_stdat =>
					if(trackbusy='0' and img_busy='0' and crcbusy='0')then
						if(sectlen>x"0000")then
							ia_k:=ib_img; ia_ok:=io_c; ia_oc:="00"&x"01"; ia_s:=true;
							img_wrdat<=trackrddat(7 downto 0);
							img_wr<='1';
							crcwrdat<=trackrddat(7 downto 0);
							crcwr<='1';
							sectlen<=sectlen-1;
						else
							nxtsecthead<=ia24(img_addr+1);
							if(deleted='1')then
								sectstatus<=x"10";
							elsif(trackrddat(7 downto 0)/=crcdat(15 downto 8))then
								sectstatus<=x"b0";
							end if;
							fdstate<=fs_chkdatcrc;
						end if;
						tc_op:=tc_inc;
						trackrd<='1';
					end if;
				when fs_chkdatcrc =>
					if(trackbusy='0' and img_busy='0')then
						sig_s:=true;
						if(trackrddat(7 downto 0)/=crcdat(7 downto 0))then
							sectstatus<=x"b0";
						end if;
						ia_k:=ib_cursect; ia_ok:=io_c; ia_oc:="00"&x"07"; ia_s:=true;
						if(deleted='1')then
							img_wrdat<=x"10";
						else
							img_wrdat<=x"00";
						end if;
						img_wr<='1';
						swait:=2;
						fdstate<=fs_ststatus;
					end if;
				when fs_ststatus =>
					if(img_busy='0')then
						ia_k:=ib_cursect; ia_ok:=io_c; ia_oc:="00"&x"08"; ia_s:=true;
						img_wrdat<=sectstatus;
						img_wr<='1';
						
						if((sectcount+1)<numsect)then
							sectcount<=sectcount+1;
							cursecthead<=ia24(nxtsecthead);
							ambuf0:=(others=>'0');
							ambuf1:=(others=>'0');
							ambuf2:=(others=>'0');
							ambuf3:=(others=>'0');
							trackrd<='1';
							swait:=2;
							fdstate<=fs_scaniam;
						else
							fdstate<=fs_savenexttrack;
						end if;
					end if;
				when fs_savenexttrack =>
					if((trackno+1)<tracks)then
						trackno<=trackno+1;
						tbladdr<=trackno+x"09";
						ambuf0:=(others=>'0');
						ambuf1:=(others=>'0');
						ambuf2:=(others=>'0');
						ambuf3:=(others=>'0');
						trackwrote<='0';
						trackrd<='1';
						tc_op:=tc_zero;
						sectcount<=(others=>'0');
						newlen<=(others=>'0');
						idcnt<=0;
						scanlim<=tracklen;
						scan_fmwords<=(others=>'0');
						swait:=2;
						fdstate<=fs_scantrack;
					else
						img_sync<='1';
						swait:=2;
						fdstate<=fs_saveend;
					end if;
				when fs_saveend =>
					if(img_busy='0')then
						fddone<='1';
						fdstate<=fs_idle;
					end if;
				when others =>
				end case;
			end if;
			case tc_op is
				when tc_hold => null;
				when tc_inc => track_curaddr<=track_curaddr+1;
				when tc_zero => track_curaddr<=(others=>'0');
				when tc_csp => track_curaddr<=csp_q(22 downto 9)-12;
				when tc_bpos => track_curaddr<=bpos;
				when tc_last => track_curaddr<="01100001101010";
			end case;
			-- SSSIG: the 17 bytes of the name, then the CRC of the ID and of the data (with their marks) of each
			-- sector of track 0. A write-back that writes track 0 makes it again from what it writes, so it is
			-- the one the image gives when it is loaded again
			if(fdstate=fs_loadtbl0)then
				sigd:=x"00" & mist_buffdout;
				sig_s:=mist_buffwr='1' and mist_buffaddr<17;
			else
				sigd:=crcdat(7 downto 0) & crcdat(15 downto 8);	-- (swapped, or the same change in two sectors could cancel)
				sig_s:=sig_s and trackno=x"00";
			end if;
			if(fdstate=fs_idle)then
				sigw<=(others=>'1');
				sigup<='0';
			elsif(sig_s)then	-- (eight steps of the CRC polynomial)
				sigx:=sigw(15 downto 8) xor (x"0" & sigw(15 downto 12));
				sigw<=(sigw(7 downto 0) & x"00") xor (sigx(3 downto 0) & x"000") xor ("000" & sigx & "00000") xor (x"00" & sigx) xor sigd;
			end if;
			if(fdstate=fs_putgo and trackno=x"00")then
				sigup<='1';
			end if;
			if(fddone='1')then
				if(emustate=es_fload0 or (emustate=es_fsave0 and sigup='1'))then
					sig0<=sigw;
				elsif(emustate=es_fload1 or (emustate=es_fsave1 and sigup='1'))then
					sig1<=sigw;
				end if;
			end if;
			if(ia_s)then
				case ia_k is
					when ib_allot => ia_b:=(x"00000"&"00"&allotidx&"00");
					when ib_track => ia_b:=(x"00000"&"00"&trackno&"00");
					when ib_cursect => ia_b:=cursecthead;
					when ib_fh => ia_b:=fh_q;
					when ib_haddr => ia_b:=haddr;
					when ib_img => ia_b:=img_addr;
					when ib_mhead => ia_b:=mhead;
					when ib_nxtsect => ia_b:=nxtsecthead;
					when ib_ovl => ia_b:=ovlimg;
					when ib_ps => ia_b:=psaddr;
					when ib_zero => ia_b:=x"00000000";
				end case;
				case ia_ok is
					when io_c => ia_o:=x"00000"&"00"&ia_oc;
					when io_wb20 => ia_o:=x"00000020"+wbyte;
					when io_wbm4 => ia_o:=x"00000020"+(wbyte-4);
					when io_wb1c => ia_o:=x"0000001c"+wbyte;
					when io_s10 => ia_o:=x"00000010"+(x"0000"&soff);
					when io_s => ia_o:=(x"0000"&soff);
					when io_trk => ia_o:=(x"0000"&"00"&(track_curaddr+1-ovlstart));
				end case;
				img_addr<=ia24(ia_b+ia_o);	-- one adder for every image address the FSM sets
			end if;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				case to_integer(unsigned(DIR(178 downto 172))) is when 1 => fdstate<=fs_loadtbl0; when 2 => fdstate<=fs_loadtbl1; when 3 => fdstate<=fs_loadmode; when 4 => fdstate<=fs_loadshead; when 5 => fdstate<=fs_loadsheadw; when 6 => fdstate<=fs_loadsectorsl; when 7 => fdstate<=fs_loadsectorsh; when 8 => fdstate<=fs_psinit; when 9 => fdstate<=fs_psden; when 10 => fdstate<=fs_pslenl; when 11 => fdstate<=fs_pslenh; when 12 => fdstate<=fs_psadd; when 13 => fdstate<=fs_pschk; when 14 => fdstate<=fs_gap0; when 15 => fdstate<=fs_syncp; when 16 => fdstate<=fs_am0; when 17 => fdstate<=fs_am1; when 18 => fdstate<=fs_gap1; when 19 => fdstate<=fs_synci; when 20 => fdstate<=fs_iam0; when 21 => fdstate<=fs_iam1; when 22 => fdstate<=fs_iam2; when 23 => fdstate<=fs_C; when 24 => fdstate<=fs_H; when 25 => fdstate<=fs_R; when 26 => fdstate<=fs_N; when 27 => fdstate<=fs_crci0; when 28 => fdstate<=fs_crci1; when 29 => fdstate<=fs_ssizel; when 30 => fdstate<=fs_ssizeh; when 31 => fdstate<=fs_gap2; when 32 => fdstate<=fs_syncd; when 33 => fdstate<=fs_dam0; when 34 => fdstate<=fs_dam1; when 35 => fdstate<=fs_dam2; when 36 => fdstate<=fs_dat; when 37 => fdstate<=fs_crcd0; when 38 => fdstate<=fs_crcd1; when 39 => fdstate<=fs_gap3; when 40 => fdstate<=fs_gap4; when 41 => fdstate<=fs_nxtsector; when 42 => fdstate<=fs_nxttrack; when 43 => fdstate<=fs_scantrack; when 44 => fdstate<=fs_scaniam; when 45 => fdstate<=fs_crciam0; when 46 => fdstate<=fs_crciam1; when 47 => fdstate<=fs_crciam2; when 48 => fdstate<=fs_stC; when 49 => fdstate<=fs_stH; when 50 => fdstate<=fs_stR; when 51 => fdstate<=fs_stN; when 52 => fdstate<=fs_chkicrch; when 53 => fdstate<=fs_chkicrcl; when 54 => fdstate<=fs_stmod; when 55 => fdstate<=fs_stsectsizel; when 56 => fdstate<=fs_stsectsizeh; when 57 => fdstate<=fs_scandam; when 58 => fdstate<=fs_crcdam0; when 59 => fdstate<=fs_crcdam1; when 60 => fdstate<=fs_crcdam2; when 61 => fdstate<=fs_stdat; when 62 => fdstate<=fs_chkdatcrc; when 63 => fdstate<=fs_ststatus; when 64 => fdstate<=fs_svmode; when 65 => fdstate<=fs_svsize; when 66 => fdstate<=fs_allot; when 67 => fdstate<=fs_allotchk; when 68 => fdstate<=fs_reloc; when 69 => fdstate<=fs_phscan; when 70 => fdstate<=fs_phclrw; when 71 => fdstate<=fs_phnext; when 72 => fdstate<=fs_relocw; when 73 => fdstate<=fs_putgo; when 74 => fdstate<=fs_savenexttrack; when 75 => fdstate<=fs_ovs0; when 76 => fdstate<=fs_ovs1; when 77 => fdstate<=fs_ovs2; when 78 => fdstate<=fs_ovm0; when 79 => fdstate<=fs_ovm1; when 80 => fdstate<=fs_ovm2; when 81 => fdstate<=fs_ovm3; when 82 => fdstate<=fs_ovm4; when 83 => fdstate<=fs_ovm5; when 84 => fdstate<=fs_ovm6; when 85 => fdstate<=fs_ovm6s; when 86 => fdstate<=fs_ovm7; when 87 => fdstate<=fs_ovi0; when 88 => fdstate<=fs_ovi1s; when 89 => fdstate<=fs_ovi1; when 90 => fdstate<=fs_ovi2; when 91 => fdstate<=fs_ovi3; when 92 => fdstate<=fs_ovi4; when 93 => fdstate<=fs_ovi5; when 94 => fdstate<=fs_ovn0; when 95 => fdstate<=fs_ovn1; when 96 => fdstate<=fs_ovres; when 97 => fdstate<=fs_pl0; when 98 => fdstate<=fs_plh0; when 99 => fdstate<=fs_plh1; when 100 => fdstate<=fs_plh2; when 101 => fdstate<=fs_plh3; when 102 => fdstate<=fs_plh4; when 103 => fdstate<=fs_plh5; when 104 => fdstate<=fs_plh6; when 105 => fdstate<=fs_plh7; when 106 => fdstate<=fs_plf0; when 107 => fdstate<=fs_plf1; when 108 => fdstate<=fs_plf2; when 109 => fdstate<=fs_plf2b; when 110 => fdstate<=fs_plf3; when 111 => fdstate<=fs_pls0; when 112 => fdstate<=fs_pls1; when 113 => fdstate<=fs_plf6; when 114 => fdstate<=fs_plr0; when 115 => fdstate<=fs_plr1; when 116 => fdstate<=fs_plr2; when 117 => fdstate<=fs_plf8; when 118 => fdstate<=fs_plend; when 119 => fdstate<=fs_plfill; when 120 => fdstate<=fs_saveend; when others => fdstate<=fs_idle; end case;
				ovl<=DIR(179);
				ovlseen<=DIR(180);
				ovlsmall<=DIR(181);
				if(to_integer(unsigned(DIR(212 downto 182)))>(64)-(0))then fcnt<=0; else fcnt<=to_integer(unsigned(DIR(212 downto 182)))+(0); end if;
				ovlkeep<=DIR(213);
				ovlcopy<=DIR(214);
				if(to_integer(unsigned(DIR(245 downto 215)))>(64)-(0))then fn<=0; else fn<=to_integer(unsigned(DIR(245 downto 215)))+(0); end if;
				if(to_integer(unsigned(DIR(276 downto 246)))>(64)-(0))then bj<=0; else bj<=to_integer(unsigned(DIR(276 downto 246)))+(0); end if;
				bpos<=DIR(290 downto 277);
				t_we<=DIR(291);
				fp_we<=DIR(292);
				fh_we<=DIR(293);
				ovl_we<=DIR(294);
				t_ra<=DIR(299 downto 295);
				fp_ra<=DIR(305 downto 300);
				fh_ra<=DIR(311 downto 306);
				ovmode<=DIR(312);
				ct_we<=DIR(313);
				csi_we<=DIR(314);
				csp_we<=DIR(315);
				cfh_we<=DIR(316);
				ct_ra<=DIR(322 downto 317);
				csi_ra<=DIR(328 downto 323);
				csp_ra<=DIR(334 downto 329);
				cfh_ra<=DIR(340 downto 335);
				mfm<=DIR(341);
				trackno<=DIR(349 downto 342);
				track_curaddr<=DIR(363 downto 350);
				img_rd<=DIR(364);
				img_wr<=DIR(365);
				img_sync<=DIR(366);
				img_wrdat<=DIR(374 downto 367);
				trackrd<=DIR(375);
				trackwr<=DIR(376);
				tracksync<=DIR(377);
				crcclr<=DIR(378);
				crcwr<=DIR(379);
				crcwrdat<=DIR(387 downto 380);
				numsect<=DIR(403 downto 388);
				sectcount<=DIR(419 downto 404);
				fddone<=DIR(420);
				diskmode0<=DIR(422 downto 421);
				diskmode1<=DIR(424 downto 423);
				diskmode<=DIR(426 downto 425);
				ddmode<=DIR(427);
				dstep0<=DIR(428);
				dstep1<=DIR(429);
				trackwrote<=DIR(430);
				fde_modeset<=DIR(432 downto 431);
				img_unit<=DIR(433);
				tbladdr<=DIR(441 downto 434);
				wrprot<=DIR(443 downto 442);
				ddm<=DIR(445 downto 444);
				cursecthead<=x"00" & DIR(469 downto 446);	-- below 16MB (ia24)
				ovl_wd<=DIR(478);
				trackwrdat<=DIR(494 downto 479);
				if(to_integer(unsigned(DIR(525 downto 495)))>(2047)-(0))then bytecount<=0; else bytecount<=to_integer(unsigned(DIR(525 downto 495)))+(0); end if;
				pscnt<=DIR(541 downto 526);
				psaddr<=x"00" & DIR(565 downto 542);	-- below 16MB (ia24)
				pssum<=DIR(591 downto 574);
				pssum2<=DIR(605 downto 592);
				psov<=DIR(610);
				ps4k<=DIR(611);
				usestd<=DIR(612);
				pslen<=DIR(628 downto 613);
				sectstatus<=DIR(636 downto 629);
				deleted<=DIR(637);
				sectlen<=DIR(653 downto 638);
				nxtsecthead<=x"00" & DIR(677 downto 654);	-- below 16MB (ia24)
				ovlimg<=x"00" & DIR(709 downto 686);	-- below 16MB (ia24)
				if(to_integer(unsigned(DIR(748 downto 718)))>(127)-(0))then gap3sel<=0; else gap3sel<=to_integer(unsigned(DIR(748 downto 718)))+(0); end if;
				ovlstart<=DIR(762 downto 749);
				ovllen<=DIR(778 downto 763);
				soff<=DIR(794 downto 779);
				sr<=DIR(858 downto 795);
				if(to_integer(unsigned(DIR(889 downto 859)))>(64)-(0))then tn<=0; else tn<=to_integer(unsigned(DIR(889 downto 859)))+(0); end if;
				bcap<=DIR(903 downto 890);
				mhead<=x"00" & DIR(927 downto 904);	-- below 16MB (ia24)
				if(to_integer(unsigned(DIR(966 downto 936)))>(64)-(0))then mj<=0; else mj<=to_integer(unsigned(DIR(966 downto 936)))+(0); end if;
				if(to_integer(unsigned(DIR(997 downto 967)))>(64)-(0))then mk<=0; else mk<=to_integer(unsigned(DIR(997 downto 967)))+(0); end if;
				fany<=DIR(998);
				pgood<=DIR(999);
				ovlbad<=DIR(1000);
				sbyte<=DIR(1008 downto 1001);
				if(to_integer(unsigned(DIR(1039 downto 1009)))>(7)-(0))then sbit<=0; else sbit<=to_integer(unsigned(DIR(1039 downto 1009)))+(0); end if;
				t_wa<=DIR(1044 downto 1040);
				t_wd<=DIR(1090 downto 1045);
				fh_wa<=DIR(1096 downto 1091);
				fh_wd<=x"00" & DIR(1120 downto 1097);	-- below 16MB (ia24)
				mchrn<=DIR(1160 downto 1129);
				mlen16<=DIR(1184 downto 1169);
				mstb0<=DIR(1185);
				if(to_integer(unsigned(DIR(1223 downto 1193)))>(64)-(0))then mq<=0; else mq<=to_integer(unsigned(DIR(1223 downto 1193)))+(0); end if;
				fp_wa<=DIR(1229 downto 1224);
				fp_wd<=DIR(1244 downto 1230);
				pend<=DIR(1261 downto 1245);
				minstep<=DIR(1275 downto 1262);
				if(to_integer(unsigned(DIR(1306 downto 1276)))>(64)-(0))then ilo<=0; else ilo<=to_integer(unsigned(DIR(1306 downto 1276)))+(0); end if;
				prevok<=DIR(1307);
				ilopos<=DIR(1321 downto 1308);
				if(to_integer(unsigned(DIR(1352 downto 1322)))>(64)-(0))then ihi<=0; else ihi<=to_integer(unsigned(DIR(1352 downto 1322)))+(0); end if;
				ifill<=DIR(1366 downto 1353);
				inum<=DIR(1373 downto 1367);
				iq<=DIR(1394 downto 1381);
				ovacc<=DIR(1415 downto 1395);
				bcapn<=DIR(1436 downto 1423);
				if(to_integer(unsigned(DIR(1498 downto 1468)))>(64)-(0))then pn<=0; else pn<=to_integer(unsigned(DIR(1498 downto 1468)))+(0); end if;
				pany<=DIR(1562);
				pnxt<=DIR(1578 downto 1563);
				plast<=DIR(1594 downto 1579);
				pst<=DIR(1634 downto 1627);
				csi_wa<=DIR(1656 downto 1651);
				csi_wd<=DIR(1712 downto 1657);
				cfh_wa<=DIR(1718 downto 1713);
				cfh_wd<=x"00" & DIR(1742 downto 1719);	-- below 16MB (ia24)
				pset<=DIR(1751);
				pfound<=DIR(1752);
				ppar<=DIR(1758 downto 1753);
				mpar<=DIR(1795 downto 1790);
				mrel<=DIR(1809 downto 1796);
				ppos<=DIR(1825 downto 1810);
				phow<=DIR(1827 downto 1826);
				if(to_integer(unsigned(DIR(1858 downto 1828)))>(64)-(0))then ptstart<=0; else ptstart<=to_integer(unsigned(DIR(1858 downto 1828)))+(0); end if;
				ct_wa<=DIR(1936 downto 1931);
				ct_wd<=DIR(1988 downto 1937);
				ichrn<=DIR(2051 downto 2020);
				ipos<=DIR(2067 downto 2052);
				csp_wa<=DIR(2073 downto 2068);
				csp_wd<=DIR(2096 downto 2074);
				scanlim<=DIR(2128 downto 2097);
				scan_fmwords<=DIR(2142 downto 2129);
				disksize<=x"00" & DIR(2166 downto 2143);	-- below 16MB (ia24)
				disksize0<=DIR(2206 downto 2175);
				curfsize<=DIR(2238 downto 2207);
				relok<=DIR(2239);
				sizechg<=DIR(2240);
				phdone<=DIR(2241);
				newlen<=DIR(2273 downto 2242);
				if(to_integer(unsigned(DIR(2304 downto 2274)))>(4)-(0))then idcnt<=0; else idcnt<=to_integer(unsigned(DIR(2304 downto 2274)))+(0); end if;
				bound<=DIR(2336 downto 2305);
				allotidx<=DIR(2344 downto 2337);
				if(to_integer(unsigned(DIR(2375 downto 2345)))>(7)-(0))then wbyte<=0; else wbyte<=to_integer(unsigned(DIR(2375 downto 2345)))+(0); end if;
				img_addr<=x"00" & DIR(2399 downto 2376);	-- below 16MB (ia24)
				if(to_integer(unsigned(DIR(2438 downto 2408)))>(3)-(0))then swait:=0; else swait:=to_integer(unsigned(DIR(2438 downto 2408)))+(0); end if;
				ambuf0:=DIR(2448 downto 2439);
				ambuf1:=DIR(2458 downto 2449);
				ambuf2:=DIR(2468 downto 2459);
				ambuf3:=DIR(2478 downto 2469);
				sig0<=sig0;
				sig1<=sig1;
				sigw<=sigw;
				sigup<=sigup;
			elsif(HOLD='1')then
				sig0<=sig0;
				sig1<=sig1;
				sigw<=sigw;
				sigup<=sigup;
				fdstate<=fdstate;
				ovl<=ovl;
				ovlseen<=ovlseen;
				ovlsmall<=ovlsmall;
				fcnt<=fcnt;
				ovlkeep<=ovlkeep;
				ovlcopy<=ovlcopy;
				fn<=fn;
				bj<=bj;
				bpos<=bpos;
				t_we<=t_we;
				fp_we<=fp_we;
				fh_we<=fh_we;
				ovl_we<=ovl_we;
				t_ra<=t_ra;
				fp_ra<=fp_ra;
				fh_ra<=fh_ra;
				ovmode<=ovmode;
				ct_we<=ct_we;
				csi_we<=csi_we;
				csp_we<=csp_we;
				cfh_we<=cfh_we;
				ct_ra<=ct_ra;
				csi_ra<=csi_ra;
				csp_ra<=csp_ra;
				cfh_ra<=cfh_ra;
				mfm<=mfm;
				trackno<=trackno;
				track_curaddr<=track_curaddr;
				img_rd<=img_rd;
				img_wr<=img_wr;
				img_sync<=img_sync;
				img_wrdat<=img_wrdat;
				trackrd<=trackrd;
				trackwr<=trackwr;
				tracksync<=tracksync;
				crcclr<=crcclr;
				crcwr<=crcwr;
				crcwrdat<=crcwrdat;
				numsect<=numsect;
				sectcount<=sectcount;
				fddone<=fddone;
				diskmode0<=diskmode0;
				diskmode1<=diskmode1;
				diskmode<=diskmode;
				ddmode<=ddmode;
				dstep0<=dstep0;
				dstep1<=dstep1;
				trackwrote<=trackwrote;
				fde_modeset<=fde_modeset;
				img_unit<=img_unit;
				tbladdr<=tbladdr;
				wrprot<=wrprot;
				ddm<=ddm;
				cursecthead<=cursecthead;
				ovl_wd<=ovl_wd;
				trackwrdat<=trackwrdat;
				bytecount<=bytecount;
				pscnt<=pscnt;
				psaddr<=psaddr;
				pssum<=pssum;
				pssum2<=pssum2;
				psov<=psov;
				ps4k<=ps4k;
				usestd<=usestd;
				pslen<=pslen;
				sectstatus<=sectstatus;
				deleted<=deleted;
				sectlen<=sectlen;
				nxtsecthead<=nxtsecthead;
				ovlimg<=ovlimg;
				gap3sel<=gap3sel;
				ovlstart<=ovlstart;
				ovllen<=ovllen;
				soff<=soff;
				sr<=sr;
				tn<=tn;
				bcap<=bcap;
				mhead<=mhead;
				mj<=mj;
				mk<=mk;
				fany<=fany;
				pgood<=pgood;
				ovlbad<=ovlbad;
				sbyte<=sbyte;
				sbit<=sbit;
				t_wa<=t_wa;
				t_wd<=t_wd;
				fh_wa<=fh_wa;
				fh_wd<=fh_wd;
				mchrn<=mchrn;
				mlen16<=mlen16;
				mstb0<=mstb0;
				mq<=mq;
				fp_wa<=fp_wa;
				fp_wd<=fp_wd;
				pend<=pend;
				minstep<=minstep;
				ilo<=ilo;
				prevok<=prevok;
				ilopos<=ilopos;
				ihi<=ihi;
				ifill<=ifill;
				inum<=inum;
				iq<=iq;
				ovacc<=ovacc;
				bcapn<=bcapn;
				pn<=pn;
				pany<=pany;
				pnxt<=pnxt;
				plast<=plast;
				pst<=pst;
				csi_wa<=csi_wa;
				csi_wd<=csi_wd;
				cfh_wa<=cfh_wa;
				cfh_wd<=cfh_wd;
				pset<=pset;
				pfound<=pfound;
				ppar<=ppar;
				mpar<=mpar;
				mrel<=mrel;
				ppos<=ppos;
				phow<=phow;
				ptstart<=ptstart;
				ct_wa<=ct_wa;
				ct_wd<=ct_wd;
				ichrn<=ichrn;
				ipos<=ipos;
				csp_wa<=csp_wa;
				csp_wd<=csp_wd;
				scanlim<=scanlim;
				scan_fmwords<=scan_fmwords;
				disksize<=disksize;
				disksize0<=disksize0;
				curfsize<=curfsize;
				relok<=relok;
				sizechg<=sizechg;
				phdone<=phdone;
				newlen<=newlen;
				idcnt<=idcnt;
				bound<=bound;
				allotidx<=allotidx;
				wbyte<=wbyte;
				img_addr<=img_addr;
				swait:=swait_ss;
				ambuf0:=ambuf0_ss;
				ambuf1:=ambuf1_ss;
				ambuf2:=ambuf2_ss;
				ambuf3:=ambuf3_ss;
			end if;
			swait_ss<=swait;
			ambuf0_ss<=ambuf0;
			ambuf1_ss<=ambuf1;
			ambuf2_ss<=ambuf2;
			ambuf3_ss<=ambuf3;
		end if;
	end process;
	
	tracklenm<=	x"0000186a" when diskmode="00" else
					x"00001b58" when diskmode="01" else
					x"000030d4" when diskmode="10" else
					x"00003a98";
	tracklen<=	x"00000c35"	when diskmode="00" and mfm='0' else
					x"00000dac" when diskmode="01" and mfm='0' else
					x"0000186a" when diskmode="10" and mfm='0' else
					x"00001d4c" when diskmode="11" and mfm='0' else
					x"0000186a" when diskmode="00" and mfm='1' else
					x"00001b58" when diskmode="01" and mfm='1' else
					x"000030d4" when diskmode="10" and mfm='1' else
					x"00003a98" when diskmode="11" and mfm='1' else
					x"00000000";
	pslimit<=	std_logic_vector(ieee.numeric_std.to_unsigned( 6250,18)) when diskmode="00" else
				std_logic_vector(ieee.numeric_std.to_unsigned( 7000,18)) when diskmode="01" else
				std_logic_vector(ieee.numeric_std.to_unsigned(10416,18)) when diskmode="10" else
				std_logic_vector(ieee.numeric_std.to_unsigned(12500,18));
	-- one turn of FDemu in MFM words (its tracklen0..3): the limit in time for a track with FM words
	fdeturn<=	std_logic_vector(ieee.numeric_std.to_unsigned( 6250,18)) when diskmode="00" else
				std_logic_vector(ieee.numeric_std.to_unsigned( 8000,18)) when diskmode="01" else
				std_logic_vector(ieee.numeric_std.to_unsigned(10416,18)) when diskmode="10" else
				std_logic_vector(ieee.numeric_std.to_unsigned(12500,18));
	-- FM words written to the track being built, to tell if it fits in one turn in time
	process(sclk,rstn)begin
		if(rstn='0')then
			track_fmwords<=(others=>'0');
		elsif(sclk' event and sclk='1')then
			if(fdstate=fs_loadsheadw)then
				track_fmwords<=(others=>'0');
			elsif(trackwr='1' and trackwrdat(9)='0')then
				track_fmwords<=track_fmwords+1;
			end if;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				track_fmwords<=DIR(2492 downto 2479);
			elsif(HOLD='1')then
				track_fmwords<=track_fmwords;
			end if;
		end if;
	end process;

	tracks<=	x"54" when ddmode='0' else
				x"a4" when ddmode='1' else
				x"00";
	
		CRCG	:CRCGENN generic map(8,16) port map(
		POLY	=>"10000100000010001",
		DATA	=>crcwrdat,
		DIR		=>'0',
		WRITE	=>crcwr,
		BITIN	=>'0',
		BITWR	=>'0',
		CLR		=>crcclr,
		CLRDAT	=>x"ffff",
		CRC		=>crcdat,
		BUSY	=>crcbusy,
		DONE	=>open,
		CRCZERO	=>open,

		clk		=>sclk,
		rstn	=>rstn
	,SS_HOLD=>HOLD,SS_REG=>REG(3058 downto 3002),SS_DIRSet=>DIRSet,SS_DIR=>DIR(3058 downto 3002));

	
	fec	:fecbuf port map(
		address_a		=>fbaddr,
		address_b		=>fec_ramaddrl,
		clock_a			=>sclk,
		clock_b			=>sclk,
		data_a			=>trackwrdat,
		data_b			=>fec_ramwdat,
		wren_a			=>fbwr,
		wren_b			=>fec_ramwe,
		q_a				=>trackrddat,
		q_b				=>fec_ramrdat
	);
	
	trackaddr<=	cur_unit & trackno(6 downto 1) & '0' & trackno(0) & track_curaddr when ddmode='0' else
					cur_unit & trackno & track_curaddr;

	fbaddr<=trackaddr(7 downto 0);

	process(sclk,rstn)
	variable wrote	:std_logic;
	begin
		if(rstn='0')then
			curfbhaddr<=(others=>'1');
			fbufstate<=ss_idle;
			fec_ramrd_ss<='0';
			fec_ramwr_ss<='0';
			fec_ramaddrh_ss<=(others=>'0');
			fbwr<='0';
			wrote:='0';
			wrote_ss2<='0';
		elsif(sclk' event and sclk='1')then
			fbwr<='0';
			case fbufstate is
			when ss_idle =>
				if(trackrd='1')then
					if(curfbhaddr/=trackaddr(22 downto 8))then
						if(wrote='1')then
							fec_ramwr_ss<='1';
							fbufstate<=ss_rwrite;
						else
							fec_ramaddrh_ss<=trackaddr(22 downto 8);
							curfbhaddr<=trackaddr(22 downto 8);
							fec_ramrd_ss<='1';
							fbufstate<=ss_read;
						end if;
					end if;
				elsif(trackwr='1')then
					if(curfbhaddr=trackaddr(22 downto 8))then
						fbwr<='1';
						wrote:='1';
					else
						if(wrote='1')then
							fec_ramwr_ss<='1';
							fbufstate<=ss_write;
						else
							fec_ramaddrh_ss<=trackaddr(22 downto 8);
							curfbhaddr<=trackaddr(22 downto 8);
							fec_ramrd_ss<='1';
							fbufstate<=ss_wread;
						end if;
					end if;
				elsif(tracksync='1')then
					if(wrote='1')then
						fec_ramwr_ss<='1';
						fbufstate<=ss_sync;
					end if;
				end if;
			when ss_rwrite =>
				if(fec_rambusy='1')then
					fec_ramwr_ss<='0';
					fbufstate<=ss_rwrite2;
				end if;
			when ss_rwrite2 =>
				if(fec_rambusy='0')then
					fec_ramaddrh_ss<=trackaddr(22 downto 8);
					curfbhaddr<=trackaddr(22 downto 8);
					fec_ramrd_ss<='1';
					fbufstate<=ss_read;
				end if;
			when ss_read =>
				if(fec_rambusy='1')then
					fec_ramrd_ss<='0';
					fbufstate<=ss_read2;
				end if;
			when ss_read2 =>
				if(fec_rambusy='0')then
					fbufstate<=ss_idle;
					wrote:='0';
				end if;
			when ss_write =>
				if(fec_rambusy='1')then
					fec_ramwr_ss<='0';
					fbufstate<=ss_write2;
				end if;
			when ss_write2 =>
				if(fec_rambusy='0')then
					fec_ramaddrh_ss<=trackaddr(22 downto 8);
					curfbhaddr<=trackaddr(22 downto 8);
					fec_ramrd_ss<='1';
					wrote:='0';
					fbufstate<=ss_wread;
				end if;
			when ss_wread =>
				if(fec_rambusy='1')then
					fec_ramrd_ss<='0';
					fbufstate<=ss_wread2;
				end if;
			when ss_wread2 =>
				if(fec_rambusy='0')then
					fbwr<='1';
					wrote:='1';
					fbufstate<=ss_idle;
				end if;
			when ss_sync =>
				if(fec_rambusy='1')then
					fec_ramwr_ss<='0';
					fbufstate<=ss_sync2;
				end if;
			when ss_sync2 =>
				if(fec_rambusy='0')then
					wrote:='0';
					fbufstate<=ss_idle;
				end if;
			when others =>
				fbufstate<=ss_idle;
			end case;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				curfbhaddr<=DIR(2507 downto 2493);
				case to_integer(unsigned(DIR(2511 downto 2508))) is when 1 => fbufstate<=ss_rwrite; when 2 => fbufstate<=ss_rwrite2; when 3 => fbufstate<=ss_read; when 4 => fbufstate<=ss_read2; when 5 => fbufstate<=ss_wread; when 6 => fbufstate<=ss_wread2; when 7 => fbufstate<=ss_write; when 8 => fbufstate<=ss_write2; when 9 => fbufstate<=ss_sync; when 10 => fbufstate<=ss_sync2; when others => fbufstate<=ss_idle; end case;
				fec_ramrd_ss<=DIR(2512);
				fec_ramwr_ss<=DIR(2513);
				fec_ramaddrh_ss<=DIR(2528 downto 2514);
				fbwr<=DIR(2529);
				wrote:=DIR(2530);
			elsif(HOLD='1')then
				curfbhaddr<=curfbhaddr;
				fbufstate<=fbufstate;
				fec_ramrd_ss<=fec_ramrd_ss;
				fec_ramwr_ss<=fec_ramwr_ss;
				fec_ramaddrh_ss<=fec_ramaddrh_ss;
				fbwr<=fbwr;
				wrote:=wrote_ss2;
			end if;
			wrote_ss2<=wrote;
		end if;
	end process;
	
	trackbusy<=	'1' when trackrd='1' else
				'1' when trackwr='1' else
				'1' when tracksync='1' else
				'0' when fbufstate=ss_idle else
				'1';
	
	-- mfm0m<=	fdc_mfm when fdc_wrenn='0' else mfm0;
	-- mfm1m<=	fdc_mfm when fdc_wrenn='0' else mfm1;

	fdc_usel<=	"00" when fdc_useln="10" else
					"01" when fdc_useln="01" else
					"10";
	ovlwp<=ovlwpb(3) & ovlwpb(1) when fdc_siden='0' else ovlwpb(2) & ovlwpb(0);
	fdc_wprotn<=not (wrprot(0) or ovlwp(0)) when fdc_useln="10" else
					not (wrprot(1) or ovlwp(1)) when fdc_useln="01" else
					'1';
	fdc_motoren<=	not fdc_motorn(0) when fdc_useln(0)='0' else
						not fdc_motorn(1) when fdc_useln(1)='0' else
						'0';
	
	fde_ramaddr<=fde_ramaddrw(22 downto 0);
	fde	:FDemu generic map(fclkfreq,fdwait) port map(
		ramaddr		=>fde_ramaddrw,
		ramrdat		=>fde_ramrdat,
		ramwdat		=>fde_ramwdat,
		ramwr			=>fde_ramwr,
		ramwait		=>fde_ramwait,

		rdfdmode		=>"0000" & diskmode1 & diskmode0,
		curfdmode	=>fde_wrmode,
		modeset		=>"00" & fde_modeset,
		dstep		=>"00" & dstep1 & dstep0,
		-- wrote			=>fde_wrote,
		wprot			=>"00" & (wrprot or ovlwp),
		tracklen		=>fde_tracklen,
		fdenable		=>"00" & fdc_indiskb,
		
		USEL			=>fdc_usel,
		MOTOR			=>fdc_motoren,
		READY			=>open,
		WRENn			=>fdc_wrenn,
		WRBITn		=>fdc_wrbitn,
		WRFDMODE		=>fdc_dencity & fdc_trackwid,
		WRMFM			=>fdc_mfm,
		RDBITn		=>fde_rdbitn,
		STEPn			=>fdc_stepn,
		SDIRn			=>fdc_sdirn,
		track0n		=>fde_track0n,
		indexn		=>fde_indexn,
		siden			=>fdc_siden,

		clk			=>fclk,
		rstn			=>rstn
	,HOLD=>HOLD,REG=>REG(4126 downto 3059),DIRSet=>DIRSet,DIR=>DIR(4126 downto 3059),WRIDLE=>SSWRIDLE);
	fdc_track0n<=	fde_track0n when fdc_useln="10" else
						fde_track0n when fdc_useln="01" else
						'1';
	fdc_indexn<=	fde_indexn	when fdc_useln="10" else
						fde_indexn	when fdc_useln="01" else
						'1';
	fdc_rdbitn<=	fde_rdbitn	when fdc_useln="10" else
						fde_rdbitn	when fdc_useln="01" else
						'1';
	
	fdc_readyn<=fdc_motorn(0) when fdc_indiskb(0)='1' and fdc_useln(0)='0' else
					fdc_motorn(1) when fdc_indiskb(1)='1' and fdc_useln(1)='0' else
					'1';
	fdc_indisk<=fdc_indiskb;
	
	sasi_idsel<=	"00000001" when sasien='1' else
						"00000000";
	
	sasi	:sasidev port map(
		IDAT	=>sasi_din,
		ODAT	=>sasi_dout,
		SEL	=>sasi_sel,
		BSY	=>sasi_bsy,
		REQ	=>sasi_req,
		ACK	=>sasi_ack,
		IO		=>sasi_io,
		CD		=>sasi_cd,
		MSG	=>sasi_msg,
		RST	=>sasi_rst,
		
		idsel	=>sasi_idsel,
		
		id		=>open,
		unit	=>open,
		capacity	=>sasi_cap,
		lba		=>sasi_lba,
		rdreq		=>sasi_rdreq,
		wrreq		=>sasi_wrreq,
		sectaddr	=>sasi_sectaddr,
		rddat		=>sasi_sectrddat,
		wrdat		=>sasi_sectwrdat,
		sectbusy	=>sasi_bufbusy,
		
		clk		=>sclk,
		rstn		=>rstn
	);
	
	sasisectwr<=	mist_buffwr when emustate=es_sasi else '0';
	
	sasibuf	:sectram port map(
		address_a		=>mist_buffaddr,
		address_b		=>sasi_lba(0) & sasi_sectaddr,
		clock				=>sclk,
		data_a			=>mist_buffdout,
		data_b			=>sasi_sectwrdat,
		wren_a			=>sasisectwr,
		wren_b			=>sasibufwr,
		q_a				=>sasi_bufodat,
		q_b				=>sasi_sectrddat
	);
	
	mist_buffdin<=	sbuf_odat		when emustate=es_fload0 else
						sbuf_odat		when emustate=es_fload1 else
						sbuf_odat		when emustate=es_fsave0 else
						sbuf_odat		when emustate=es_fsave1 else
						sasi_bufodat	when emustate=es_sasi else
						sram_bufout		when emustate=es_sload else
						sram_bufout		when emustate=es_ssave else
						(others=>'0');
						
	process(sclk,rstn)
	variable wrote	:std_logic;
	variable swait	:integer range 0 to 2;
	begin
		if(rstn='0')then
			sasibufstate<=ss_idle;
			lba_sasi<=(others=>'0');
			cur_slba<=(others=>'1');
			wrote:='0';
			mist_rd_ss(bit_sasi)<='0';
			mist_wr_ss(bit_sasi)<='0';
			sasibufwr<='0';
			sasidone<='0';
			swait:=0;
			wrote_ss3<='0';
			swait_ss2<=0;
		elsif(sclk' event and sclk='1')then
			sasibufwr<='0';
			sasidone<='0';
			if(swait>0)then
				swait:=swait-1;
			else
				case sasibufstate is
				when ss_idle =>
					if(sasi_rdreq2='1')then
						if(sasi_lba(20 downto 1)/=cur_slba(19 downto 0))then
							if(wrote='1')then
								mist_wr_ss(bit_sasi)<='1';
								sasibufstate<=ss_rwrite;
							else
								cur_slba<=allzero(31 downto 20) & sasi_lba(20 downto 1);
								lba_sasi<=allzero(31 downto 20) & sasi_lba(20 downto 1);
								mist_rd_ss(bit_sasi)<='1';
								sasibufstate<=ss_read;
							end if;
						else
							sasidone<='1';
						end if;
					elsif(sasi_wrreq2='1')then
						if(sasi_lba(20 downto 1)=cur_slba(19 downto 0))then
							sasibufwr<='1';
							sasidone<='1';
						else
							if(wrote='1')then
								mist_wr_ss(bit_sasi)<='1';
								sasibufstate<=ss_write;
							else
								cur_slba<=allzero(31 downto 20) & sasi_lba(20 downto 1);
								lba_sasi<=allzero(31 downto 20) & sasi_lba(20 downto 1);
								mist_rd_ss(bit_sasi)<='1';
								sasibufstate<=ss_wread;
							end if;
						end if;
					elsif(sasi_syreq2='1')then
						if(wrote='1')then
							mist_wr_ss(bit_sasi)<='1';
							sasibufstate<=ss_sync;
						else
							sasidone<='1';
						end if;
					end if;
				when ss_rwrite =>
					if(mist_ack(bit_sasi)='1')then
						mist_wr_ss(bit_sasi)<='0';
						sasibufstate<=ss_rwrite2;
					end if;
				when ss_rwrite2 =>
					if(mist_ack(bit_sasi)='0')then
						wrote:='0';
						cur_slba<=allzero(31 downto 20) & sasi_lba(20 downto 1);
						lba_sasi<=allzero(31 downto 20) & sasi_lba(20 downto 1);
						mist_rd_ss(bit_sasi)<='1';
						sasibufstate<=ss_read;
					end if;
				when ss_read =>
					if(mist_ack(bit_sasi)='1')then
						mist_rd_ss(bit_sasi)<='0';
						sasibufstate<=ss_read2;
					end if;
				when ss_read2 =>
					if(mist_ack(bit_sasi)='0')then
						sasidone<='1';
						sasibufstate<=ss_idle;
					end if;
				when ss_write =>
					if(mist_ack(bit_sasi)='1')then
						mist_wr_ss(bit_sasi)<='0';
						sasibufstate<=ss_write2;
					end if;
				when ss_write2 =>
					if(mist_ack(bit_sasi)='0')then
						cur_slba<=allzero(31 downto 20) & sasi_lba(20 downto 1);
						lba_sasi<=allzero(31 downto 20) & sasi_lba(20 downto 1);
						mist_rd_ss(bit_sasi)<='1';
						wrote:='0';
						sasibufstate<=ss_wread;
					end if;
				when ss_wread =>
					if(mist_ack(bit_sasi)='1')then
						mist_rd_ss(bit_sasi)<='0';
						sasibufstate<=ss_wread2;
					end if;
				when ss_wread2 =>
					if(mist_ack(bit_sasi)='0')then
						sasibufwr<='1';
						wrote:='1';
						sasidone<='1';
						sasibufstate<=ss_idle;
					end if;
				when ss_sync =>
					if(mist_ack(bit_sasi)='1')then
						mist_wr_ss(bit_sasi)<='0';
						sasibufstate<=ss_sync2;
					end if;
				when ss_sync2 =>
					if(mist_ack(bit_sasi)='0')then
						wrote:='0';
						sasidone<='1';
						sasibufstate<=ss_idle;
					end if;
				when others =>
					sasibufstate<=ss_idle;
				end case;
			end if;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				case to_integer(unsigned(DIR(2534 downto 2531))) is when 1 => sasibufstate<=ss_rwrite; when 2 => sasibufstate<=ss_rwrite2; when 3 => sasibufstate<=ss_read; when 4 => sasibufstate<=ss_read2; when 5 => sasibufstate<=ss_wread; when 6 => sasibufstate<=ss_wread2; when 7 => sasibufstate<=ss_write; when 8 => sasibufstate<=ss_write2; when 9 => sasibufstate<=ss_sync; when 10 => sasibufstate<=ss_sync2; when others => sasibufstate<=ss_idle; end case;
				lba_sasi<=DIR(2566 downto 2535);
				cur_slba<=DIR(2598 downto 2567);
				mist_rd_ss(bit_sasi)<=DIR(131);
				mist_wr_ss(bit_sasi)<=DIR(135);
				sasibufwr<=DIR(2599);
				sasidone<=DIR(2600);
				wrote:=DIR(2601);
				if(to_integer(unsigned(DIR(2632 downto 2602)))>(2)-(0))then swait:=0; else swait:=to_integer(unsigned(DIR(2632 downto 2602)))+(0); end if;
			elsif(HOLD='1')then
				sasibufstate<=sasibufstate;
				lba_sasi<=lba_sasi;
				cur_slba<=cur_slba;
				mist_rd_ss(bit_sasi)<=mist_rd_ss(bit_sasi);
				mist_wr_ss(bit_sasi)<=mist_wr_ss(bit_sasi);
				sasibufwr<=sasibufwr;
				sasidone<=sasidone;
				wrote:=wrote_ss3;
				swait:=swait_ss2;
			end if;
			-- without SASI its requests are tied off and the machine never leaves ss_idle: said here so that synthesis sees it
			if(not sasiuse)then
				sasibufstate<=ss_idle;
				mist_rd_ss(bit_sasi)<='0';
				mist_wr_ss(bit_sasi)<='0';
			end if;
			wrote_ss3<=wrote;
			swait_ss2<=swait;
		end if;
	end process;
	
	sramwr<=	"00" when sram_wp='0' else
				"00" when sram_cs='0' else
				sram_wr;
	
	sram_bufwr<=	mist_buffwr when emustate=es_sload else
						mist_buffwr	when emustate=es_ssave else
						'0';
	
	-- sramcont is not saved (its inputs are tied off in SUBunitsMiSTer): while frozen it gets no request,
	-- whatever the words being written put in the registers that ask it
	sram_ldreqg<=sram_ldreq and not HOLD;
	sram_streqg<=sram_streq and not HOLD;
	SRAMG: if(sramuse)generate
	sram	:sramcont port map(
		addr	=>sram_addr,
		rdat	=>sram_rdat,
		wdat	=>sram_wdat,
		wr		=>sramwr,
		
		ldreq		=>sram_ldreqg,
		streq		=>sram_streqg,
		done		=>sramdone,

		mist_rd	=>mist_rd_ss(bit_sram),
		mist_wr	=>mist_wr_ss(bit_sram),
		mist_ack	=>mist_ack(bit_sram),
		
		mist_lba		=>lba_sram,
		mist_addr	=>mist_buffaddr,
		mist_wdat	=>mist_buffdout,
		mist_rdat	=>sram_bufout,
		mist_we		=>sram_bufwr,
		
		clk		=>sclk,
		rstn		=>rstn
	);						
	end generate;
	SRAMN: if(not sramuse)generate
		sram_rdat<=(others=>'0');
		sramdone<='0';
		mist_rd_ss(bit_sram)<='0';
		mist_wr_ss(bit_sram)<='0';
		lba_sram<=(others=>'0');
		sram_bufout<=(others=>'0');
	end generate;
						
	--tables of the long sector layout
	process(sclk)begin
		if(sclk' event and sclk='1')then
			if(t_we='1')then
				tram(conv_integer(t_wa))<=t_wd;
			end if;
			t_q<=tram(conv_integer(t_ra));
			if(fp_we='1')then
				fpram(conv_integer(fp_wa))<=fp_wd;
			end if;
			fp_q<=fpram(conv_integer(fp_ra));
			if(fh_we='1')then
				fhram(conv_integer(fh_wa))<=fh_wd(23 downto 0);
			end if;
			fh_q<=x"00" & fhram(conv_integer(fh_ra));
			if(ct_we='1')then
				ctram(conv_integer(ct_wa))<=ct_wd;
			end if;
			ct_q<=ctram(conv_integer(ct_ra));
			if(csi_we='1')then
				csiram(conv_integer(csi_wa))<=csi_wd;
			end if;
			csi_q<=csiram(conv_integer(csi_ra));
			if(csp_we='1')then
				cspram(conv_integer(csp_wa))<=csp_wd;
			end if;
			csp_q<=cspram(conv_integer(csp_ra));
			if(cfh_we='1')then
				cfhram(conv_integer(cfh_wa))<=cfh_wd(23 downto 0);
			end if;
			cfh_q<=x"00" & cfhram(conv_integer(cfh_ra));
			if(ovl_we='1')then
				ovlram(conv_integer(img_unit & trackno))<=ovl_wd;
				ovlram_b(conv_integer(img_unit & trackno))<=ovl_wd;
			end if;
			ovl_qr<=ovlram(conv_integer(img_unit & trackno));
			--head position of the selected drive (fclk; it changes only on a step)
			fdtrk1<=fde_ramaddrw(23 downto 14);
			fdtrk2<=fdtrk1;
			if(fdtrk2(9)='0')then
				headpos(conv_integer(fdtrk2(8 downto 8)))<=fdtrk2(7 downto 1);
			end if;
			--look up drive & side wpsel; 2D: two head steps per track, odd positions hold no track
			--(it runs on while HOLD is '1': after a load ovlwpb is then that of the heads loaded)
			wpsel<=wpsel+1;
			wpselq<=wpsel;
			wpq<=ovlram_b(conv_integer(wp_ra));
			ovl_of<='0';
			if(ddm(conv_integer(wpsel(1 downto 1)))='1')then
				wpval<='1';
			else
				wpval<=not headpos(conv_integer(wpsel(1 downto 1)))(0);
			end if;
			ovlwpb(conv_integer(wpselq))<=wpq and wpval;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				t_q<=DIR(2678 downto 2633);
				fp_q<=DIR(2693 downto 2679);
				fh_q<=x"00" & DIR(2717 downto 2694);	-- below 16MB (ia24)
				ct_q<=DIR(2777 downto 2726);
				csi_q<=DIR(2833 downto 2778);
				csp_q<=DIR(2856 downto 2834);
				cfh_q<=x"00" & DIR(2880 downto 2857);	-- below 16MB (ia24)
				ovl_of<='1'; ovl_ov<=DIR(2889);
				fdtrk1<=DIR(2899 downto 2890);
				fdtrk2<=DIR(2909 downto 2900);
				headpos(0)<=DIR(2910+0*((6)-(0)+1)+((6)-(0)+1)-1 downto 2910+0*((6)-(0)+1)); headpos(1)<=DIR(2910+1*((6)-(0)+1)+((6)-(0)+1)-1 downto 2910+1*((6)-(0)+1));
			elsif(HOLD='1')then
				t_q<=t_q;
				fp_q<=fp_q;
				fh_q<=fh_q;
				ct_q<=ct_q;
				csi_q<=csi_q;
				csp_q<=csp_q;
				cfh_q<=cfh_q;
				ovl_of<='1'; ovl_ov<=ovl_q;
				fdtrk1<=fdtrk1;
				fdtrk2<=fdtrk2;
				headpos<=headpos;
			end if;
		end if;
	end process;

	ovl_q<=ovl_ov when ovl_of='1' else ovl_qr;
	wp_ra<=wpsel(1) & headpos(conv_integer(wpsel(1 downto 1))) & wpsel(0) when ddm(conv_integer(wpsel(1 downto 1)))='1' else
		wpsel(1) & '0' & headpos(conv_integer(wpsel(1 downto 1)))(6 downto 1) & wpsel(0);
	-- Save and restore: idle now and on the clock before. Then the clock that left the last transfer state
	-- (and set a RAM write enable or a strobe with it) is past, every *_we and strobe is 0, and the transfer
	-- registers that the next transfer writes before it reads them are not read again before
	-- that. ssidle_d is outside the machine (not in REG): it only says when a save may be kept
	ssidle_c<='1' when emustate=es_IDLE and fdstate=fs_idle and proc_begin='0' and sbufstate=ss_idle and fbufstate=ss_idle and sasibufstate=ss_idle else '0';
	process(sclk,rstn)begin
		if(rstn='0')then
			ssidle_d<='0';
		elsif(sclk' event and sclk='1')then
			ssidle_d<=ssidle_c;
		end if;
	end process;
	SSIDLE<=ssidle_c and ssidle_d;
	SSSIG(31 downto 16)<=sig1 when fdc_indiskb(1)='1' else (others=>'0');
	SSSIG(15 downto 0)<=sig0 when fdc_indiskb(0)='1' else (others=>'0');
	SSDK<=diskmode1(1) & fde_wrmode(3) & diskmode0(1) & fde_wrmode(1) & ddm & fdc_indiskb;

	REG(2930+4-1 downto 0)<=ovlwpb &
		wpval &
		wpq &
		wpselq &
		wpsel &
		headpos(1) & headpos(0) &
		fdtrk2 &
		fdtrk1 &
		ovl_q &
		cfh_q &
		csp_q &
		csi_q &
		ct_q &
		fh_q &
		fp_q &
		t_q &
		std_logic_vector(to_unsigned(swait_ss2-(0),31)) &
		wrote_ss3 &
		sasidone &
		sasibufwr &
		cur_slba &
		lba_sasi &
		std_logic_vector(to_unsigned(sbufstate_t'pos(sasibufstate),4)) &
		wrote_ss2 &
		fbwr &
		fec_ramaddrh_ss &
		fec_ramwr_ss &
		fec_ramrd_ss &
		std_logic_vector(to_unsigned(sbufstate_t'pos(fbufstate),4)) &
		curfbhaddr &
		track_fmwords &
		ambuf3_ss &
		ambuf2_ss &
		ambuf1_ss &
		ambuf0_ss &
		std_logic_vector(to_unsigned(swait_ss-(0),31)) &
		img_addr &
		std_logic_vector(to_unsigned(wbyte-(0),31)) &
		allotidx &
		bound &
		std_logic_vector(to_unsigned(idcnt-(0),31)) &
		newlen &
		phdone &
		sizechg &
		relok &
		curfsize &
		disksize0 &
		disksize &
		scan_fmwords &
		scanlim &
		csp_wd &
		csp_wa &
		ipos &
		ichrn &
		"0000000000000000000000000000000" &
		ct_wd &
		ct_wa &
		"00000000000000000000000000000000000000000000000000000000" &
		"0000000000000000" &
		std_logic_vector(to_unsigned(ptstart-(0),31)) &
		phow &
		ppos &
		mrel &
		mpar &
		"0000000000000000000000000000000" &
		ppar &
		pfound &
		pset &
		cfh_wd &
		cfh_wa &
		csi_wd &
		csi_wa &
		"0000000000000000" &
		pst &
		"00000000000000000000000000000000" &
		plast &
		pnxt &
		pany &
		"0000000000000000000000000000000" &
		"00000000000000000000000000000000" &
		std_logic_vector(to_unsigned(pn-(0),31)) &
		"0000000000000000000000000000000" &
		bcapn &
		("0000000" & ovacc) &
		iq &
		("0000000" & inum) &
		ifill &
		std_logic_vector(to_unsigned(ihi-(0),31)) &
		ilopos &
		prevok &
		std_logic_vector(to_unsigned(ilo-(0),31)) &
		minstep &
		pend &
		fp_wd &
		fp_wa &
		std_logic_vector(to_unsigned(mq-(0),31)) &
		"0000000" & mstb0 &
		mlen16 &
		"00000000" &
		mchrn &
		fh_wd &
		fh_wa &
		t_wd &
		t_wa &
		std_logic_vector(to_unsigned(sbit-(0),31)) &
		sbyte &
		ovlbad &
		pgood &
		fany &
		std_logic_vector(to_unsigned(mk-(0),31)) &
		std_logic_vector(to_unsigned(mj-(0),31)) &
		mhead &
		bcap &
		std_logic_vector(to_unsigned(tn-(0),31)) &
		sr &
		soff &
		ovllen &
		ovlstart &
		std_logic_vector(to_unsigned(gap3sel-(0),31)) &
		ovlimg &
		nxtsecthead &
		sectlen &
		deleted &
		sectstatus &
		pslen &
		usestd &
		ps4k &
		psov &
		("0000" & pssum2) &
		pssum &
		psaddr &
		pscnt &
		std_logic_vector(to_unsigned(bytecount-(0),31)) &
		trackwrdat &
		ovl_wd &
		cursecthead &
		ddm &
		wrprot &
		tbladdr &
		img_unit &
		fde_modeset &
		trackwrote &
		dstep1 &
		dstep0 &
		ddmode &
		diskmode &
		diskmode1 &
		diskmode0 &
		fddone &
		sectcount &
		numsect &
		crcwrdat &
		crcwr &
		crcclr &
		tracksync &
		trackwr &
		trackrd &
		img_wrdat &
		img_sync &
		img_wr &
		img_rd &
		track_curaddr &
		trackno &
		mfm &
		cfh_ra &
		csp_ra &
		csi_ra &
		ct_ra &
		cfh_we &
		csp_we &
		csi_we &
		ct_we &
		ovmode &
		fh_ra &
		fp_ra &
		t_ra &
		ovl_we &
		fh_we &
		fp_we &
		t_we &
		bpos &
		std_logic_vector(to_unsigned(bj-(0),31)) &
		std_logic_vector(to_unsigned(fn-(0),31)) &
		ovlcopy &
		ovlkeep &
		std_logic_vector(to_unsigned(fcnt-(0),31)) &
		ovlsmall &
		ovlseen &
		ovl &
		std_logic_vector(to_unsigned(fdstate_t'pos(fdstate),7)) &
		wrote_ss &
		sbufwr &
		cur_unit &
		cur_lba &
		mist_wr_ss &
		mist_rd_ss &
		lba_fdd &
		std_logic_vector(to_unsigned(sbufstate_t'pos(sbufstate),4)) &
		sasispend_ss &
		sasirpend_ss &
		sasiwpend_ss &
		sload_ss &
		sstore_ss &
		fdstore_ss &
		fdload_ss &
		lmount_ss &
		fsize1 &
		fsize0 &
		svmount &
		sasien &
		sramen &
		sram_streq &
		sram_ldreq &
		sasi_syreq2 &
		sasi_wrreq2 &
		sasi_rdreq2 &
		sasi_bufbusy &
		fdloading_ss &
		fdc_indiskb &
		proc_begin &
		std_logic_vector(to_unsigned(emustate_t'pos(emustate),3));
end rtl;
	

