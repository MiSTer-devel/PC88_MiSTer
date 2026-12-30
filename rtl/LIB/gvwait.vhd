-- Copyright (C) 2026 Yoshiaki Okuyama
-- SPDX-License-Identifier: GPL-2.0-or-later

library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

--Adds wait states to CPU reads and writes of graphic VRAM.
--A real FH waits longer while the screen is drawn than in the vertical
--retrace: at 8MHz 4 drawn and 2 in the retrace, at 4MHz 2 drawn and none in
--the retrace, as measured part by part. Some drawn accesses wait one more, by
--the text clock windows given below.
--Whether an access counts as drawn or retrace is taken from VRTC when it
--starts. The same rule is used in 31kHz timing.
--These counts come on top of the wait of a main RAM access (1 at 8MHz, none
--at 4MHz), and the sum is the whole wait of the access: every ce_f sample of
--the access is counted, also while another wait holds the CPU, so the access
--takes the larger of the two. On a real FH a write to graphic VRAM waits as
--long as a read, while the SDRAM of the core takes one more state on a write.
--In 24kHz timing, writes that follow each other closely wait more while the
--screen is drawn. GVWQ gives that part: while QWAIT is high, no sample is
--counted, so the write waits and the two waits add up. QWAIT can only rise
--before the first wait is taken there, as it is decided when the write
--starts. An access with no wait to take (in the retrace at 4MHz) does not
--wait for QWAIT; there every state is a slot, so the oldest write goes out
--as soon as it is minage states old.
--The opcode fetch wait of M1WAIT is the exception: those samples are not
--counted, so it still adds to these waits as before.
--Once the CPU has seen WAIT_n high in an access, the wait stays off until the
--access ends, even if FAST or en changes.
--In 15kHz timing at 4MHz the FH waits one more state (3 instead of 2) on some
--drawn accesses. The waits measured over many access intervals fit a model
--where an access waits more when it starts in an 8% window of the 8-dot text
--clock. That clock runs on its own crystal, 2.2313 CPU states from the nominal
--crystals, so ph keeps its phase in CPU states (29370 of 65536 a state). On
--the FH the edges of the window are not sharp: loops with one access each, 21
--to 60 states long, fit only when the phase taken for the window is spread by
--about 2% of the text clock. rnd gives that spread, a roughly uniform offset
--of up to 3.5% either way, new for every access. Only the width of the window
--shows in the waits, not where it sits, so it is put at phase 0.
--This was measured in V2; the other modes that use these waits take the same
--rule.
--In 24kHz timing at 4MHz the FH also waits one more state on some drawn
--accesses, by the same kind of window on its own 8-dot text clock (1.51757 CPU
--states from the nominal crystals), 16% wide. There the window opens only on
--the lines whose graphic VRAM the screen reads, and only while the line is
--drawn (HRET low): in 200-line modes that is every other line, in 400-line
--mode every line. On a real FH the extra wait in 400-line mode is twice that
--in 200-line mode, as this gives. Which line of a pair is read does not show in
--the waits, so ln just turns over at every line.
--At 8MHz the FH waits 4 states on a drawn access, and more when it starts in
--a window of the text clock. In 15kHz timing the text clock is the nominal
--4.4627 states and the window 30% of it, open only while a line is drawn
--(HRET low). An access that starts in the window waits for it to close, as
--taken from the phase where it starts: two more states in the first 12% of
--the text clock, one more in the rest of the window. This fits FH timings of
--35 loop lengths from 31 to 73 states, of reads as of writes, and matches
--loops with two writes each, which were not used for the fit. In 24kHz
--timing the text clock is the nominal 3.0351 states and the window 48% of it,
--open only on the lines the screen reads while they are drawn (as above): two
--more states in the first 14% of the text clock, one more in the rest of the
--window. This is the best fit to FH timings of loops measured from outside;
--loops with two accesses a pass are still up to about 0.2% off the FH.
--The FH has no 31kHz timing to measure; at 8MHz the core takes the 15kHz
--values there.
entity GVWAIT is
port(
	SEL		:in std_logic;	-- GVRAM read or write strobe is out
	M1W		:in std_logic;	-- '1' while the M1WAIT opcode fetch wait holds the CPU
	FAST	:in std_logic;	-- '1' at 8MHz
	en		:in std_logic;

	WAITn	:out std_logic;

	clk		:in std_logic;
	ce_f	:in std_logic;
	rstn	:in std_logic;

	VRTC	:in std_logic;	-- '1' in the vertical retrace
	QWAIT	:in std_logic;	-- '1' while GVWQ holds a write back
	PH15	:in std_logic;	-- '1' in 15kHz timing: take the text clock phase
	PH24	:in std_logic;	-- '1' in 24kHz timing: the same, using the 24kHz text clock
	L200	:in std_logic;	-- '1' in 200-line modes: the screen reads every other line
	HRET	:in std_logic;	-- '1' in the horizontal retrace

	--Save and restore: while HOLD is '1' every register keeps its value, REG shows
	--them all, and DIRSet, given while HOLD is '1', loads back what REG showed (DIR is
	--not checked). All zero in REG is harmless.
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(43 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(43 downto 0)	:=(others=>'0')
);
end GVWAIT;

architecture rtl of GVWAIT is
signal	cnt		:integer range 0 to 7;	-- waits taken in this access
signal	target	:integer range 0 to 7;
signal	base	:integer range 0 to 1;	-- the wait of a main RAM access
signal	tgtd	:integer range 0 to 7;
signal	tgtr	:integer range 0 to 7;
signal	lsel	:std_logic;
signal	done	:std_logic;	-- the CPU has passed the wait in this access
signal	lret	:std_logic;	-- VRTC taken when the access started
signal	ret		:std_logic;
constant PHSTEP	:integer:=29370;	-- 65536/2.23135 rounded down: one CPU state
constant PHW	:integer:=5243;		-- 8% of the text clock
constant PHSTEP24:integer:=43185;	-- 65536/1.51757 rounded: one CPU state in 24kHz timing
constant PHW24	:integer:=10486;	-- 16% of the 24kHz text clock
constant PHSTEP8:integer:=14685;	-- 65536/4.4627 rounded: one 8MHz state in 15kHz timing
constant PHW8	:integer:=19661;	-- 30% of the 15kHz text clock
constant PHW8B	:integer:=7913;		-- the first 12% of the 15kHz text clock, where the wait is two
constant PHSTEP824:integer:=21593;	-- 65536/3.0351 rounded: one 8MHz state in 24kHz timing
constant PHW824	:integer:=31457;	-- 48% of the 24kHz text clock, on the lines the screen reads
constant PHW824B:integer:=9175;		-- the first 14% of the 24kHz text clock, where the wait is two
signal	step	:integer range 0 to 65535;
signal	wid		:integer range 0 to 65535;
signal	widb	:integer range 0 to 65535;	-- the head of the window, where the wait is two (8MHz)
signal	lhret	:std_logic;
signal	ln		:std_logic;	-- turns over at every line
signal	lnrd	:std_logic;	-- the screen reads graphic VRAM on this line, and it is drawn
signal	ph		:integer range 0 to 65535;
signal	lfsr	:std_logic_vector(15 downto 0);
signal	rnd		:integer range -2304 to 2303;	-- the spread of the window at 4MHz (no effect in 31kHz timing)
signal	phlow	:std_logic;	-- ph is in the window (registered with ph)
signal	phlb	:std_logic;	-- ph is in the head of the window (registered with ph)
signal	ph2		:std_logic;	-- the access waits two more (8MHz)
signal	lhit2	:std_logic;
signal	hit2	:integer range 0 to 1;
signal	phhit	:std_logic;
signal	lhit	:std_logic;
signal	hit		:integer range 0 to 1;
begin
	step<=	PHSTEP824 when FAST='1' and PH24='1' else
			PHSTEP8 when FAST='1' else
			PHSTEP24 when PH24='1' else
			PHSTEP;
	wid<=	PHW824 when FAST='1' and PH24='1' else
			PHW8 when FAST='1' else
			PHW24 when PH24='1' else
			PHW;
	widb<=	PHW824B when PH24='1' else
			PHW8B;
	lnrd<='1' when HRET='0' and (L200='0' or ln='0') else '0';
	rnd<=(to_integer(unsigned(lfsr(12 downto 0)))*9)/16-2304 when FAST='0' and PH24='0' else 0;
	phhit<='1' when FAST='0' and phlow='1' and (PH15='1' or (PH24='1' and lnrd='1')) else
			'1' when FAST='1' and phlow='1' and PH24='0' and HRET='0' else
			'1' when FAST='1' and phlow='1' and PH24='1' and lnrd='1' else
			'0';
	hit<=	1 when SEL='1' and lsel='0' and phhit='1' else
			1 when SEL='1' and lsel='1' and lhit='1' else
			0;
	ph2<='1' when FAST='1' and PH24='0' and phlb='1' and HRET='0' else
		'1' when FAST='1' and PH24='1' and phlb='1' and lnrd='1' else
		'0';
	hit2<=	1 when SEL='1' and lsel='0' and ph2='1' else
			1 when SEL='1' and lsel='1' and lhit2='1' else
			0;
	tgtd<=	4+hit+hit2 when FAST='1' else
			2+hit;
	tgtr<=	2 when FAST='1' else
			0;
	ret<=VRTC when SEL='1' and lsel='0' else lret;
	target<=tgtr+base when ret='1' else tgtd+base;
	base<=1 when FAST='1' else 0;

	process(clk,rstn)
	variable nph	:unsigned(15 downto 0);
	variable jph	:unsigned(15 downto 0);
	begin
		if(rstn='0')then
			cnt<=0;
			lsel<='0';
			done<='0';
			lret<='0';
			ph<=0;
			lfsr<=x"ACE1";
			phlow<='1';	-- 0 is in the window
			phlb<='1';	-- and in the head of the window
			lhit2<='0';
			lhit<='0';
			lhret<='0';
			ln<='0';
		elsif(clk' event and clk='1')then
			if(DIRSet='1')then
				cnt<=to_integer(unsigned(DIR(2 downto 0)));
				lsel<=DIR(3);
				done<=DIR(4);
				lret<=DIR(5);
				ph<=to_integer(unsigned(DIR(21 downto 6)));
				phlow<=DIR(22);
				phlb<=DIR(23);
				lhit2<=DIR(24);
				lhit<=DIR(25);
				lhret<=DIR(26);
				ln<=DIR(27);
				lfsr<=DIR(43 downto 28) xor x"ACE1";
			elsif(HOLD='0')then
				lsel<=SEL;
				lhret<=HRET;
				lfsr<=lfsr(14 downto 0) & (lfsr(15) xor lfsr(13) xor lfsr(12) xor lfsr(10));
				if(HRET='1' and lhret='0')then
					ln<=not ln;
				end if;
				if(ce_f='1')then
					--Both wrap at 65536: ph+step is below 131072 and nph+rnd within -2304 to 67838.
					nph:=to_unsigned(ph,16)+to_unsigned(step,16);
					ph<=to_integer(nph);
					jph:=unsigned(signed(nph)+to_signed(rnd,16));
					if(jph<wid)then
						phlow<='1';
					else
						phlow<='0';
					end if;
					if(nph<widb)then
						phlb<='1';
					else
						phlb<='0';
					end if;
				end if;
				if(SEL='1' and lsel='0')then
					lret<=VRTC;
					lhit<=phhit;
					lhit2<=ph2;
				end if;
				if(SEL='0')then
					cnt<=0;
					done<='0';
				elsif(ce_f='1' and M1W='0')then
					if(en='1' and cnt<target and done='0')then
						if(QWAIT='0')then
							cnt<=cnt+1;
						end if;
					else
						done<='1';
					end if;
				end if;
			end if;
		end if;
	end process;

	WAITn<='0' when SEL='1' and en='1' and cnt<target and done='0' else '1';

	REG<=(lfsr xor x"ACE1") &
		ln &
		lhret &
		lhit &
		lhit2 &
		phlb &
		phlow &
		std_logic_vector(to_unsigned(ph,16)) &
		lret &
		done &
		lsel &
		std_logic_vector(to_unsigned(cnt,3));

end rtl;
