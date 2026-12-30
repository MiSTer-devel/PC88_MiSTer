LIBRARY	IEEE;
USE	IEEE.STD_LOGIC_1164.ALL;
USE	IEEE.NUMERIC_STD.ALL;
USE	IEEE.STD_LOGIC_UNSIGNED.ALL;

entity fmdem is
generic(
	bwidth	:integer	:=22
);
port(
	bitlen	:in integer range 0 to bwidth;
	
	datin	:in std_logic;
	
	init	:in std_logic;
	break	:in std_logic;
	
	RXDAT	:out std_logic_vector(7 downto 0);
	RXED	:out std_logic;
	DetMF8	:out std_logic;
	DetMFB	:out std_logic;
	DetMFC	:out std_logic;
	DetMFE	:out std_logic;
	broken	:out std_logic;
	
	curlen	:out integer range 0 to bwidth*2;
	
	clk		:in std_logic;
	rstn	:in std_logic;

	-- save and restore: while HOLD is '1' every register keeps its value; REG has them all
	-- (the layout is in REG<= below), and DIRSet loads DIR back
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(180-1 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(180-1 downto 0)	:=(others=>'0')
);
end fmdem;

architecture rtl of fmdem is
signal	fmsync		:std_logic;
signal	datsft		:std_logic_vector(31 downto 0);
signal	lencount	:integer range 0 to bwidth*2;
signal	curwidth	:integer range 0 to bwidth*2;
signal	dpulse		:std_logic;
signal	ldatin		:std_logic_vector(3 downto 0);
signal	nodat		:std_logic;
signal	datum		:std_logic;
signal	sft			:std_logic;
signal	lsft		:std_logic;
signal	daterr		:std_logic;
signal	charcount	:integer range 0 to 15;
constant chksync	:integer :=20;
signal	synccount	:integer range 0 to chksync-1;

signal	RXDAT_ss	:std_logic_vector(7 downto 0);	-- RXDAT, read back by the save and restore
signal	RXED_ss	:std_logic;	-- RXED, read back by the save and restore
signal	DetMF8_ss	:std_logic;	-- DetMF8, read back by the save and restore
signal	DetMFB_ss	:std_logic;	-- DetMFB, read back by the save and restore
signal	DetMFC_ss	:std_logic;	-- DetMFC, read back by the save and restore
signal	DetMFE_ss	:std_logic;	-- DetMFE, read back by the save and restore
begin
	RXDAT<=RXDAT_ss;
	RXED<=RXED_ss;
	DetMF8<=DetMF8_ss;
	DetMFB<=DetMFB_ss;
	DetMFC<=DetMFC_ss;
	DetMFE<=DetMFE_ss;

	process(clk,rstn)begin
		if(rstn='0')then
			ldatin<=(others=>'1');
			dpulse<='0';
		elsif(clk' event and clk='1')then
			dpulse<='0';
			if(break='1' or init='1')then
				ldatin<=(others=>'0');
			elsif(ldatin="1100")then
				dpulse<='1';
			end if;
			ldatin<=ldatin(2 downto 0) & datin;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				ldatin<=DIR(3 downto 0);
				dpulse<=DIR(4);
			elsif(HOLD='1')then
				ldatin<=ldatin;
				dpulse<=dpulse;
			end if;
		end if;
	end process;
	
	process(clk,rstn)begin
		if(rstn='0')then
			nodat<='1';
			lencount<=0;
			curwidth<=bwidth;
			datum<='0';
			sft<='0';
			synccount<=chksync-1;
		elsif(clk' event and clk='1')then
			sft<='0';
			if(init='1' or daterr='1')then
				nodat<='1';
				curwidth<=bitlen;
				synccount<=chksync-1;
			elsif(break='1')then
				nodat<='1';
			elsif(nodat='1')then
				if(dpulse='1')then
					lencount<=0;
					nodat<='0';
				end if;
			else
				if(dpulse='1')then
					if(synccount>0)then
						synccount<=synccount-1;
					else
						datum<='1';
						sft<='1';
					end if;
					--pulse width feedback
					if(lencount>curwidth)then
						if(curwidth<(bitlen+(bitlen/2)))then
							curwidth<=curwidth+1;
						end if;
					else
						if(curwidth>(bitlen/2))then
							curwidth<=curwidth-1;
						end if;
					end if;
					lencount<=0;
				else
					if(lencount=(curwidth+(curwidth/2)))then
						if(synccount=0)then
							datum<='0';
							sft<='1';
						end if;
						lencount<=(curwidth/2)+1;
					else
						lencount<=lencount+1;
					end if;
				end if;
			end if;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				nodat<=DIR(5);
				if(to_integer(unsigned(DIR(36 downto 6)))>(bwidth*2)-(0))then lencount<=0; else lencount<=to_integer(unsigned(DIR(36 downto 6)))+(0); end if;
				if(to_integer(unsigned(DIR(67 downto 37)))>(bwidth*2)-(0))then curwidth<=0; else curwidth<=to_integer(unsigned(DIR(67 downto 37)))+(0); end if;
				datum<=DIR(68);
				sft<=DIR(69);
				if(to_integer(unsigned(DIR(100 downto 70)))>(chksync-1)-(0))then synccount<=0; else synccount<=to_integer(unsigned(DIR(100 downto 70)))+(0); end if;
			elsif(HOLD='1')then
				nodat<=nodat;
				lencount<=lencount;
				curwidth<=curwidth;
				datum<=datum;
				sft<=sft;
				synccount<=synccount;
			end if;
		end if;
	end process;

	curlen<=curwidth;
	
	process(clk,rstn)begin
		if(rstn='0')then
			datsft<=(others=>'0');
			lsft<='0';
		elsif(clk' event and clk='1')then
			if(break='1')then
				datsft<=(others=>'0');
			elsif(sft='1')then
				datsft<=datsft(30 downto 0) & datum;
			end if;
			lsft<=sft;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				datsft<=DIR(132 downto 101);
				lsft<=DIR(133);
			elsif(HOLD='1')then
				datsft<=datsft;
				lsft<=lsft;
			end if;
		end if;
	end process;
	
	process(clk,rstn)begin
		if(rstn='0')then
			RXDAT_ss<=(others=>'0');
			RXED_ss<='0';
			DetMF8_ss<='0';
			DetMFB_ss<='0';
			DetMFC_ss<='0';
			DetMFE_ss<='0';
			fmsync<='0';
			charcount<=0;
			daterr<='0';
		elsif(clk' event and clk='1')then
			RXED_ss<='0';
			DetMF8_ss<='0';
			DetMFB_ss<='0';
			DetMFC_ss<='0';
			DetMFE_ss<='0';
			daterr<='0';
			if(break='1' or init='1')then
				fmsync<='0';
				charcount<=0;
			elsif(lsft='1')then
				if(datsft="10101010101010101111010101101010")then
					fmsync<='1';
					RXED_ss<='1';
					charcount<=0;
					DetMF8_ss<='1';
				elsif(datsft="10101010101010101111010101101111")then
					fmsync<='1';
					RXED_ss<='1';
					charcount<=0;
					DetMFB_ss<='1';
				elsif(datsft="10101010101010101111011101111010")then
					fmsync<='1';
					RXED_ss<='1';
					charcount<=0;
					DetMFC_ss<='1';
				elsif(datsft="10101010101010101111010101111110")then
					fmsync<='1';
					RXED_ss<='1';
					charcount<=0;
					DetMFE_ss<='1';
				elsif(fmsync='1' and datsft(2 downto 0)="100")then
					fmsync<='0';	--
					charcount<=0;	--
					daterr<='1';
				elsif(fmsync='1' and (charcount mod 2)=0 and datsft(0)='0')then
					fmsync<='0';
					charcount<=0;
					daterr<='1';
				elsif(fmsync='1')then
					if(charcount=15)then
						RXED_ss<='1';
						charcount<=0;
					else
						charcount<=charcount+1;
					end if;
				end if;
				RXDAT_ss<=datsft(14) & datsft(12) & datsft(10) & datsft(8) & datsft(6) & datsft(4) & datsft(2) & datsft(0);
			end if;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				RXDAT_ss<=DIR(141 downto 134);
				RXED_ss<=DIR(142);
				DetMF8_ss<=DIR(143);
				DetMFB_ss<=DIR(144);
				DetMFC_ss<=DIR(145);
				DetMFE_ss<=DIR(146);
				fmsync<=DIR(147);
				if(to_integer(unsigned(DIR(178 downto 148)))>(15)-(0))then charcount<=0; else charcount<=to_integer(unsigned(DIR(178 downto 148)))+(0); end if;
				daterr<=DIR(179);
			elsif(HOLD='1')then
				RXDAT_ss<=RXDAT_ss;
				RXED_ss<=RXED_ss;
				DetMF8_ss<=DetMF8_ss;
				DetMFB_ss<=DetMFB_ss;
				DetMFC_ss<=DetMFC_ss;
				DetMFE_ss<=DetMFE_ss;
				fmsync<=fmsync;
				charcount<=charcount;
				daterr<=daterr;
			end if;
		end if;
	end process;
	
	broken<=daterr;
	REG(179+1-1 downto 0)<=daterr &
		std_logic_vector(to_unsigned(charcount-(0),31)) &
		fmsync &
		DetMFE_ss &
		DetMFC_ss &
		DetMFB_ss &
		DetMF8_ss &
		RXED_ss &
		RXDAT_ss &
		lsft &
		datsft &
		std_logic_vector(to_unsigned(synccount-(0),31)) &
		sft &
		datum &
		std_logic_vector(to_unsigned(curwidth-(0),31)) &
		std_logic_vector(to_unsigned(lencount-(0),31)) &
		nodat &
		dpulse &
		ldatin;
end rtl;

				
		