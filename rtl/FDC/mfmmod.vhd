LIBRARY	IEEE;
USE	IEEE.STD_LOGIC_1164.ALL;
USE	IEEE.NUMERIC_STD.ALL;
USE	IEEE.STD_LOGIC_UNSIGNED.ALL;

entity mfmmod is
port(
	txdat	:in std_logic_vector(7 downto 0);
	txwr	:in std_logic;
	txma1	:in std_logic;
	txmc2	:in std_logic;
	break	:in std_logic;
	
	txemp	:out std_logic;
	txend	:out std_logic;
	
	bitout	:out std_logic;
	writeen	:out std_logic;
	
	sft		:in std_logic;
	clk		:in std_logic;
	rstn	:in std_logic;

	-- save and restore: while HOLD is '1' every register keeps its value; REG has them all
	-- (the layout is in REG<= below), and DIRSet loads DIR back
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(67-1 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(67-1 downto 0)	:=(others=>'0');
	-- '1' while nothing is being sent or waits to be: no character held (nxtemp), none being shifted
	-- (bitcount 0) and the end of the last one taken (txend). Then writeen, getnext and bitout are 0,
	-- and cursft and nxtsft are loaded before they are read (a save of the FDC waits for it)
	QUIET	:out std_logic
);
end mfmmod;

architecture rtl of mfmmod is
signal	cursft	:std_logic_vector(14 downto 0);
signal	nxtsft	:std_logic_vector(14 downto 0);
signal	bitcount:integer range 0 to 15;
signal	getnext	:std_logic;
signal	nxtemp	:std_logic;
signal	lastlsb	:std_logic;

signal	bitout_ss	:std_logic;	-- bitout, read back by the save and restore
signal	writeen_ss	:std_logic;	-- writeen, read back by the save and restore
signal	txend_ss	:std_logic;	-- txend, read back by the save and restore
begin
	bitout<=bitout_ss;
	writeen<=writeen_ss;
	txend<=txend_ss;

	process(clk,rstn)begin
		if(rstn='0')then
			nxtemp<='1';
			nxtsft<=(others=>'0');
		elsif(clk' event and clk='1')then
			if(break='1')then
				nxtemp<='1';
				nxtsft<=(others=>'0');
			elsif(nxtemp='1' )then
				if(txwr='1')then
					for i in 0 to 6 loop
						nxtsft(i*2)<=txdat(i);
						if(txdat(i)='0' and txdat(i+1)='0')then
							nxtsft(i*2+1)<='1';
						else
							nxtsft(i*2+1)<='0';
						end if;
					end loop;
					nxtsft(14)<=txdat(7);
					nxtemp<='0';
				elsif(txma1='1')then
					nxtsft<="100010010001001";
					nxtemp<='0';
				elsif(txmc2='1')then
					nxtsft<="101001000100100";
					nxtemp<='0';
				end if;
			else
				if(getnext='1')then
					nxtemp<='1';
				end if;
			end if;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				nxtemp<=DIR(0);
				nxtsft<=DIR(15 downto 1);
			elsif(HOLD='1')then
				nxtemp<=nxtemp;
				nxtsft<=nxtsft;
			end if;
		end if;
	end process;
	
	txemp<=nxtemp and not(txwr or txma1 or txmc2);
	QUIET<='1' when nxtemp='1' and bitcount=0 and txend_ss='1' else '0';
	
	process(clk,rstn)begin
		if(rstn='0')then
			getnext<='0';
			cursft<=(others=>'1');
			bitout_ss<='0';
			writeen_ss<='0';
			bitcount<=0;
			txend_ss<='1';
			lastlsb<='1';
		elsif(clk' event and clk='1')then
			bitout_ss<='0';
			getnext<='0';
			if(break='1')then
				writeen_ss<='0';
				bitcount<=0;
			elsif(sft='1')then
				if(bitcount>0)then
					bitout_ss<=cursft(14);
					cursft<=cursft(13 downto 0) & '1';
					bitcount<=bitcount-1;
				else
					txend_ss<='1';
					if(nxtemp='0')then
						txend_ss<='0';
						getnext<='1';
						cursft<=nxtsft(14 downto 0);
						if(lastlsb='0' and nxtsft(14)='0')then
							bitout_ss<='1';
						else
							bitout_ss<='0';
						end if;
						lastlsb<=nxtsft(0);
						bitcount<=15;
						writeen_ss<='1';
					else
						writeen_ss<='0';
					end if;
				end if;
			end if;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				getnext<=DIR(16);
				cursft<=DIR(31 downto 17);
				bitout_ss<=DIR(32);
				writeen_ss<=DIR(33);
				if(to_integer(unsigned(DIR(64 downto 34)))>(15)-(0))then bitcount<=0; else bitcount<=to_integer(unsigned(DIR(64 downto 34)))+(0); end if;
				txend_ss<=DIR(65);
				lastlsb<=DIR(66);
			elsif(HOLD='1')then
				getnext<=getnext;
				cursft<=cursft;
				bitout_ss<=bitout_ss;
				writeen_ss<=writeen_ss;
				bitcount<=bitcount;
				txend_ss<=txend_ss;
				lastlsb<=lastlsb;
			end if;
		end if;
	end process;
	REG(66+1-1 downto 0)<=lastlsb &
		txend_ss &
		std_logic_vector(to_unsigned(bitcount-(0),31)) &
		writeen_ss &
		bitout_ss &
		cursft &
		getnext &
		nxtsft &
		nxtemp;
end rtl;
	