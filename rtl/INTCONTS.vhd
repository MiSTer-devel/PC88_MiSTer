LIBRARY	IEEE;
USE	IEEE.STD_LOGIC_1164.ALL;
USE IEEE.STD_LOGIC_ARITH.ALL;
USE	IEEE.STD_LOGIC_UNSIGNED.ALL;

entity INTCONTS	is
generic(
	CNTADR	:std_logic_vector(7 downto 0)	:=x"e4";
	MSKADR	:std_logic_vector(7 downto 0)	:=x"e6"
);
port(
	ADR		:in std_logic_vector(7 downto 0);
	IORQn	:in std_logic;
	WRn		:in std_logic;
	RDn		:in std_logic;
	M1n		:in std_logic;
	RFRSHn	:in std_logic;
	DATIN	:in std_logic_vector(7 downto 0);
	DATOUT	:out std_logic_vector(7 downto 0);
	DATOE	:out std_logic;

	INTn	:out std_logic;
	
	INT0n	:in std_logic;
	INT1n	:in std_logic;
	INT2n	:in std_logic;
	INT3n	:in std_logic;
	INT4n	:in std_logic;
	INT5n	:in std_logic;
	INT6n	:in std_logic;
	INT7n	:in std_logic;
	
	cpuclk	:in std_logic;
	ce_r	:in std_logic;		-- the cycles where the old CPU clock rose / fell
	ce_f	:in std_logic;
	clk		:in std_logic;
	rstn	:in std_logic;
	rstnc	:in std_logic;		-- reset for the cpuclk side, released on cpuclk

	--Save and restore. While HOLD is '1' every register keeps its value whatever the
	--inputs do (use it with the resets at '1'); read REG then, and DIRSet loads DIR back (on
	--clk and on cpuclk). DIR is meant to be a value read from REG, and is not checked.
	--REG: INTbn(7:0), M1nb(8), INTRQ(16:9), lINTbn(24:17), INTn(25), INTing(28:26),
	--DATOUT(36:29), INTCLRN(39:37), INTCLR(40), SEND(41), INTmsk(49:42), INTlev(53:50),
	--INTdisCLR(54), LEVwr(55), LEVdat(59:56), LEVin(60), LEVimm(61), MSKCLR(69:62), M1nc(70)
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(70 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(70 downto 0)	:=(others=>'0')
);
end INTCONTS;

architecture MAIN of INTCONTS is
signal	lINTbn	:std_logic_vector(7 downto 0);
signal	INTbn	:std_logic_vector(7 downto 0);
signal	INTcn	:std_logic_vector(7 downto 0);
signal	INTln	:std_logic_vector(7 downto 0);
-- signal	INTmn	:std_logic_vector(7 downto 0);
-- signal	VECoe	:std_logic;
-- signal	lM1n	:std_logic;
signal	INTing	:integer range 0 to 4;
signal	SEND	:std_logic;
signal	INTmsk	:std_logic_vector(7 downto 0);
signal	INTlmsk	:std_logic_vector(7 downto 0);
signal	INTlev	:std_logic_vector(3 downto 0);
signal	IOWRn	:std_logic;
signal	lIOWRn	:std_logic_vector(1 downto 0);
signal	M1nb	:std_logic;
-- signal	RDnb	:std_logic;
signal	M1nc	:std_logic;
-- signal	VECOEc	:std_logic;
signal	INTRQ	:std_logic_vector(7 downto 0);
signal	INTRQm	:std_logic_vector(7 downto 0);
signal	MSKCLR	:std_logic_vector(7 downto 0);	-- requests dropped by a write to MSKADR
signal	INTCLR	:std_logic;
signal	INTCLRN	:integer range 0 to 7;
signal	INTdisCLR	:std_logic;		-- INT DIS FF clear req
signal	LEVwr	:std_logic;		-- a widening write to CNTADR waits for the strobe to end
signal	LEVdat	:std_logic_vector(3 downto 0);
signal	LEVin	:std_logic;		-- inside a write to CNTADR
signal	LEVimm	:std_logic;		-- that write narrows the level: apply it at once
signal	INTo	:std_logic;
signal	DATOUTo	:std_logic_vector(7 downto 0);

function levmask(lev :std_logic_vector(3 downto 0)) return std_logic_vector is
begin
	case lev is
	when x"7" => return "01111111";
	when x"6" => return "00111111";
	when x"5" => return "00011111";
	when x"4" => return "00001111";
	when x"3" => return "00000111";
	when x"2" => return "00000011";
	when x"1" => return "00000001";
	when x"0" => return "00000000";
	when others => return "11111111";
	end case;
end levmask;

begin

	INTlmsk<=levmask(INTlev);

	process(clk,rstn)begin
		if(rstn='0')then
			INTbn<=(others=>'1');
			M1nb<='1';
			-- RDnb<='1';
		elsif(clk' event and clk='1')then
		 if(DIRSet='1')then
			INTbn<=DIR(7 downto 0);
			M1nb<=DIR(8);
		 elsif(HOLD='0')then
			INTbn<=INT7n & INT6n & INT5n & INT4n & INT3n & INT2n & INT1n & INT0n ;
			M1nb<=M1n;
			-- RDnb<=RDn;
		 end if;
		end if;
	end process;

		process(clk,rstn)begin
		if(rstn='0')then
			INTRQ<=(others=>'0');
		elsif(clk' event and clk='1')then
		 if(DIRSet='1')then
			INTRQ<=DIR(16 downto 9);
			lINTbn<=DIR(24 downto 17);
		 elsif(HOLD='0')then
			for i in 0 to 7 loop
				if(MSKCLR(i)='1')then
					INTRQ(i)<='0';
				elsif(INTbn(i)='0' and lINTbn(i)='1')then
					INTRQ(i)<='1';
				elsif(INTCLRN=i and INTCLR='1')then
					INTRQ(i)<='0';
				end if;
			end loop;
			lINTbn<=INTbn;
		 end if;
		end if;
	end process;
	
	-- INTmn<=INTbn or (not INTmsk);

	IOWRn<=IORQn or WRn;
	
	process(cpuclk,rstnc)
	variable imm	:std_logic;
	begin
		if(rstnc='0')then
			INTmsk<=(others=>'1');
			INTlev<=(others=>'0');
			INTdisCLR<='0';
			LEVwr<='0';
			LEVdat<=(others=>'0');
			LEVin<='0';
			LEVimm<='0';
			MSKCLR<=(others=>'0');
		elsif(cpuclk' event and cpuclk='1')then
		 if(DIRSet='1')then
			INTmsk<=DIR(49 downto 42);
			INTlev<=DIR(53 downto 50);
			INTdisCLR<=DIR(54);
			LEVwr<=DIR(55);
			LEVdat<=DIR(59 downto 56);
			LEVin<=DIR(60);
			LEVimm<=DIR(61);
			MSKCLR<=DIR(69 downto 62);
		 elsif(HOLD='0')then
		 MSKCLR<=(others=>'0');
		 if(ce_r='1')then
			INTdisCLR<='0';
			-- A write that narrows the level takes effect during the write. Any
			-- other write takes effect when the write ends, as on a real
			-- PC-8801: an interrupt it lets through is taken one instruction
			-- after the OUT, not at its end.
			if(IOWRn='1')then
				LEVin<='0';
				if(LEVwr='1')then
					INTlev<=LEVdat;
					INTdisCLR<='1';
					LEVwr<='0';
				end if;
			end if;
			if(IOWRn='0')then
				case ADR is
				when CNTADR =>
					LEVin<='1';
					imm:=LEVimm;
					if(LEVin='0')then
						if((levmask(DATIN(3 downto 0)) and not INTlmsk)=x"00" and levmask(DATIN(3 downto 0))/=INTlmsk)then
							imm:='1';
						else
							imm:='0';
						end if;
						LEVimm<=imm;
					end if;
					if(imm='1')then
						INTlev<=DATIN(3 downto 0);
						INTdisCLR<='1';
					else
						LEVdat<=DATIN(3 downto 0);
						LEVwr<='1';
					end if;
				when MSKADR =>
					INTmsk(0)<=DATIN(2);
					INTmsk(1)<=DATIN(1);
					INTmsk(2)<=DATIN(0);
					-- As on a PC-8801FH, a request that is masked before or after the write is dropped,
					-- so one that came while it was masked is not taken when it is unmasked
					MSKCLR<=not (("11111" & DATIN(0) & DATIN(1) & DATIN(2)) and INTmsk);
				when others =>
				end case;
			end if;
		 end if;
		 end if;
		end if;
	end process;
	
	INTRQm<=INTRQ and INTlmsk and INTmsk;
	
	process(clk,rstn)
	variable INTen	:std_logic;
	variable INTx	:integer range 0 to 7;
	begin
		if(rstn='0')then
			-- VECoe<='0';
			-- lM1n<='1';
			INTo<='1';
			INTing<=0;
			DATOUTo<=(others=>'1');
			INTCLRN<=0;
			INTCLR<='0';
			SEND<='0';
		elsif(clk' event and clk='1')then
		 if(DIRSet='1')then
			INTo<=DIR(25);
			INTing<=conv_integer(DIR(28 downto 26));
			-- bits 7-4 and 0 are set and cleared together (x"0", '0'; reset all '1'): they load bit 0's
			DATOUTo<=DIR(29) & DIR(29) & DIR(29) & DIR(29) & DIR(32 downto 29);
			INTCLRN<=conv_integer(DIR(39 downto 37));
			INTCLR<=DIR(40);
			SEND<=DIR(41);
		 elsif(HOLD='0')then
			-- INTCLR<='0';
			--INTen stays '1' through INTing=3 (only entered with a request), so it holds no state
			--across a restore
			INTen:='1';
			if(INTing/=3)then
				INTCLR<='0';
				INTen:='0';
				if(INTing/=4)then
					for i in 7 downto 0 loop
						if(INTRQm(i)='1')then
							INTen:='1';
							INTx:=i;
						end if;
					end loop;
				end if;
				if(INTen='0')then
					if(INTdisCLR='1')then
						INTing<=0;
					end if;
					INTo<='1';
				elsif(INTing=0)then
					INTing<=1;
				end if;
			end if;
			if(INTen='1')then
				case INTing is
				when 1 =>
					if(M1nb='1')then
						INTing<=2;
					end if;
				when 2 =>
					INTo<='0';
					SEND<='0';
					DATOUTo(7 downto 4)<=x"0";
					DATOUTo(3 downto 1)<=conv_std_logic_vector(INTx,3);
					DATOUTo(0)<='0';
					INTCLRN<=INTx;
					-- VECOE<='1';
					if(M1nb='0')then
						INTing<=3;
					end if;
				when 3 =>
					if(M1nb='1' and M1nc='1')then
						if(SEND='0')then
							INTing<=1;
						elsif(IORQn='1')then -- Holds DATOUTo until sampled by CPU
							INTo<='1';
							INTing<=4;
							-- VECOE<='0';
							-- INTCLRN<=INTx;
							INTCLR<='1';
							SEND<='0';
						end if;
					elsif(IORQn='0')then
						SEND<='1';
					end if;
				when others=>
				end case;
			end if;
		 end if;
		end if;
	end process;
	INTn<=INTo;
	DATOUT<=DATOUTo;
	
	process(cpuclk,rstnc)begin
		if(rstnc='0')then
			M1nc<='1';
			-- VECOEc<='0';
		elsif(cpuclk' event and cpuclk='1')then
		 if(DIRSet='1')then
			M1nc<=DIR(70);
		 elsif(HOLD='0' and ce_f='1')then
			M1nc<=M1n;
			-- VECOEc<=VECOE;
		 end if;
		end if;
	end process;
	
	REG<=M1nc & MSKCLR & LEVimm & LEVin & LEVdat & LEVwr & INTdisCLR & INTlev & INTmsk &
		SEND & INTCLR & conv_std_logic_vector(INTCLRN,3) & DATOUTo & conv_std_logic_vector(INTing,3) & INTo &
		lINTbn & INTRQ & M1nb & INTbn;

	DATOE<=	'1' when (M1nc='0' or M1n='0')  and IORQn='0' and RDn='1' else
			'1' when RFRSHn='0' else
			'0';
--	DATOE<='1' when VECOEc='1' and M1nc='0' and RDn='1' and NOTREAD='0' else '0';
--	DATOE<='1' when VECOEc='1' and M1nc='0' and RDn='1' else '0';
--	DATOE<='1' when M1nc='0' and RDn='1' else '0';
		
end MAIN;
						
				
				