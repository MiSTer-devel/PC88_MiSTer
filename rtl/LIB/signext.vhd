library IEEE,work;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;
use	IEEE.std_logic_unsigned.all;

entity signext is
generic(
	extmax	:integer	:=10
);
port(
	len		:in integer range 0 to extmax;
	signin	:in std_logic;
	
	signout	:out std_logic;
	
	clk		:in std_logic;
	rstn	:in std_logic;

	-- save and restore: while HOLD is '1' every register keeps its value; REG has them all
	-- (the layout is in REG<= below), and DIRSet loads DIR back
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(32-1 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(32-1 downto 0)	:=(others=>'0')
);
end signext;

architecture rtl of signext is
signal	count	:integer range 0 to extmax;
signal	signout_ss	:std_logic;	-- signout, read back by the save and restore
begin
	signout<=signout_ss;

	process(clk,rstn)begin
		if(rstn='0')then
			count<=0;
		elsif(clk' event and clk='1')then
			if(signin='1')then
				count<=len;
				signout_ss<='1';
			elsif(count>0)then
				count<=count-1;
			else
				signout_ss<='0';
			end if;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				if(to_integer(unsigned(DIR(30 downto 0)))>(extmax)-(0))then count<=0; else count<=to_integer(unsigned(DIR(30 downto 0)))+(0); end if;
				signout_ss<=DIR(31);
			elsif(HOLD='1')then
				count<=count;
				signout_ss<=signout_ss;
			end if;
		end if;
	end process;
	REG(31+1-1 downto 0)<=signout_ss &
		std_logic_vector(to_unsigned(count-(0),31));
end rtl;