LIBRARY	IEEE;
USE	IEEE.STD_LOGIC_1164.ALL;
USE	IEEE.NUMERIC_STD.ALL;
USE	IEEE.STD_LOGIC_UNSIGNED.ALL;

entity headseek is
generic(
	maxtrack	:integer	:=79;
	maxset		:integer	:=10;
	initseek	:integer	:=0
);
port(
	desttrack	:in integer range 0 to maxtrack;
	destset		:in std_logic;
	setwait		:in integer range 0 to maxset;		--settling time
	
	curtrack	:out integer range 0 to maxtrack;
	
	reachtrack	:out std_logic;
	busy		:out std_logic;
	
	track0		:in std_logic;
	seek		:out std_logic;
	sdir		:out std_logic;
	
	init		:in std_logic;
	seekerr		:out std_logic;
	
	sft			:in std_logic;
	clk			:in std_logic;
	rstn		:in std_logic;

	-- save and restore: while HOLD is '1' every register keeps its value; REG has them all
	-- (the layout is in REG<= below), and DIRSet loads DIR back
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(75-1 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(75-1 downto 0)	:=(others=>'0')
);
end headseek;

architecture rtl of headseek is
--RECALIBRATE steps out until TRACK0, giving up after 77 step pulses (uPD765).
constant recalsteps	:integer	:=77;
signal	current	:integer range 0 to maxtrack;

	type state_t is (
		ST_INIWAIT,
		ST_INIOUT,
		ST_INIERR,
		ST_IDLE,
		ST_CONTROL,
		ST_WAITSET,
		ST_NOP
	);
	signal	state	:state_t;
	
	type movestate_t is(
		MS_IDLE,
		MS_SEEKON,
		MS_SEEKOFF,
		MS_SEEKWAIT,
		MS_SEEKWAIT2
	);
	signal	movestate	:movestate_t;
	

signal	movedir		:std_logic;
signal	move		:std_logic;
signal	intbusy		:std_logic;
signal	curdir		:std_logic;
signal	wsetcount	:integer range 0 to maxset;
signal	seekerrb	:std_logic;
signal	busyb		:std_logic;

signal	reachtrack_ss	:std_logic;	-- reachtrack, read back by the save and restore
signal	seek_ss	:std_logic;	-- seek, read back by the save and restore
begin
	reachtrack<=reachtrack_ss;
	seek<=seek_ss;


	process(clk,rstn)begin
		if(rstn='0')then
			current<=0;
			movedir<='1';
			move<='0';
			reachtrack_ss<='0';
			seekerrb<='0';
			if(initseek=0)then
				busyb<='0';
				state<=ST_IDLE;
			else
				busyb<='1';
				current<=recalsteps;
				wsetcount<=maxset;
				state<=ST_INIWAIT;
			end if;
		elsif(clk' event and clk='1')then
			reachtrack_ss<='0';
			move<='0';
			if(init='1')then
				STATE<=ST_INIWAIT;
				current<=recalsteps;
				wsetcount<=maxset;
				seekerrb<='0';
				busyb<='1';
			end if;
			case state is
			when ST_INIWAIT =>		--let track0 follow the newly selected drive
				if(wsetcount>0)then
					wsetcount<=wsetcount-1;
				else
					state<=ST_INIOUT;
				end if;
			when ST_INIOUT =>
				if(intbusy='0')then
					if(track0='1')then
						if(current>0)then
							current<=current-1;
							movedir<='1';
							move<='1';
						else
							state<=ST_INIERR;
						end if;
					else
						current<=0;
						seekerrb<='0';
						wsetcount<=setwait;
						state<=ST_WAITSET;
					end if;
				end if;
			when ST_INIERR =>		--report the failure one step period after the last step, as a seek end
				if(sft='1')then
					seekerrb<='1';
					busyb<='0';
					state<=ST_IDLE;
				end if;
			when ST_IDLE =>
				if(destset='1')then
					seekerrb<='0';
					if(current=desttrack)then
						reachtrack_ss<='1';
						state<=ST_NOP;
						busyb<='1';
					else
						if(desttrack>current)then
							movedir<='0';
						else
							movedir<='1';
						end if;
						state<=ST_CONTROL;
						busyb<='1';
					end if;
				end if;
			when ST_NOP =>
				busyb<='0';
				state<=st_IDLE;
			when ST_CONTROL =>
				if(intbusy='0')then
					if(current=desttrack)then
						wsetcount<=setwait;
						state<=ST_WAITSET;
					else
						move<='1';
						if(movedir='1')then
							current<=current-1;
						else
							current<=current+1;
						end if;
					end if;
				end if;
			when ST_WAITSET =>
				if(sft='1')then
					if(wsetcount>0)then
						wsetcount<=wsetcount-1;
					else
						reachtrack_ss<='1';
						busyb<='0';
						state<=ST_IDLE;
					end if;
				end if;
			when others=>
				state<=ST_IDLE;
			end case;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				if(to_integer(unsigned(DIR(30 downto 0)))>(maxtrack)-(0))then current<=0; else current<=to_integer(unsigned(DIR(30 downto 0)))+(0); end if;
				movedir<=DIR(31);
				move<=DIR(32);
				reachtrack_ss<=DIR(33);
				seekerrb<=DIR(34);
				busyb<=DIR(35);
				case to_integer(unsigned(DIR(38 downto 36))) is when 1 => state<=ST_INIOUT; when 2 => state<=ST_INIERR; when 3 => state<=ST_IDLE; when 4 => state<=ST_CONTROL; when 5 => state<=ST_WAITSET; when 6 => state<=ST_NOP; when 0 => state<=ST_INIWAIT; when others => state<=ST_IDLE; end case;
				if(to_integer(unsigned(DIR(69 downto 39)))>(maxset)-(0))then wsetcount<=0; else wsetcount<=to_integer(unsigned(DIR(69 downto 39)))+(0); end if;
			elsif(HOLD='1')then
				current<=current;
				movedir<=movedir;
				move<=move;
				reachtrack_ss<=reachtrack_ss;
				seekerrb<=seekerrb;
				busyb<=busyb;
				state<=state;
				wsetcount<=wsetcount;
			end if;
		end if;
	end process;
	
	process(clk,rstn)begin
		if(rstn='0')then
			seek_ss<='1';
			curdir<='0';
			movestate<=MS_IDLE;
		elsif(clk' event and clk='1')then
			if(move='1')then
				curdir<=movedir;
				movestate<=MS_SEEKON;
			elsif(sft='1')then
				case movestate is
				when MS_SEEKON =>
					seek_ss<='0';
					movestate<=MS_SEEKOFF;
				when MS_SEEKOFF =>
					seek_ss<='1';
					movestate<=MS_SEEKWAIT;
				--a step takes four sft periods, (16-SRT)*2 ms as on the uPD765 at 4 MHz
				when MS_SEEKWAIT =>
					movestate<=MS_SEEKWAIT2;
				when MS_SEEKWAIT2 =>
					movestate<=MS_IDLE;
				when others =>
					movestate<=MS_IDLE;
				end case;
			end if;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				seek_ss<=DIR(70);
				curdir<=DIR(71);
				case to_integer(unsigned(DIR(74 downto 72))) is when 1 => movestate<=MS_SEEKON; when 2 => movestate<=MS_SEEKOFF; when 3 => movestate<=MS_SEEKWAIT; when 4 => movestate<=MS_SEEKWAIT2; when others => movestate<=MS_IDLE; end case;
			elsif(HOLD='1')then
				seek_ss<=seek_ss;
				curdir<=curdir;
				movestate<=movestate;
			end if;
		end if;
	end process;
	
	intbusy<=	'1' when move='1' else
				'1' when movestate/=MS_IDLE else
				'0';

	sdir<=curdir;
	curtrack<=current;
	seekerr<=seekerrb and not (destset or init);
	busy<=	'1' when destset='1' else
				'1' when init='1' else
				busyb;
	REG(72+3-1 downto 0)<=std_logic_vector(to_unsigned(movestate_t'pos(movestate),3)) &
		curdir &
		seek_ss &
		std_logic_vector(to_unsigned(wsetcount-(0),31)) &
		std_logic_vector(to_unsigned(state_t'pos(state),3)) &
		busyb &
		seekerrb &
		reachtrack_ss &
		move &
		movedir &
		std_logic_vector(to_unsigned(current-(0),31));
end rtl;
				
			
		
		


