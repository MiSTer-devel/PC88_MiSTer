library ieee;
use ieee.std_logic_1164.all;
use ieee.std_logic_arith.all;
use ieee.std_logic_unsigned.all;

entity wrotecont is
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

	-- save and restore: while HOLD is '1' every register keeps its value; REG has them all
	-- (the layout is in REG<= below), and DIRSet loads DIR back
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(68-1 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(68-1 downto 0)	:=(others=>'0')
);
end wrotecont;

architecture rtl of wrotecont is
constant waitlen	:integer	:=sysfreq*delay;
signal	waitcount0	:integer range waitlen-1 downto 0;
signal	waitcount1	:integer range waitlen-1 downto 0;

type state_t is (
	st_idle,
	st_save0,
	st_save1
);
signal	state	:state_t;

signal	save_ss	:std_logic_vector(1 downto 0);	-- save, read back by the save and restore
signal	savepend_ss	:std_logic_vector(1 downto 0);	-- a copy of the variable savepend, for the save
-- state for the save: st_save0 and st_save1 do the same, so it shows 0 (st_idle) or 1, and 1 or 2 loads as st_save0
signal	stv		:std_logic_vector(1 downto 0);
begin
	save<=save_ss;

	process(clk,rstn)
	variable savepend	:std_logic_vector(1 downto 0);
	begin
		if(rstn='0')then
			state<=st_idle;
			waitcount0<=0;
			waitcount1<=0;
			save_ss<="00";
			savepend:="00";
			savepend_ss<="00";
		elsif(clk' event and clk='1')then
			save_ss<="00";
			if(wrgate='1' and usel(0)='1')then
				waitcount0<=waitlen-1;
			elsif(waitcount0>0)then
				waitcount0<=waitcount0-1;
				if(waitcount0=1)then
					savepend(0):='1';
				end if;
			end if;

			if(wrgate='1' and usel(1)='1')then
				waitcount1<=waitlen-1;
			elsif(waitcount1>0)then
				waitcount1<=waitcount1-1;
				if(waitcount1=1)then
					savepend(1):='1';
				end if;
			end if;
				
			case state is
			when st_idle =>
				if(savepend(0)='1')then
					save_ss(0)<='1';
					savepend(0):='0';
					state<=st_save0;
				elsif(savepend(1)='1')then
					save_ss(1)<='1';
					savepend(1):='0';
					state<=st_save1;
				end if;
			when st_save0 | st_save1 =>
				if(done='1')then
					state<=st_idle;
				end if;
			when others =>
				state<=st_idle;
			end case;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				case conv_integer(unsigned(DIR(1 downto 0))) is when 1 | 2 => state<=st_save0; when others => state<=st_idle; end case;
				if(conv_integer(unsigned(DIR(32 downto 2)))>(waitlen-1)-(0))then waitcount0<=0; else waitcount0<=conv_integer(unsigned(DIR(32 downto 2)))+(0); end if;
				if(conv_integer(unsigned(DIR(63 downto 33)))>(waitlen-1)-(0))then waitcount1<=0; else waitcount1<=conv_integer(unsigned(DIR(63 downto 33)))+(0); end if;
				save_ss<=DIR(65 downto 64);
				savepend:=DIR(67 downto 66);
			elsif(HOLD='1')then
				state<=state;
				waitcount0<=waitcount0;
				waitcount1<=waitcount1;
				save_ss<=save_ss;
				savepend:=savepend_ss;
			end if;
			savepend_ss<=savepend;
		end if;
	end process;
	
	busy<=	'1' when waitcount0>0 else
			'1' when waitcount1>0 else
			'0' when state=st_idle else
			'1';

	stv<=	"00" when state=st_idle else "01";
	REG(66+2-1 downto 0)<=savepend_ss &
		save_ss &
		conv_std_logic_vector(waitcount1-(0),31) &
		conv_std_logic_vector(waitcount0-(0),31) &
		stv;
end rtl;
