LIBRARY	IEEE;
USE	IEEE.STD_LOGIC_1164.ALL;
USE	IEEE.STD_LOGIC_UNSIGNED.ALL;

entity e8255 is
generic(
	deflogic	:std_logic	:='0'
);
port(
	CSn		:in std_logic;
	RDn		:in std_logic;
	WRn		:in std_logic;
	ADR		:in std_logic_vector(1 downto 0);
	DATIN	:in std_logic_vector(7 downto 0);
	DATOUT	:out std_logic_vector(7 downto 0);
	DATOE	:out std_logic;
	
	PAi		:in std_logic_vector(7 downto 0);
	PAo		:out std_logic_vector(7 downto 0);
	PAoe	:out std_logic;
	PBi		:in std_logic_vector(7 downto 0);
	PBo		:out std_logic_vector(7 downto 0);
	PBoe	:out std_logic;
	PCHi	:in std_logic_vector(3 downto 0);
	PCHo	:out std_logic_vector(3 downto 0);
	PCHoe	:out std_logic;
	PCLi	:in std_logic_vector(3 downto 0);
	PCLo	:out std_logic_vector(3 downto 0);
	PCLoe	:out std_logic;
	
	clk		:in std_logic;
	rstn	:in std_logic;
	ce		:in std_logic := '1';

	--Save and restore: while HOLD is '1' every register keeps its value, REG shows
	--them all (from bit 0: DAT_A, DAT_B, DAT_C, ODAT_A, ODAT_B, ODAT_C, the control word, OE_A,
	--OE_B, OE_CH, OE_CL, lWR), and DIRSet loads DIR back.
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(60 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(60 downto 0)	:=(others=>'0')
);
end e8255;

architecture rtl of e8255 is
signal	OE_A	:std_logic;
signal	OE_B	:std_logic;
signal	OE_CH	:std_logic;
signal	OE_CL	:std_logic;
signal	ODAT_A	:std_logic_vector(7 downto 0);
signal	ODAT_B	:std_logic_vector(7 downto 0);
signal	ODAT_C	:std_logic_vector(7 downto 0);
signal	CWREG	:std_logic_vector(7 downto 0);
signal	PA,PB,PC:std_logic_vector(7 downto 0);
signal	RD		:std_logic;
signal	WR		:std_logic;
signal	DAT_A	:std_logic_vector(7 downto 0);
signal	DAT_B	:std_logic_vector(7 downto 0);
signal	DAT_C	:std_logic_vector(7 downto 0);
signal	lWR		:std_logic;
signal	PCW		:std_logic_vector(7 downto 0);
-- signal	MODE	:std_logic_vector(1 downto 0);
begin
	RD<='1' when CSn='0' and RDn='0' else '0';
	WR<='1' when CSn='0' and WRn='0' else '0';
	process(clk,rstn)begin
		if(rstn='0')then
			ODAT_A<=(others=>deflogic);
			ODAT_B<=(others=>deflogic);
			ODAT_C<=(others=>deflogic);
			CWREG<=(others=>'0');
			OE_A<='0';
			OE_B<='0';
			OE_CH<='0';
			OE_CL<='0';
			DAT_A<=(others=>deflogic);
			DAT_B<=(others=>deflogic);
			DAT_C<=(others=>deflogic);
			lWR<='0';
		elsif(clk' event and clk='1')then
		 if(DIRSet='1')then
			DAT_A<=DIR(7 downto 0);
			DAT_B<=DIR(15 downto 8);
			DAT_C<=DIR(23 downto 16);
			ODAT_A<=DIR(31 downto 24);
			ODAT_B<=DIR(39 downto 32);
			ODAT_C<=DIR(47 downto 40);
			CWREG<=DIR(55 downto 48);
			OE_A<=DIR(56);
			OE_B<=DIR(57);
			OE_CH<=DIR(58);
			OE_CL<=DIR(59);
			lWR<=DIR(60);
		 elsif(HOLD='0' and ce='1')then
			lWR<=WR;
			if(WR='1')then
				case ADR is
				when "00" =>
					DAT_A<=DATIN;
				when "01" =>
					DAT_B<=DATIN;
				when "10" =>
					DAT_C<=DATIN;
				when "11" =>
					CWREG<=DATIN;
					if(DATIN(7)='1')then	--mode select
						-- MODE<=DATIN(6 downto 5);
						OE_A<=not DATIN(4);
						OE_CH<=not DATIN(3);
						OE_B<=not DATIN(1);
						OE_CL<=not DATIN(0);
						if(DATIN(4)='0')then
							DAT_A<=(others=>'0');
						end if;
						if(DATIN(1)='0')then
							DAT_B<=(others=>'0');
						end if;
						if(DATIN(3)='0')then
							DAT_C(7 downto 4)<=(others=>'0');
						end if;
						if(DATIN(0)='0')then
							DAT_C(3 downto 0)<=(others=>'0');
						end if;
					else
						case DATIN(3 downto 1) is
						when "000" =>
							DAT_C(0)<=DATIN(0);
						when "001" =>
							DAT_C(1)<=DATIN(0);
						when "010" =>
							DAT_C(2)<=DATIN(0);
						when "011" =>
							DAT_C(3)<=DATIN(0);
						when "100" =>
							DAT_C(4)<=DATIN(0);
						when "101" =>
							DAT_C(5)<=DATIN(0);
						when "110" =>
							DAT_C(6)<=DATIN(0);
						when "111" =>
							DAT_C(7)<=DATIN(0);
						when others =>
						end case;
					end if;
				when others=>
				end case;
			elsif(lWR='1')then
				ODAT_A<=DAT_A;
				ODAT_B<=DAT_B;
				ODAT_C<=DAT_C;
			end if;
		 end if;
		end if;
	end process;
	
	PAo<=ODAT_A;
	PBo<=ODAT_B;
	-- Port C follows a write while WR is low, so the other CPU sees a
	-- handshake bit about 3 T sooner than at the end of the write. With the
	-- sub CPU clock offset this matches the handshake timing measured on a FH
	process(WR,ADR,DATIN,DAT_C)
		variable v :std_logic_vector(7 downto 0);
	begin
		v:=DAT_C;
		if WR='1' and ADR="11" and DATIN(7)='0' then
			v(conv_integer(DATIN(3 downto 1))):=DATIN(0);
		elsif WR='1' and ADR="10" then
			v:=DATIN;
		end if;
		PCW<=v;
	end process;
	PCHo<=PCW(7 downto 4);
	PCLo<=PCW(3 downto 0);
	
	PAoe<=OE_A;
	PBoe<=OE_B;
	PCHoe<=OE_CH;
	PCLoe<=OE_CL;
	
	PA<=PAi when OE_A='0' else ODAT_A;
	PB<=PBi when OE_B='0' else ODAT_B;
	PC(7 downto 4)<=PCHi when OE_CH='0' else ODAT_C(7 downto 4);
	PC(3 downto 0)<=PCLi when OE_CL='0' else ODAT_C(3 downto 0);
	
	DATOUT<=
			PA when ADR="00" else
			PB when ADR="01" else
			PC when ADR="10" else
			--The control port cannot be read. A real PC-8801FH returns FFh.
			(others=>'1');
	DATOE<=RD;

	REG<=lWR & OE_CL & OE_CH & OE_B & OE_A & CWREG & ODAT_C & ODAT_B & ODAT_A & DAT_C & DAT_B & DAT_A;
	
end rtl;
						
						
				
		