LIBRARY	IEEE;
USE IEEE.STD_LOGIC_1164.ALL;
USE IEEE.STD_LOGIC_ARITH.ALL;

entity mkgapsync is
port(
	GAPS	:in integer	range 0 to 31;
	SYNCS	:in integer	range 0 to 15;
	
	GAPDAT	:in std_logic_vector(7 downto 0);
	
	WRENn		:in std_logic;
	
	MKEN		:out std_logic;
	MKDAT		:out std_logic_vector(7 downto 0);
	MK			:out std_logic;
	MKDONE	:in std_logic	:='1';
	
	clk		:in std_logic;
	rstn		:in std_logic;

	-- save and restore: while HOLD is '1' every register keeps its value; REG has them all
	-- (the layout is in REG<= below), and DIRSet loads DIR back
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(46-1 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(46-1 downto 0)	:=(others=>'0');
	SSIDLE	:out std_logic	-- the write gate has been off for 2 clocks and no mark is given on this clock. (Marks go on after a short
							-- write ends, each after MKDONE; one the drive does not take leaves st_SYNC waiting)
);
end mkgapsync;

architecture rtl of mkgapsync is
signal	counter	:integer range 0 to 31;
type state_t is(
	st_IDLE,
	st_PREGAP,
	st_GAP,
	st_SYNC,
	st_END
);
signal	lWRENn	:std_logic_vector(1 downto 0);
signal	state	:state_t;
--signal	waitcount	:integer range 0 to 3;

signal	MKEN_ss	:std_logic;	-- MKEN, read back by the save and restore
signal	MKDAT_ss	:std_logic_vector(7 downto 0);	-- MKDAT, read back by the save and restore
signal	MK_ss	:std_logic;	-- MK, read back by the save and restore
-- state for the save: st_PREGAP and st_GAP are never entered, and they and st_END all do the same
-- (to st_IDLE), so it shows IDLE (0), SYNC (3) or 4 for any of them, and 4 loads as st_END
signal	stv		:std_logic_vector(2 downto 0);
begin
	MKEN<=MKEN_ss;
	MKDAT<=MKDAT_ss;
	MK<=MK_ss;
	SSIDLE<='1' when MK_ss='0' and lWRENn="11" else '0';

	process(clk,rstn)begin
		if(rstn='0')then
			state<=st_IDLE;
			lWRENn<=(others=>'1');
			counter<=0;
--			waitcount<=0;
			MKEN_ss<='0';
			MKDAT_ss<=x"00";
			MK_ss<='0';
		elsif(clk' event and clk='1')then
			lWRENn<=lWRENn(0) & WRENn;
			MK_ss<='0';
--			if(waitcount>0)then
--				waitcount<=waitcount-1;
--			else
				case state is
				when st_IDLE =>
					if(lWRENn="10")then
						counter<=SYNCS-2;
						MK_ss<='1';
						MKEN_ss<='1';
						MKDAT_ss<=x"00";
--						waitcount<=3;
						state<=st_SYNC;						
					end if;
				when st_SYNC =>
					if(MKDONE='1')then
						MK_ss<='1';
						if(counter>0)then
							counter<=counter-1;
						else
							MKDAT_ss<=x"00";
							state<=st_END;
						end if;
--						waitcount<=3;
					end if;
				when others =>
					MKEN_ss<='0';
					state<=st_IDLE;
				end case;
--			end if;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				case conv_integer(unsigned(DIR(2 downto 0))) is when 3 => state<=st_SYNC; when 1 | 2 | 4 => state<=st_END; when others => state<=st_IDLE; end case;
				lWRENn<=DIR(4 downto 3);
				if(conv_integer(unsigned(DIR(35 downto 5)))>(31)-(0))then counter<=0; else counter<=conv_integer(unsigned(DIR(35 downto 5)))+(0); end if;
				MKEN_ss<=DIR(36);
				MKDAT_ss<=DIR(44 downto 37);
				MK_ss<=DIR(45);
			elsif(HOLD='1')then
				state<=state;
				lWRENn<=lWRENn;
				counter<=counter;
				MKEN_ss<=MKEN_ss;
				MKDAT_ss<=MKDAT_ss;
				MK_ss<=MK_ss;
			end if;
		end if;
	end process;
	
	stv<=	"000" when state=st_IDLE else
			"011" when state=st_SYNC else
			"100";
	REG(45+1-1 downto 0)<=MK_ss &
		MKDAT_ss &
		MKEN_ss &
		conv_std_logic_vector(counter-(0),31) &
		lWRENn &
		stv;
end rtl;

					
					
			