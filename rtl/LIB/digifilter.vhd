library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

entity DIGIFILTER is
	generic(
		TIME	:integer	:=2;
		DEF		:std_logic	:='0'
	);
	port(
		D	:in std_logic;
		Q	:out std_logic;

		clk	:in std_logic;
		rstn :in std_logic;
		ce	:in std_logic := '1';

	-- save and restore: while HOLD is '1' every register keeps its value; REG has them all
	-- (the layout is in REG<= below), and DIRSet loads DIR back
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(((TIME-1)-(0)+1)+1-1 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(((TIME-1)-(0)+1)+1-1 downto 0)	:=(others=>'0')
);
end DIGIFILTER;

architecture MAIN of DIGIFILTER is
signal	LAST	:std_logic_vector(TIME-1 downto 0);
signal	Q_ss	:std_logic;	-- Q, read back by the save and restore
begin
	Q<=Q_ss;

	process(clk,rstn)
	variable TMPA,TMPO	:std_logic;
	begin
		if(rstn='0')then
			LAST<=(others=>DEF);
			Q_ss<=DEF;
		elsif(clk='1' and clk' event)then
		 if(ce='1')then
			TMPA:=LAST(0);
			TMPO:=LAST(0);
			for i in 0 to TIME-1 loop
				TMPA:=TMPA and LAST(i);
				TMPO:=TMPO or LAST(i);
			end loop;		
			if(TMPA=TMPO)then
				Q_ss<=LAST(0);
			end if;
            if(TIME>2)then
			    LAST(TIME-2 downto 0)<=LAST(TIME-1 downto 1);
            elsif(TIME=2)then
                LAST(0)<=LAST(1);
            end if;
			LAST(TIME-1)<=D;
		 end if;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				LAST<=DIR(((TIME-1)-(0)+1)-1 downto 0);
				Q_ss<=DIR(((TIME-1)-(0)+1));
			elsif(HOLD='1')then
				LAST<=LAST;
				Q_ss<=Q_ss;
			end if;
		end if;
	end process;
	REG<=Q_ss &
		LAST;
end MAIN;
