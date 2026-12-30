LIBRARY	IEEE;
	USE	IEEE.STD_LOGIC_1164.ALL;
	USE	IEEE.STD_LOGIC_UNSIGNED.ALL;

entity KANJIROM is
	generic(
	BASEADR	:std_logic_vector(7 downto 0)	:=x"e8"
);
port(
	ADR		:in std_logic_vector(7 downto 0);
	IORQn	:in std_logic;
	RDn		:in std_logic;
	WRn		:in std_logic;
	WDAT	:in std_logic_vector(7 downto 0);
	
	KNJADR	:out std_logic_vector(16 downto 0);
	KNJRD	:out std_logic;
	
	clk		:in std_logic;
	rstn	:in std_logic;
	ce		:in std_logic := '1';

	--Save and restore: while HOLD is '1' the address keeps its value, REG shows it
	--(KNJADR(16 downto 1)), and DIRSet, given while HOLD is '1', loads DIR back. rstn
	--wins over both.
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(15 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(15 downto 0)	:=(others=>'0')
);
end KANJIROM;
architecture MAIN of KANJIROM is
signal	IOWRn	:std_logic;
signal	IORD	:std_logic;
signal	KNJRDu	:std_logic;
signal	ADRIS	:std_logic;
signal	knj		:std_logic_vector(16 downto 1);
begin
	
	IOWRn<=IORQn or WRn;
	
	process(clk,rstn)begin
		if(rstn='0')then
			knj<=(others=>'0');
		elsif(clk' event and clk='1')then
		 if(DIRSet='1')then
			knj<=DIR;
		 elsif(HOLD='0' and ce='1')then
			if(IOWRn='0')then
				case ADR is
				when BASEADR =>
					knj(8 downto 1)<=WDAT;
				when BASEADR+x"01" =>
					knj(16 downto 9)<=WDAT;
				when others=>
				end case;
			end if;
		 end if;
		end if;
	end process;
	
	KNJADR(16 downto 1)<=knj;
	KNJADR(0)<=not ADR(0);
	REG<=knj;
	
	
	ADRIS	<='1' when ADR(7 downto 1)=BASEADR(7 downto 1) else '0';
	IORD	<=not(IORQn or RDn);
	KNJRD	<=ADRIS and IORD;
--	KNJRDu<='1' when IORQn='0' and RDn='0' and ADR(7 downto 1)=BASEADR(7 downto 1) else '0';

--	process(clk,rstn)begin
--		if(rstn='0')then
--			KNJRD<='0';
--		elsif(clk' event and clk='1')then
--			KNJRD<=KNJRDu;
--		end if;
--	end process;
	
end MAIN;