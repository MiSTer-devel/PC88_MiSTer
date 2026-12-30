LIBRARY	IEEE;
USE	IEEE.STD_LOGIC_1164.ALL;
USE	IEEE.STD_LOGIC_UNSIGNED.ALL;

entity IO_RWS is
generic(
	IOADR	:in std_logic_vector(7 downto 0)	:=x"00"
);
port(
	ADR		:in std_logic_vector(7 downto 0);
	IORQn	:in std_logic;
	RDn		:in std_logic;
	WRn		:in std_logic;
	DATIN	:in std_logic_vector(7 downto 0);
	DATOUT	:out std_logic_vector(7 downto 0);
	DATOE	:out std_logic;
	
	bit7	:out std_logic;
	bit6	:out std_logic;
	bit5	:out std_logic;
	bit4	:out std_logic;
	bit3	:out std_logic;
	bit2	:out std_logic;
	bit1	:out std_logic;
	bit0	:out std_logic;

	clk		:in std_logic;
	rstn	:in std_logic;
	ce		:in std_logic := '1';
	--Save and restore: while HOLD is '1' every register keeps its value, REG shows
	--them all (the 8 bits from bit 0, DATOUT, then lWRn), and DIRSet, given while HOLD
	--is '1', loads back what REG showed (DIR is not checked; the 8 bits are always the
	--same as DATOUT and load its bits). Use them with rstn at '1'.
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(16 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(16 downto 0)	:=(others=>'0')
);
end IO_RWS;

architecture MAIN of IO_RWS is
signal	IOWRn	:std_logic;
signal	lWRn	:std_logic;
signal	DATb	:std_logic_vector(7 downto 0);
signal	b		:std_logic_vector(7 downto 0);
signal	DATOUTq	:std_logic_vector(7 downto 0);
begin

	IOWRn<=IORQn or WRn;

	process(clk,rstn)begin
		if(rstn='0')then
			b(7)<='0';
			b(6)<='0';
			b(5)<='0';
			b(4)<='0';
			b(3)<='0';
			b(2)<='0';
			b(1)<='0';
			b(0)<='0';
			DATOUTq<=(others=>'0');
		elsif(clk' event and clk='1')then
		 if(DIRSet='1')then
			-- b and DATOUTq take the same byte at the same time: b loads DATOUTq's bits
			b<=DIR(15 downto 8);
			DATOUTq<=DIR(15 downto 8);
			lWRn<=DIR(16);
		 elsif(HOLD='0' and ce='1')then
			if(ADR=IOADR and IOWRn='0' and lWRn='1')then
				b(7)<=DATIN(7);
				b(6)<=DATIN(6);
				b(5)<=DATIN(5);
				b(4)<=DATIN(4);
				b(3)<=DATIN(3);
				b(2)<=DATIN(2);
				b(1)<=DATIN(1);
				b(0)<=DATIN(0);
				DATOUTq<=DATIN;
			end if;
		lWRn<=IOWRn;
		 end if;
		end if;
	end process;

	DATOE<='1' when ADR=IOADR and IORQn='0' and RDn='0' else '0';
	DATOUT<=DATOUTq;
	bit7<=b(7); bit6<=b(6); bit5<=b(5); bit4<=b(4);
	bit3<=b(3); bit2<=b(2); bit1<=b(1); bit0<=b(0);
	REG<=lWRn & DATOUTq & b;
	
end MAIN;
