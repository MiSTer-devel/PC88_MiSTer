LIBRARY	IEEE;
USE	IEEE.STD_LOGIC_1164.ALL;
USE	IEEE.STD_LOGIC_ARITH.ALL;
USE	IEEE.STD_LOGIC_UNSIGNED.ALL;

entity CRTCREGS is
generic(
	DATADR	:std_logic_vector(7 downto 0)	:=x"50";
	CMDADR	:std_logic_vector(7 downto 0)	:=x"51"
);
port(
	ADR		:in std_logic_vector(7 downto 0);
	IORQn	:in std_logic;
	WRn		:in std_logic;
	RDn		:in std_logic;
	DATIN	:in std_logic_vector(7 downto 0);
	DATOUT	:out std_logic_vector(7 downto 0);
	DATOE	:out std_logic;

	CURL	:out std_logic_vector(5 downto 0);
	CURC	:out std_logic_vector(6 downto 0);
	CURE	:out std_logic;
	CURM	:out std_logic;
	CBLINK	:out std_logic;
	VMODE	:out std_logic;
	CRTCen	:out std_logic;
	REVERSE	:out std_logic;
	DMAMODE	:out std_logic;
	H		:out std_logic_vector(6 downto 0);	--Horizontal characters
	B		:out std_logic_vector(1 downto 0);	--Cursor blink
	L		:out std_logic_vector(5 downto 0);	--Vertical Characters
	S		:out std_logic;						--??
	C		:out std_logic_vector(1 downto 0);	--??
	R		:out std_logic_vector(4 downto 0);	--Character height
	V		:out std_logic_vector(2 downto 0);	--Vertical porch
	Z		:out std_logic_vector(4 downto 0);	--Horizontal porch
	AT1		:out std_logic;						--??
	AT0		:out std_logic;						--Color
	SC		:out std_logic;						--??
	ATTR	:out std_logic_vector(4 downto 0);	--Attribute length

	--L, R, V, H and Z of the last RESET whose parameters were all written
	SETL	:out std_logic_vector(5 downto 0);
	SETR	:out std_logic_vector(4 downto 0);
	SETV	:out std_logic_vector(2 downto 0);
	SETVR	:out std_logic_vector(8 downto 0);	-- (V+1)*(R+1), the retrace lines, taken with the set
	SETH	:out std_logic_vector(6 downto 0);
	SETZ	:out std_logic_vector(4 downto 0);
	SETOK	:out std_logic;
	--Toggles on each RESET command
	CRTRST	:out std_logic;
	--Toggles on each RESET or START command
	CMDTOG	:out std_logic;
	--DMA underrun (TRAMCONV): read as bit 3, and the display reads as stopped
	DU		:in std_logic	:='0';
	
	mon0	:out std_logic_vector(7 downto 0);
	mon1	:out std_logic_vector(7 downto 0);
	mon2	:out std_logic_vector(7 downto 0);
	mon3	:out std_logic_vector(7 downto 0);
	mon4	:out std_logic_vector(7 downto 0);

	clk		:in std_logic;
	rstn	:in std_logic;
	ce		:in std_logic;		-- the cycle where the old CPU clock fell

	--Save and restore: while HOLD is '1' every register keeps its value, REG shows
	--those whose outputs are used (not H, B, R, V, Z, AT1, DMAMODE and mon0-4: nothing
	--reads them), and DIRSet, given while HOLD is '1', loads
	--back what REG showed (DIR is not checked). sH, sZ, SETH
	--and SETZ are xored with their reset values.
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(112 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(112 downto 0)	:=(others=>'0')
);
end CRTCREGS;

architecture MAIN of CRTCREGS is
signal	CURCMD	:std_logic_vector(7 downto 0);
signal	DATNUM	:integer range 0 to 7;
signal	IOWRn	:std_logic;
signal	lWRn	:std_logic;
signal	INTen	:std_logic;
signal	DSPen	:std_logic;
signal	RSTTOG	:std_logic;
signal	CMDT	:std_logic;
signal	sL		:std_logic_vector(5 downto 0);
signal	sR		:std_logic_vector(4 downto 0);
signal	sV		:std_logic_vector(2 downto 0);
signal	CURL_q	:std_logic_vector(5 downto 0);
signal	CURC_q	:std_logic_vector(6 downto 0);
signal	CURE_q	:std_logic;
signal	CURM_q	:std_logic;
signal	CBLINK_q	:std_logic;
signal	VMODE_q	:std_logic;
signal	CRTCen_q	:std_logic;
signal	REVERSE_q	:std_logic;
signal	L_q	:std_logic_vector(5 downto 0);
signal	S_q	:std_logic;
signal	C_q	:std_logic_vector(1 downto 0);
signal	AT0_q	:std_logic;
signal	SC_q	:std_logic;
signal	ATTR_q	:std_logic_vector(4 downto 0);
signal	SETL_q	:std_logic_vector(5 downto 0);
signal	SETR_q	:std_logic_vector(4 downto 0);
signal	SETV_q	:std_logic_vector(2 downto 0);
signal	SETVR_q	:std_logic_vector(8 downto 0);
signal	SETOK_q	:std_logic;
signal	sH		:std_logic_vector(6 downto 0);
signal	sZ		:std_logic_vector(4 downto 0);
signal	SETH_q	:std_logic_vector(6 downto 0);
signal	SETZ_q	:std_logic_vector(4 downto 0);
constant	HRST	:std_logic_vector(6 downto 0)	:="1001110";
constant	ZRST	:std_logic_vector(4 downto 0)	:="11000";
begin
	IOWRn<=IORQn or WRn;
	process(clk,rstn)begin
		if(rstn='0')then
			CURL_q<=(others=>'0');
			CURC_q<=(others=>'0');
			CURE_q<='0';
			CURM_q<='0';
			CBLINK_q<='0';
			CURCMD<=(others=>'0');
			DATNUM<=0;
			CRTCen_q<='0';
			DMAMODE<='0';
			REVERSE_q<='0';
			INTen<='0';
			DSPen<='0';
			RSTTOG<='0';
			CMDT<='0';
			SETOK_q<='0';
			--H and Z as a full 80-character line until a set is written (TRAMCONV reads SETH as it is)
			sH<=HRST;
			sZ<=ZRST;
			SETH_q<=HRST;
			SETZ_q<=ZRST;
			mon1<=x"00";
			mon2<=x"00";
			mon3<=x"00";
			mon4<=x"00";
		elsif(clk' event and clk='1')then
		 if(DIRSet='1')then
			CURL_q<=DIR(78) & DIR(4 downto 0);
			CURC_q<=DIR(11 downto 5);
			CURE_q<=DIR(12);
			CURM_q<=DIR(13);
			CBLINK_q<=DIR(14);
			CURCMD<=DIR(22 downto 15);
			DATNUM<=conv_integer(DIR(25 downto 23));
			CRTCen_q<=DIR(26);
			REVERSE_q<=DIR(27);
			INTen<=DIR(28);
			DSPen<=DIR(29);
			RSTTOG<=DIR(30);
			SETOK_q<=DIR(31);
			L_q<=DIR(37 downto 32);
			sL<=DIR(43 downto 38);
			VMODE_q<=DIR(44);
			S_q<=DIR(45);
			C_q<=DIR(47 downto 46);
			sR<=DIR(52 downto 48);
			sV<=DIR(55 downto 53);
			AT0_q<=DIR(56);
			SC_q<=DIR(57);
			ATTR_q<=DIR(62 downto 58);
			SETL_q<=DIR(68 downto 63);
			SETR_q<=DIR(73 downto 69);
			SETV_q<=DIR(76 downto 74);
			lWRn<=DIR(77);
			CMDT<=DIR(79);
			sH<=DIR(86 downto 80) xor HRST;
			sZ<=DIR(91 downto 87) xor ZRST;
			SETH_q<=DIR(98 downto 92) xor HRST;
			SETZ_q<=DIR(103 downto 99) xor ZRST;
			SETVR_q<=DIR(112 downto 104);
		 elsif(HOLD='0' and ce='1')then
			if(IOWRn='0' and lWRn='1')then
				case ADR is
				when CMDADR =>
					CURCMD<=DATIN;
					DATNUM<=0;
					DMAMODE<='0';
					case DATIN(7 downto 5) is
					when "000" =>	--Reset, Stop Display
						CURL_q<=(others=>'0');
						CURC_q<=(others=>'0');
						CURE_q<='0';
						CURM_q<='0';
						CBLINK_q<='0';
						CRTCen_q<='0';
						DSPen<='0';
						INTen<='0';
						RSTTOG<=not RSTTOG;
						CMDT<=not CMDT;
					when "001" =>	--Start display
						CRTCen_q<='1';
						DSPen<='1';
						REVERSE_q<=DATIN(0);
						CMDT<=not CMDT;
					when "010" =>	--Set Interrupt Mask
						if(DATIN(0)='0')then
							CRTCen_q<='0';	-- Stop display due to stop DMA caused by interrupt
							INTen<='1';
						else
							INTen<='0';
						end if;
					when "100" =>	--Load Cursor Position
						CURE_q<=DATIN(0);
					when others =>
					end case;
				when DATADR=>
					case CURCMD is
					when x"00" =>
						case DATNUM is
						when 0 =>
							DMAMODE<=DATIN(7);
							H<=DATIN(6 downto 0);
							sH<=DATIN(6 downto 0);
							mon0<=DATIN;
						when 1 =>
							B<=DATIN(7 downto 6);
							L_q<=DATIN(5 downto 0);
							sL<=DATIN(5 downto 0);
							if(DATIN(5 downto 0)="010011")then	--x"93":20 Lines
								VMODE_q<='0';
							--elsif(DATIN(5 downto 0)="011000")then	--x"98":25 Lines
							else
								VMODE_q<='1';
							end if;
							mon1<=DATIN;
						when 2 =>
							S_q<=DATIN(7);
							C_q<=DATIN(6 downto 5);
							R<=DATIN(4 downto 0);
							sR<=DATIN(4 downto 0);
							mon2<=DATIN;
						when 3 =>
							V<=DATIN(7 downto 5);
							sV<=DATIN(7 downto 5);
							Z<=DATIN(4 downto 0);
							sZ<=DATIN(4 downto 0);
							mon3<=DATIN;
						when 4 =>
							AT1<=DATIN(7);
							AT0_q<=DATIN(6);
							SC_q<=DATIN(5);
							ATTR_q<=DATIN(4 downto 0);
							mon4<=DATIN;
							SETL_q<=sL;
							SETR_q<=sR;
							SETV_q<=sV;
							SETVR_q<=conv_std_logic_vector((conv_integer(sV)+1)*(conv_integer(sR)+1),9);
							SETH_q<=sH;
							SETZ_q<=sZ;
							SETOK_q<='1';
						when others=>
						end case;
					when x"80" =>
						case DATNUM is
						when 0 =>
							CURC_q<=DATIN(6 downto 0);
						when 1 =>
							CURL_q<=DATIN(5 downto 0);
						when others =>
						end case;
					when x"81" =>
						case DATNUM is
						when 0 =>
							CURC_q<=DATIN(6 downto 0);
						when 1 =>
							CURL_q<=DATIN(5 downto 0);
						when others =>
						end case;
					when others =>
					end case;
					if(DATNUM<7)then
						DATNUM<=DATNUM+1;
					end if;
				when others =>
				end case;
			end if;
			lWRn<=IOWRn;
		 end if;
		end if;
	end process;
	
	CRTRST<=RSTTOG;
	CURL<=CURL_q;
	CURC<=CURC_q;
	CURE<=CURE_q;
	CURM<=CURM_q;
	CBLINK<=CBLINK_q;
	VMODE<=VMODE_q;
	CRTCen<=CRTCen_q;
	REVERSE<=REVERSE_q;
	L<=L_q;
	S<=S_q;
	C<=C_q;
	AT0<=AT0_q;
	SC<=SC_q;
	ATTR<=ATTR_q;
	SETL<=SETL_q;
	SETR<=SETR_q;
	SETV<=SETV_q;
	SETVR<=SETVR_q;
	SETH<=SETH_q;
	SETZ<=SETZ_q;
	SETOK<=SETOK_q;
	REG<=
		SETVR_q & (SETZ_q xor ZRST) & (SETH_q xor HRST) & (sZ xor ZRST) & (sH xor HRST) &
		CMDT & CURL_q(5) & lWRn & SETV_q & SETR_q & SETL_q & ATTR_q & SC_q & AT0_q & sV & sR & C_q & S_q &
		VMODE_q & sL & L_q & SETOK_q & RSTTOG & DSPen &
		INTen & REVERSE_q & CRTCen_q & conv_std_logic_vector(DATNUM,3) & CURCMD & CBLINK_q &
		CURM_q & CURE_q & CURC_q & CURL_q(4 downto 0);
	CMDTOG<=CMDT;
	DATOUT<=x"00" when ADR=DATADR else "000" & (DSPen and not DU) & DU & '0' & (INTen and DSPen) & '0';
	DATOE<='1' when (ADR=CMDADR or ADR=DATADR) and IORQn='0' and RDn='0' else '0';
	
end MAIN;
