library ieee;
use ieee.std_logic_1164.all;
use ieee.std_logic_arith.all;
use ieee.std_logic_unsigned.all;

entity delayer is
generic(
	counts	:integer	:=5
);
port(
	a		:in std_logic;
	q		:out std_logic;
	
	clk		:in std_logic;
	rstn	:in std_logic;
	ce		:in std_logic := '1';

	--Save and restore: while HOLD is '1' every register keeps its value, REG shows
	--them all (from bit 0: q, then the fifo), and DIRSet loads DIR back.
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(counts downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(counts downto 0)	:=(others=>'0')
);
end delayer;
architecture MAIN of delayer is
signal	fifo	:std_logic_vector(counts-1 downto 0);
signal	qb		:std_logic;
begin
	process(clk,rstn)begin
		if(rstn='0')then
			fifo<=(others=>'0');
			qb<='0';
		elsif(clk' event and clk='1')then
			if(DIRSet='1')then
				qb<=DIR(0);
				fifo<=DIR(counts downto 1);
			elsif(HOLD='0' and ce='1')then
				qb<=fifo(0);
				fifo<=a & fifo(counts-1 downto 1);
			end if;
		end if;
	end process;
	q<=qb;
	REG<=fifo & qb;
end MAIN;
