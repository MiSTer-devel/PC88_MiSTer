library ieee;
use ieee.std_logic_1164.all;
use IEEE.std_logic_arith.all;
use IEEE.std_logic_unsigned.all;

entity SFTCLK is
generic(
	SYS_CLK	:integer	:=20000;
	OUT_CLK	:integer	:=1600;
	selWIDTH :integer	:=2
);
port(
	sel		:in std_logic_vector(selWIDTH-1 downto 0);
	SFT		:out std_logic;

	clk		:in std_logic;
	rstn	:in std_logic;

	--Save and restore: while HOLD is '1' the registers keep their value; REG is
	--selcounter & SFT & counter (24 bits), and DIRSet loads DIR back (a counter out of
	--its range loads as count-1, as after a reset).
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(selWIDTH+24 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(selWIDTH+24 downto 0)	:=(others=>'0')
);
end SFTCLK;

architecture main of SFTCLK is
constant count	:integer	:=SYS_CLK/OUT_CLK;
signal	counter	:integer range 0 to count-1;
signal	selcounter :std_logic_vector(selWIDTH-1 downto 0);
signal	SFTb	:std_logic;
constant selallzero	:std_logic_vector(selWIDTH-1 downto 0)	:=(others=>'0');
begin
	process(clk,rstn)begin
		if(rstn='0')then
			counter<=count-1;
			SFTb<='0';
			selcounter<=(others=>'0');
		elsif(clk' event and clk='1')then
		 if(DIRSet='1')then
			if(conv_integer(DIR(23 downto 0))>count-1)then
				counter<=count-1;
			else
				counter<=conv_integer(DIR(23 downto 0));
			end if;
			SFTb<=DIR(24);
			selcounter<=DIR(selWIDTH+24 downto 25);
		 elsif(HOLD='0')then
			if(counter=0)then
				if(selcounter=selallzero)then
					selcounter<=sel;
					SFTb<='1';
				else
					selcounter<=selcounter-1;
					SFTb<='0';
				end if;
				counter<=count-1;
			else
				SFTb<='0';
				counter<=counter-1;
			end if;
		 end if;
		end if;
	end process;
	SFT<=SFTb;
	REG<=selcounter & SFTb & conv_std_logic_vector(counter,24);
end main;

	