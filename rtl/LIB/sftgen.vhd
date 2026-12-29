library IEEE,work;
use IEEE.std_logic_1164.all;
use ieee.numeric_std.all;
use	IEEE.std_logic_unsigned.all;

entity sftgen is
generic(
	maxlen	:integer	:=100
);
port(
	len		:in integer range 0 to maxlen;
	sft		:out std_logic;
	
	clk		:in std_logic;
	rstn	:in std_logic;
	-- save and restore: while HOLD is '1' the registers keep their value; REG is sft &
	-- count (24 bits, out of its range: maxlen); DIRSet loads DIR
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(24 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(24 downto 0)	:=(others=>'0')
);
end sftgen;
architecture rtl of sftgen is
signal	count	:integer range 0 to maxlen;
signal	sftb	:std_logic;
begin
	process(clk,rstn)begin
		if(rstn='0')then
			count<=0;
			sftb<='0';
		elsif(clk' event and clk='1')then
			if(DIRSet='1')then
				if(to_integer(unsigned(DIR(23 downto 0)))>maxlen)then count<=maxlen; else count<=to_integer(unsigned(DIR(23 downto 0))); end if;
				sftb<=DIR(24);
			elsif(HOLD='0')then
				if(count>1)then
					count<=count-1;
					sftb<='0';
				else
					sftb<='1';
					count<=len;
				end if;
			end if;
		end if;
	end process;
	sft<=sftb;
	REG<=sftb & std_logic_vector(to_unsigned(count,24));
end rtl;
