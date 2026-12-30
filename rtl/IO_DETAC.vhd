LIBRARY	IEEE;
USE	IEEE.STD_LOGIC_1164.ALL;
USE	IEEE.STD_LOGIC_UNSIGNED.ALL;

entity IO_DETAC is
generic(
	IOADR	:in std_logic_vector(7 downto 0)	:=x"00"
);
port(
	ADR		:in std_logic_vector(7 downto 0);
	IORQn	:in std_logic;
	ACn		:in std_logic;

	det		:out std_logic;

	clk		:in std_logic;
	rstn	:in std_logic;
	ce		:in std_logic := '1';
	--Save and restore (it moves only on ce, which stops while the machine is frozen): REG is
	--lACn & det, and DIRSet loads DIR back.
	REG		:out std_logic_vector(1 downto 0);
	DIRSet	:in std_logic := '0';
	DIR		:in std_logic_vector(1 downto 0) := "00"
);
end IO_DETAC;

architecture MAIN of IO_DETAC is
signal	IOACn	:std_logic;
signal	lACn	:std_logic;
signal	detb	:std_logic;
begin

	IOACn<=IORQn or ACn;

	process(clk,rstn)begin
		if(rstn='0')then
			detb<='0';
		elsif(clk' event and clk='1')then
			if(DIRSet='1')then
				detb<=DIR(0);
				lACn<=DIR(1);
			elsif(ce='1')then
				if(ADR=IOADR and IOACn='0' and lACn='1')then
					detb<='1';
				else
					detb<='0';
				end if;
				lACn<=IOACn;
			end if;
		end if;
	end process;
	det<=detb;
	REG<=lACn & detb;
end MAIN;
