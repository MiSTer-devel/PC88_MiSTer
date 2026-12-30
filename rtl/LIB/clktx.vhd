LIBRARY	IEEE;
USE	IEEE.STD_LOGIC_1164.ALL;
USE	IEEE.NUMERIC_STD.ALL;
USE	IEEE.STD_LOGIC_UNSIGNED.ALL;

entity clktx is
generic(
	same	:boolean	:=false		-- fclk and sclk are the same clock and ce is '1'
);
port(
	txin	:in std_logic;
	txout	:out std_logic;
	
	fclk	:in std_logic;
	sclk	:in std_logic;
	rstn	:in std_logic;
	ce		:in std_logic := '1';	-- enable for the sclk side
	rstns	:in std_logic;	-- reset for the sclk side, released on sclk

	-- save and restore: while HOLD is '1' every register keeps its value; REG has them all
	-- (the layout is in REG<= below), and DIRSet loads DIR back
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(3-1 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(3-1 downto 0)	:=(others=>'0')
);
end clktx;

architecture rtl of clktx is
signal	txpend	:std_logic;
signal	txdone	:std_logic;
--signal	stxpend	:std_logic;
signal	txout_ss	:std_logic;	-- txout, read back by the save and restore
begin
	txout<=txout_ss;

	two :if not same generate
	process(fclk,rstn)begin
		if(rstn='0')then
			txpend<='0';
		elsif(fclk' event and fclk='1')then
			if(txin='1')then
				txpend<='1';
			elsif(txdone='1')then
				txpend<='0';
			end if;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				txpend<=DIR(0);
			elsif(HOLD='1')then
				txpend<=txpend;
			end if;
		end if;
	end process;
	
	process(sclk,rstns)begin
		if(rstns='0')then
			txdone<='0';
			txout_ss<='0';
--			stxpend<='0';
		elsif(sclk' event and sclk='1')then
		 if(ce='1')then
			txout_ss<='0';
--			stxpend<=txpend;
--			if(stxpend='1')then
			if(txpend='1')then
				txout_ss<='1';
				txdone<='1';
--			elsif(stxpend='0')then
			elsif(txpend='0')then
				txdone<='0';
			end if;
		 end if;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				txdone<=DIR(1);
				txout_ss<=DIR(2);
			elsif(HOLD='1')then
				txdone<=txdone;
				txout_ss<=txout_ss;
			end if;
		end if;
	end process;
	end generate;

	--On one clock txin is already a one-clock pulse. Pass it on a clock later;
	--the form above would stretch it to two clocks. fclk and rstn are not used.
	one :if same generate
	txpend<='0';
	txdone<='0';
	process(sclk,rstns)begin
		if(rstns='0')then
			txout_ss<='0';
		elsif(sclk' event and sclk='1')then
			txout_ss<=txin;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				txout_ss<=DIR(2);
			elsif(HOLD='1')then
				txout_ss<=txout_ss;
			end if;
		end if;
	end process;
	end generate;
	REG(2+1-1 downto 0)<=txout_ss &
		txdone &
		txpend;
end rtl;				
			