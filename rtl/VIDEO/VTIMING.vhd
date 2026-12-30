library ieee;
use ieee.std_logic_1164.all;
use ieee.std_logic_arith.all;
use ieee.std_logic_unsigned.all;
use work.VIDEO_TIMING_pkg.all;

entity VTIMING is
generic(
	DOTPU	:integer	:=8;
	HWIDTH	:integer	:=800;
	VWIDTH	:integer	:=525;
	HVIS	:integer	:=640;
	VVIS	:integer	:=400;
	CPD		:integer	:=3;		--clocks per dot
	HFP		:integer	:=3;
	HSY		:integer	:=12;
	VFP		:integer	:=51;
	VSY		:integer	:=2
);	
port(
	VT24	:in std_logic	:='0';		-- 1:24kHz or 15kHz timing (lines from the CRTC)
	VT15	:in std_logic	:='0';		-- 1:15kHz timing
	VEND24	:in integer range 0 to VWMAX-1	:=VWMAX-1;	-- last line in 24kHz or 15kHz timing

	VCOUNT	:out integer range 0 to VWMAX-1;
	HUCOUNT	:out integer range 0 to HUWMAX-1;
	UCOUNT	:out integer range 0 to DOTPU-1;
	
	HCOMP	:out std_logic;
	VCOMP	:out std_logic;
	
	clk2	:out std_logic;
	clk3	:out std_logic;
	
	clk		:in std_logic;
	rstn	:in std_logic;
	CE3		:out std_logic;

	HUENDT	:in integer range 0 to HUWMAX-1	:=HUWIDTH24-1;	-- last character of a line in 24kHz or 15kHz timing

	--Save and restore: while HOLD is '1' every register keeps its value, REG shows
	--them but clk2sft and dotced, and DIRSet, given while HOLD is '1', loads
	--back what REG showed (DIR is not checked). All zero in REG is
	--a state the counters can hold (the 3-clock ring is kept as the number of its phase).
	--Not in REG: clk2 is not used, and dotced is only clk3, the video out's pixel clock.
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(59 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(59 downto 0)	:=(others=>'0')
);
end VTIMING;
architecture MAIN of VTIMING is
constant 	HUWIDTH :integer	:=HWIDTH/DOTPU;
constant 	HUVIS	:integer	:=HVIS/DOTPU;
constant 	HBP		:integer	:=HUWIDTH-HUVIS-HFP-HSY;
constant 	HIV		:integer	:=HFP+HSY+HBP;
constant 	VBP		:integer	:=VWIDTH-VVIS-VFP-VSY;
constant	VIV		:integer	:=VFP+VSY+VBP;

signal	vcounter	:integer range 0 to VWMAX-1;
signal	hucounter	:integer range 0 to HUWMAX-1;
signal	vend	:integer range 0 to VWMAX-1;
signal	huend	:integer range 0 to HUWMAX-1;
signal	ucounter	:integer range 0 to DOTPU-1;
signal	hcompb	:std_logic;
signal	vcompb	:std_logic;
signal	clk2sft	:std_logic_vector(1 downto 0);
signal	clk3sft	:std_logic_vector(2 downto 0);
signal	clk3b	:std_logic;
signal	dotacc	:integer range 0 to DOTDENMAX-1;
signal	dotnum	:integer range 0 to DOTDENMAX-1;
signal	dotden	:integer range 1 to DOTDENMAX;
signal	dotce	:std_logic;
signal	dotced	:std_logic;
signal	VCOUNTo	:integer range 0 to VWMAX-1;
signal	vcv,vcov	:std_logic_vector(10 downto 0);
signal	HUCOUNTo	:integer range 0 to HUWMAX-1;
signal	UCOUNTo	:integer range 0 to DOTPU-1;
signal	VCOMPo	:std_logic;
signal	HCOMPo	:std_logic;
signal	clk3ph	:std_logic_vector(1 downto 0);

begin

	process(clk,rstn)begin
		if(rstn='0')then
			clk2sft<="01";
			clk3sft<="001";
		elsif(clk' event and clk='1')then
			if(DIRSet='1')then
				case DIR(1 downto 0) is
					when "01" =>	clk3sft<="010";
					when "10" =>	clk3sft<="100";
					when others =>	clk3sft<="001";
				end case;
			elsif(HOLD='0')then
				clk2sft<=clk2sft(0) & clk2sft(1);
				clk3sft<=clk3sft(1 downto 0) & clk3sft(2);
			end if;
		end if;
	end process;
	clk3ph<=clk3sft(2) & clk3sft(1);	-- the ring is one-hot
	clk2<=clk2sft(1);

	--24kHz: dot enable at DOTNUM24/DOTDEN24 of clk (every 3 or 4 clocks)
	--15kHz: at DOTNUM15/DOTDEN15 (every 5 or 6 clocks)
	dotnum<=DOTNUM15 when VT15='1' else DOTNUM24;
	dotden<=DOTDEN15 when VT15='1' else DOTDEN24;
	process(clk,rstn)begin
		if(rstn='0')then
			dotacc<=0;
			dotce<='0';
			dotced<='0';
		elsif(clk' event and clk='1')then
			if(DIRSet='1')then
				dotacc<=conv_integer(DIR(12 downto 2));
				dotce<=DIR(13);
			elsif(HOLD='0')then
				if(dotacc+dotnum>=dotden)then
					dotacc<=dotacc+dotnum-dotden;
					dotce<='1';
				else
					dotacc<=dotacc+dotnum;
					dotce<='0';
				end if;
				dotced<=dotce;
			end if;
		end if;
	end process;

	clk3<=dotced when VT24='1' else clk3sft(2);
	clk3b<=dotce when VT24='1' else clk3sft(1);
	CE3<=clk3b;

	vend<=VEND24 when VT24='1' else VWIDTH-1;
	huend<=HUENDT when VT24='1' else (HWIDTH/DOTPU)-1;

	process(clk,rstn)begin
		if(rstn='0')then
			vcounter<=VWIDTH-1;
			hucounter<=0;
			ucounter<=0;
			hcompb<='0';
			vcompb<='0';
		elsif(clk' event and clk='1')then
		 if(DIRSet='1')then
			vcounter<=conv_integer(DIR(58) & DIR(23 downto 14));
			hucounter<=conv_integer(DIR(30 downto 24));
			ucounter<=conv_integer(DIR(33 downto 31));
			hcompb<=DIR(34);
			vcompb<=DIR(35);
		 elsif(HOLD='0' and clk3b='1')then
			hcompb<='0';
			vcompb<='0';
			if(ucounter=(DOTPU-1))then
				ucounter<=0;
				if(hucounter>=huend)then
					hucounter<=0;
					hcompb<='1';
					if(vcounter>=vend)then
						vcounter<=0;
						vcompb<='1';
					else 
						vcounter<=vcounter+1;
					end if;
				else
					hucounter<=hucounter+1;
				end if;
			else
				ucounter<=ucounter+1;
			end if;
		 end if;
		end if;
	end process;
	
	
	process(clk,rstn)begin
		if(rstn='0')then
			VCOUNTo<=0;
			HUCOUNTo<=0;
			UCOUNTo<=0;
			VCOMPo<='0';
			HCOMPo<='0';
		elsif(clk' event and clk='1')then
			if(DIRSet='1')then
				VCOUNTo<=conv_integer(DIR(59) & DIR(45 downto 36));
				HUCOUNTo<=conv_integer(DIR(52 downto 46));
				UCOUNTo<=conv_integer(DIR(55 downto 53));
				VCOMPo<=DIR(56);
				HCOMPo<=DIR(57);
			elsif(HOLD='0')then
				VCOUNTo<=vcounter;
				HUCOUNTo<=hucounter;
				UCOUNTo<=ucounter;
				VCOMPo<=vcompb;
				HCOMPo<=hcompb;
			end if;
		end if;
	end process;
	VCOUNT<=VCOUNTo;
	HUCOUNT<=HUCOUNTo;
	UCOUNT<=UCOUNTo;
	VCOMP<=VCOMPo;
	HCOMP<=HCOMPo;

	vcv<=conv_std_logic_vector(vcounter,11);
	vcov<=conv_std_logic_vector(VCOUNTo,11);
	assert DOTPU<=8 report "VTIMING: REG holds the dot count in 3 bits" severity failure;
	REG<=vcov(10) & vcv(10) & HCOMPo & VCOMPo & conv_std_logic_vector(UCOUNTo,3) & conv_std_logic_vector(HUCOUNTo,7) &
		vcov(9 downto 0) & vcompb & hcompb & conv_std_logic_vector(ucounter,3) &
		conv_std_logic_vector(hucounter,7) & vcv(9 downto 0) & dotce &
		conv_std_logic_vector(dotacc,11) & clk3ph;

end MAIN;
					
			
			
	
