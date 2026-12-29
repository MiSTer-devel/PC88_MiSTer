library IEEE,work;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

entity CRCGENN is
	generic(
		DATWIDTH :integer	:=10;
		WIDTH	:integer	:=3
	);
	port(
		POLY	:in std_logic_vector(WIDTH downto 0);
		DATA	:in std_logic_vector(DATWIDTH-1 downto 0);
		DIR		:in std_logic;
		WRITE	:in std_logic;
		BITIN	:in std_logic;
		BITWR	:in std_logic;
		CLR		:in std_logic;
		CLRDAT	:in std_logic_vector(WIDTH-1 downto 0);
		CRC		:out std_logic_vector(WIDTH-1 downto 0);
		BUSY	:out std_logic;
		DONE	:out std_logic;
		CRCZERO	:out std_logic;

		clk		:in std_logic;
		rstn	:in std_logic;

	-- save and restore: while SS_HOLD is '1' every register keeps its value; SS_REG has them all
	-- (the layout is in SS_REG<= below), and SS_DIRSet loads SS_DIR back
	SS_HOLD	:in std_logic	:='0';
	SS_REG		:out std_logic_vector(((WIDTH-1)-(0)+1)+((DATWIDTH-1)-(0)+1)+33-1 downto 0);
	SS_DIRSet	:in std_logic	:='0';
	SS_DIR		:in std_logic_vector(((WIDTH-1)-(0)+1)+((DATWIDTH-1)-(0)+1)+33-1 downto 0)	:=(others=>'0')
);
end CRCGENN;

architecture MAIN of CRCGENN is
signal	CRCbuf	:std_logic_vector(WIDTH-1 downto 0);
signal	CRCdir	:std_logic_vector(WIDTH-1 downto 0);
signal	CLRDATdir:std_logic_vector(WIDTH-1 downto 0);
signal	DATbuf	:std_logic_vector(DATWIDTH-1 downto 0);
signal	COUNT	:integer range 0 to DATWIDTH;
signal	BUSYbuf	:std_logic;
signal	DONE_ss	:std_logic;	-- DONE, read back by the save and restore
begin
	DONE<=DONE_ss;

	process(clk,rstn)begin
		if(rstn='0')then
			CRCbuf<=(others=>'0');
			DATbuf<=(others=>'0');
			COUNT<=0;
			DONE_ss<='0';
			BUSYbuf<='0';
		elsif(clk' event and clk='1')then
			DONE_ss<='0';
			if(CLR='1')then
				CRCbuf<=CLRDATdir;
				COUNT<=0;
			else
				if(COUNT>0)then
					for i in 0 to WIDTH-2 loop
						if(POLY(i+1)='1')then
							CRCbuf(i)<=CRCbuf(i+1) xor CRCbuf(0) xor DATbuf(0);
						else
							CRCbuf(i)<=CRCbuf(i+1);
						end if;
					end loop;
					CRCbuf(WIDTH-1)<=(DATbuf(0) and POLY(WIDTH)) xor CRCbuf(0);
					COUNT<=COUNT-1;
					DATbuf(DATWIDTH-2 downto 0)<=DATbuf(DATWIDTH-1 downto 1);
					DATbuf(DATWIDTH-1)<='0';
					if(COUNT=1)then
						DONE_ss<='1';
						BUSYbuf<='0';
					end if;
				end if;
			end if;
			if(WRITE='1')then
				if(DIR='1')then
					DATbuf<=DATA;
				else
					for i in 0 to DATWIDTH-1 loop
						DATbuf(i)<=DATA(DATWIDTH-i-1);
					end loop;
				end if;
				COUNT<=DATWIDTH;
				BUSYbuf<='1';
			elsif(BITWR='1')then
				DATbuf(DATWIDTH-1 downto 1)<=(others=>'0');
				DATbuf(0)<=BITIN;
				COUNT<=1;
				BUSYbuf<='1';
			end if;
					-- save and restore: last, so this wins
			if(SS_DIRSet='1')then
				CRCbuf<=SS_DIR(((WIDTH-1)-(0)+1)-1 downto 0);
				DATbuf<=SS_DIR(((WIDTH-1)-(0)+1)+((DATWIDTH-1)-(0)+1)-1 downto ((WIDTH-1)-(0)+1));
				if(to_integer(unsigned(SS_DIR(((WIDTH-1)-(0)+1)+((DATWIDTH-1)-(0)+1)+31-1 downto ((WIDTH-1)-(0)+1)+((DATWIDTH-1)-(0)+1))))>(DATWIDTH)-(0))then COUNT<=0; else COUNT<=to_integer(unsigned(SS_DIR(((WIDTH-1)-(0)+1)+((DATWIDTH-1)-(0)+1)+31-1 downto ((WIDTH-1)-(0)+1)+((DATWIDTH-1)-(0)+1))))+(0); end if;
				DONE_ss<=SS_DIR(((WIDTH-1)-(0)+1)+((DATWIDTH-1)-(0)+1)+31);
				BUSYbuf<=SS_DIR(((WIDTH-1)-(0)+1)+((DATWIDTH-1)-(0)+1)+32);
			elsif(SS_HOLD='1')then
				CRCbuf<=CRCbuf;
				DATbuf<=DATbuf;
				COUNT<=COUNT;
				DONE_ss<=DONE_ss;
				BUSYbuf<=BUSYbuf;
			end if;
		end if;
	end process;

	process(CRCbuf,CLRDAT)begin
		for i in 0 to WIDTH-1 loop
			CRCdir(i)<=CRCbuf(WIDTH-i-1);
			CLRDATdir(i)<=CLRDAT(WIDTH-i-1);
		end loop;
	end process;

	CRC<=CRCbuf when DIR='1' else CRCdir;
	BUSY<=BUSYbuf or WRITE or BITWR;
	
	process(CRCbuf)
	variable tmp	:std_logic;
	begin
		tmp:='0';
		for i in 0 to WIDTH-1 loop
			tmp:=tmp or CRCbuf(i);
		end loop;
		CRCZERO<=not tmp;
	end process;
	SS_REG<=BUSYbuf &
		DONE_ss &
		std_logic_vector(to_unsigned(COUNT-(0),31)) &
		DATbuf &
		CRCbuf;
end MAIN;
		