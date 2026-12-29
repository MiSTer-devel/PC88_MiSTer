LIBRARY	IEEE;
	USE	IEEE.STD_LOGIC_1164.ALL;
	USE	IEEE.NUMERIC_STD.ALL;
	USE	IEEE.STD_LOGIC_UNSIGNED.ALL;

entity FECcont is
generic(
	SDRAWIDTH	:integer	:=22
);
port(
	HIGHADDR	:in std_logic_vector(15 downto 0);
	BUFADDR		:out std_logic_vector(7 downto 0);
	RD			:in std_logic;
	WR			:in std_logic;
	RDDAT		:out std_logic_vector(15 downto 0);
	WRDAT		:in std_logic_vector(15 downto 0);
	BUFRD		:out std_logic;
	BUFWR		:out std_logic;
	BUFWAIT		:in std_logic;
	BUSY		:out std_logic;
	
	SDR_ADDR	:out std_logic_vector(SDRAWIDTH-1 downto 0);
	SDR_RD		:out std_logic;
	SDR_WR		:out std_logic;
	SDR_RDAT	:in std_logic_vector(15 downto 0);
	SDR_WDAT	:out std_logic_vector(15 downto 0);
	SDR_WAIT	:in std_logic;
	
	clk			:in std_logic;
	rstn		:in std_logic;
	-- save and restore: while HOLD is '1' the registers keep their value; REG is, from
	-- bit 0, CURADDR, state, intstate (0 to 2 in the order of their types; 3 loads as 0), SDR_RD, SDR_WR, BUFRD, BUFWR, mwait;
	-- DIRSet loads DIR
	HOLD	:in std_logic	:='0';
	REG		:out std_logic_vector(17 downto 0);
	DIRSet	:in std_logic	:='0';
	DIR		:in std_logic_vector(17 downto 0)	:=(others=>'0')
);
end FECcont;

architecture rtl of FECcont is
signal	CURADDR	:std_logic_vector(7 downto 0);
type state_t is(
	st_IDLE,
	st_READ,
	st_WRITE
);
signal state	:state_t;
type intstate_t is(
	is_RD,
	is_WR,
	is_NEXT
);
signal	intstate	:intstate_t;
-- (mwait was a variable: read before it is set in a clock, so a signal does the same)
signal	mwait	:integer range 0 to 3;
signal	SDR_RDb,SDR_WRb,BUFRDb,BUFWRb	:std_logic;
signal	stn,isn	:integer range 0 to 3;

begin

	BUSY<=	'1' when RD='1' else
			'1' when WR='1' else
			'1' when state=st_READ else
			'1' when state=st_WRITE else
			'0';
	
	SDR_ADDR<=HIGHADDR(SDRAWIDTH-9 downto 0) & CURADDR;
	BUFADDR<=CURADDR;
	
	RDDAT<=SDR_RDAT;
	SDR_RD<=SDR_RDb; SDR_WR<=SDR_WRb; BUFRD<=BUFRDb; BUFWR<=BUFWRb;
	stn<=1 when state=st_READ else 2 when state=st_WRITE else 0;
	isn<=1 when intstate=is_WR else 2 when intstate=is_NEXT else 0;
	REG<=std_logic_vector(to_unsigned(mwait,2)) & BUFWRb & BUFRDb & SDR_WRb & SDR_RDb &
		std_logic_vector(to_unsigned(isn,2)) & std_logic_vector(to_unsigned(stn,2)) & CURADDR;
	SDR_WDAT<=WRDAT;
	
	process(clk,rstn)
	begin
		if(rstn='0')then
			CURADDR<=(others=>'0');
			state<=st_IDLE;
			SDR_RDb<='0';
			SDR_WRb<='0';
			BUFRDb<='0';
			BUFWRb<='0';
			mwait<=0;
		elsif(clk' event and clk='1')then
		 if(DIRSet='1')then
			CURADDR<=DIR(7 downto 0);
			case to_integer(unsigned(DIR(9 downto 8))) is
				when 1 => state<=st_READ;
				when 2 => state<=st_WRITE;
				when others => state<=st_IDLE;
			end case;
			case to_integer(unsigned(DIR(11 downto 10))) is
				when 1 => intstate<=is_WR;
				when 2 => intstate<=is_NEXT;
				when others => intstate<=is_RD;
			end case;
			SDR_RDb<=DIR(12); SDR_WRb<=DIR(13); BUFRDb<=DIR(14); BUFWRb<=DIR(15);
			mwait<=to_integer(unsigned(DIR(17 downto 16)));
		 elsif(HOLD='0')then
			if(mwait/=0)then
				mwait<=mwait-1;
			else
				case state is
				when st_IDLE =>
					if(RD='1')then
						CURADDR<=(others=>'0');
						intstate<=is_RD;
						SDR_RDb<='1';
						state<=st_READ;
						mwait<=1;
					elsif(WR='1')then
						CURADDR<=(others=>'0');
						intstate<=is_RD;
						BUFRDb<='1';
						state<=st_WRITE;
						mwait<=1;
					end if;
					
				when st_READ =>
					case intstate is
					when is_RD =>
						if(SDR_WAIT='0')then
							BUFWRb<='1';
							intstate<=is_WR;
							mwait<=1;
						end if;
					when is_WR =>
						if(BUFWAIT='0')then
							SDR_RDb<='0';
							BUFWRb<='0';
							intstate<=is_NEXT;
						end if;
					when is_NEXT =>
						if(CURADDR/=x"ff")then
							CURADDR<=CURADDR+x"01";
							intstate<=is_RD;
							SDR_RDb<='1';
							mwait<=1;
						else
							state<=st_IDLE;
						end if;
					when others =>
						state<=st_IDLE;
					end case;
				when st_WRITE =>
					case intstate is
					when is_RD =>
						if(BUFWAIT='0')then
							SDR_WRb<='1';
							intstate<=is_WR;
							mwait<=1;
						end if;
					when is_WR =>
						if(SDR_WAIT='0')then
							SDR_WRb<='0';
							BUFRDb<='0';
							intstate<=is_NEXT;
						end if;
					when is_NEXT =>
						if(CURADDR/=x"ff")then
							CURADDR<=CURADDR+x"01";
							intstate<=is_RD;
							BUFRDb<='1';
							mwait<=1;
						else
							state<=st_IDLE;
						end if;
					when others =>
						state<=st_IDLE;
					end case;
				when others =>
					state<=st_IDLE;
				end case;
			end if;
		 end if;
		end if;
	end process;
	
end rtl;
