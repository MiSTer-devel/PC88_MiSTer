LIBRARY	IEEE;
USE	IEEE.STD_LOGIC_1164.ALL;
USE IEEE.STD_LOGIC_ARITH.ALL;
USE	IEEE.STD_LOGIC_UNSIGNED.ALL;

entity seekcont is
generic(
	maxtrack	:integer	:=80
);
port(
	uselin	:in std_logic_vector(1 downto 0);
	inireq	:in std_logic;
	seekreq	:in std_logic;
	destin	:in integer range 0 to maxtrack;
	tdi		:in std_logic_vector(3 downto 0);
	
	iniout	:out std_logic_vector(3 downto 0);
	seekout	:out std_logic_vector(3 downto 0);
	dest0	:out integer range 0 to maxtrack;
	dest1	:out integer range 0 to maxtrack;
	dest2	:out integer range 0 to maxtrack;
	dest3	:out integer range 0 to maxtrack;
	tdo	:out std_logic_vector(3 downto 0);
	readyin	:in std_logic;
	
	sendin	:in std_logic_vector(3 downto 0);
	serrin	:in std_logic_vector(3 downto 0);
	sbusyin	:in std_logic_vector(3 downto 0);
	
	seek_end	:out std_logic_vector(3 downto 0);
	seek_err	:out std_logic_vector(3 downto 0);
	readyout	:out std_logic;
	
	seek_pend	:out std_logic_vector(3 downto 0);
	busy	:out std_logic;
	uselout	:out std_logic_vector(1 downto 0);
	
	clk		:in std_logic;
	rstn	:in	std_logic;

	-- save and restore: while HOLD is '1' every register keeps its value; REG has them all
	-- (the layout is in REG<= below), and DIRSet loads DIR back
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(308-1 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(308-1 downto 0)	:=(others=>'0')
);
end seekcont;

architecture rtl of seekcont is
signal	inipend	:std_logic_vector(3 downto 0);
signal	seekpend:std_logic_vector(3 downto 0);
signal	curunit	:integer range 0 to 4;
signal	destb0	:integer range 0 to maxtrack;
signal	destb1	:integer range 0 to maxtrack;
signal	destb2	:integer range 0 to maxtrack;
signal	destb3	:integer range 0 to maxtrack;

signal	dest0_ss	:integer range 0 to maxtrack;	-- dest0, read back by the save and restore
signal	dest1_ss	:integer range 0 to maxtrack;	-- dest1, read back by the save and restore
signal	dest2_ss	:integer range 0 to maxtrack;	-- dest2, read back by the save and restore
signal	dest3_ss	:integer range 0 to maxtrack;	-- dest3, read back by the save and restore
signal	readyout_ss	:std_logic;	-- readyout, read back by the save and restore
signal	tdo_ss	:std_logic_vector(3 downto 0);	-- tdo, read back by the save and restore
signal	iniout_ss	:std_logic_vector(3 downto 0);	-- iniout, read back by the save and restore
signal	seekout_ss	:std_logic_vector(3 downto 0);	-- seekout, read back by the save and restore
signal	seek_end_ss	:std_logic_vector(3 downto 0);	-- seek_end, read back by the save and restore
signal	seek_err_ss	:std_logic_vector(3 downto 0);	-- seek_err, read back by the save and restore
begin
	dest0<=dest0_ss;
	dest1<=dest1_ss;
	dest2<=dest2_ss;
	dest3<=dest3_ss;
	readyout<=readyout_ss;
	tdo<=tdo_ss;
	iniout<=iniout_ss;
	seekout<=seekout_ss;
	seek_end<=seek_end_ss;
	seek_err<=seek_err_ss;


	process(clk,rstn)
	variable tmp	:std_logic;
	variable	sel	:integer range 0 to 4;
	begin
		if(rstn='0')then
			destb0<=0;
			destb1<=0;
			destb2<=0;
			destb3<=0;
			dest0_ss<=0;
			dest1_ss<=0;
			dest2_ss<=0;
			dest3_ss<=0;
			inipend<=(others=>'0');
			seekpend<=(others=>'0');
			curunit<=4;
			readyout_ss<='0';
			tdo_ss<=(others=>'0');
		elsif(clk' event and clk='1')then
			iniout_ss<=(others=>'0');
			seekout_ss<=(others=>'0');
			seek_end_ss<=(others=>'0');
			seek_err_ss<=(others=>'0');
			if(inireq='1' or seekreq='1')then
				case uselin is
				when "00" =>
					inipend(0)<=inireq;
					seekpend(0)<=seekreq;
					destb0<=destin;
					tdo_ss(0)<=tdi(0);
				when "01" =>
					inipend(1)<=inireq;
					seekpend(1)<=seekreq;
					destb1<=destin;
					tdo_ss(1)<=tdi(1);
				when "10" =>
					inipend(2)<=inireq;
					seekpend(2)<=seekreq;
					destb2<=destin;
					tdo_ss(2)<=tdi(2);
				when "11" =>
					inipend(3)<=inireq;
					seekpend(3)<=seekreq;
					destb3<=destin;
					tdo_ss(3)<=tdi(3);
				end case;
			end if;
			
			if(curunit<4)then
				if(sendin(curunit)='1')then
					if(seekpend(curunit)='0' and inipend(curunit)='0')then
						seek_end_ss(curunit)<='1';
					end if;
					curunit<=4;
					readyout_ss<=readyin;
				elsif(serrin(curunit)='1')then
					seek_err_ss(curunit)<='1';
					curunit<=4;
					readyout_ss<=readyin;
--				elsif(sbusyin(curunit)='0')then
--					seek_end_ss(curunit)<='1';
--					curunit<=4;
--					readyout_ss<=readyin;
				end if;
			else
				sel:=4;
				for i in 3 downto 0 loop
					if(inipend(i)='1' or seekpend(i)='1')then
						sel:=i;
					end if;
				end loop;
				if(sel/=4)then
					curunit<=sel;
					iniout_ss(sel)<=inipend(sel);
					seekout_ss(sel)<=seekpend(sel);
					inipend(sel)<='0';
					seekpend(sel)<='0';
					case sel is
					when 0 =>
						dest0_ss<=destb0;
					when 1 =>
						dest1_ss<=destb1;
					when 2 =>
						dest2_ss<=destb2;
					when 3 =>
						dest3_ss<=destb3;
					when others =>
					end case;
				end if;
			end if;
					-- save and restore: last, so this wins
			if(DIRSet='1')then
				if(conv_integer(DIR(30 downto 0))>(maxtrack)-(0))then destb0<=0; else destb0<=conv_integer(DIR(30 downto 0))+(0); end if;
				if(conv_integer(DIR(61 downto 31))>(maxtrack)-(0))then destb1<=0; else destb1<=conv_integer(DIR(61 downto 31))+(0); end if;
				if(conv_integer(DIR(92 downto 62))>(maxtrack)-(0))then destb2<=0; else destb2<=conv_integer(DIR(92 downto 62))+(0); end if;
				if(conv_integer(DIR(123 downto 93))>(maxtrack)-(0))then destb3<=0; else destb3<=conv_integer(DIR(123 downto 93))+(0); end if;
				if(conv_integer(DIR(154 downto 124))>(maxtrack)-(0))then dest0_ss<=0; else dest0_ss<=conv_integer(DIR(154 downto 124))+(0); end if;
				if(conv_integer(DIR(185 downto 155))>(maxtrack)-(0))then dest1_ss<=0; else dest1_ss<=conv_integer(DIR(185 downto 155))+(0); end if;
				if(conv_integer(DIR(216 downto 186))>(maxtrack)-(0))then dest2_ss<=0; else dest2_ss<=conv_integer(DIR(216 downto 186))+(0); end if;
				if(conv_integer(DIR(247 downto 217))>(maxtrack)-(0))then dest3_ss<=0; else dest3_ss<=conv_integer(DIR(247 downto 217))+(0); end if;
				inipend<=DIR(251 downto 248);
				seekpend<=DIR(255 downto 252);
				if(conv_integer(DIR(286 downto 256))>(4)-(0))then curunit<=4; else curunit<=conv_integer(DIR(286 downto 256))+(0); end if;
				readyout_ss<=DIR(287);
				tdo_ss<=DIR(291 downto 288);
				iniout_ss<=DIR(295 downto 292);
				seekout_ss<=DIR(299 downto 296);
				seek_end_ss<=DIR(303 downto 300);
				seek_err_ss<=DIR(307 downto 304);
			elsif(HOLD='1')then
				destb0<=destb0;
				destb1<=destb1;
				destb2<=destb2;
				destb3<=destb3;
				dest0_ss<=dest0_ss;
				dest1_ss<=dest1_ss;
				dest2_ss<=dest2_ss;
				dest3_ss<=dest3_ss;
				inipend<=inipend;
				seekpend<=seekpend;
				curunit<=curunit;
				readyout_ss<=readyout_ss;
				tdo_ss<=tdo_ss;
				iniout_ss<=iniout_ss;
				seekout_ss<=seekout_ss;
				seek_end_ss<=seek_end_ss;
				seek_err_ss<=seek_err_ss;
			end if;
		end if;
	end process;
	
	busy<=	'1' when inipend/="0000" else
				'1' when seekpend/="0000" else
				'0' when curunit=4 else
				'1';
				
	uselout<=	"00" when curunit=0 else
					"01" when curunit=1 else
					"10" when curunit=2 else
					"11" when curunit=3 else
					"00";
	
	seek_pend<=inipend or seekpend;
	
	REG(304+4-1 downto 0)<=seek_err_ss &
		seek_end_ss &
		seekout_ss &
		iniout_ss &
		tdo_ss &
		readyout_ss &
		conv_std_logic_vector(curunit-(0),31) &
		seekpend &
		inipend &
		conv_std_logic_vector(dest3_ss-(0),31) &
		conv_std_logic_vector(dest2_ss-(0),31) &
		conv_std_logic_vector(dest1_ss-(0),31) &
		conv_std_logic_vector(dest0_ss-(0),31) &
		conv_std_logic_vector(destb3-(0),31) &
		conv_std_logic_vector(destb2-(0),31) &
		conv_std_logic_vector(destb1-(0),31) &
		conv_std_logic_vector(destb0-(0),31);
end rtl;

