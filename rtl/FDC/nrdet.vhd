LIBRARY	IEEE;
USE	IEEE.STD_LOGIC_1164.ALL;
USE	IEEE.NUMERIC_STD.ALL;
USE	IEEE.STD_LOGIC_UNSIGNED.ALL;

entity NRDET is
generic(
	TOms	:integer	:=800
);
port(
	start	:in std_logic;
	RDY		:in std_logic;
	
	NOTRDY	:out std_logic;
	
	mssft	:in std_logic;
	clk		:in std_logic;
	rstn	:in std_logic;

	-- save and restore: while HOLD is '1' every register keeps its value; REG has them all
	-- (the layout is in REG<= below), and DIRSet loads DIR back
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(33-1 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(33-1 downto 0)	:=(others=>'0')
);
end NRDET;
architecture rtl of NRDET is
type state_t is(
	st_IDLE,
	st_WAIT
);
signal state :state_t;
signal wcount :integer range 0 to TOms-1;
signal	NOTRDY_ss	:std_logic;	-- NOTRDY, read back by the save and restore
begin
	NOTRDY<=NOTRDY_ss;

	process(clk,rstn)begin
		if(rstn='0')then
			state<=st_IDLE;
			NOTRDY_ss<='0';
			wcount<=0;
		elsif(clk' event and clk='1')then
			NOTRDY_ss<='0';
			if(start='1')then
				state<=st_WAIT;
				wcount<=TOms-1;
			elsif(state=st_WAIT)then
				if(RDY='1')then
					state<=st_IDLE;
					wcount<=0;
				elsif(mssft='1')then
					if(wcount>0)then
						wcount<=wcount-1;
					else
						NOTRDY_ss<='1';
						state<=st_IDLE;
					end if;
				end if;
			end if;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				case to_integer(unsigned(DIR(0 downto 0))) is when 1 => state<=st_WAIT; when others => state<=st_IDLE; end case;
				NOTRDY_ss<=DIR(1);
				if(to_integer(unsigned(DIR(32 downto 2)))>(TOms-1)-(0))then wcount<=0; else wcount<=to_integer(unsigned(DIR(32 downto 2)))+(0); end if;
			elsif(HOLD='1')then
				state<=state;
				NOTRDY_ss<=NOTRDY_ss;
				wcount<=wcount;
			end if;
		end if;
	end process;
	REG(2+31-1 downto 0)<=std_logic_vector(to_unsigned(wcount-(0),31)) &
		NOTRDY_ss &
		std_logic_vector(to_unsigned(state_t'pos(state),1));
end rtl;
						
				