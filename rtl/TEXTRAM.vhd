-- Text VRAM, 2**AWIDTH x DWIDTH, both ports on one clock with a clock enable per port. Port B only reads.

library ieee;
use ieee.std_logic_1164.all;
use ieee.std_logic_unsigned.all;
use ieee.std_logic_arith.all;

entity TEXTRAM is
	generic(
		DWIDTH		:integer	:=8;
		AWIDTH		:integer	:=12;
		MS_ID		:integer	:=255		-- its memory area for the save and restore (255: none)
	);
	port(
		address_a	:in std_logic_vector(AWIDTH-1 downto 0);
		address_b	:in std_logic_vector(AWIDTH-1 downto 0);
		clock		:in std_logic := '1';
		data_a		:in std_logic_vector(DWIDTH-1 downto 0);
		data_b		:in std_logic_vector(DWIDTH-1 downto 0);
		wren_a		:in std_logic := '0';
		wren_b		:in std_logic := '0';
		q_a			:out std_logic_vector(DWIDTH-1 downto 0);
		q_b			:out std_logic_vector(DWIDTH-1 downto 0);
		ce_a		:in std_logic := '1';
		ce_b		:in std_logic := '1';

		-- Save and restore: while HOLD is '1' the two ports take nothing (no write, no new
		-- address); REG is ra_b & ra_a, and DIRSet, given while HOLD is '1', loads back what
		-- REG showed. (The contents are not in REG.)
		HOLD		:in std_logic := '0';
		REG			:out std_logic_vector(2*AWIDTH-1 downto 0);
		DIRSet		:in std_logic := '0';
		DIR			:in std_logic_vector(2*AWIDTH-1 downto 0) := (others=>'0');

		-- The contents, through a memory port while held: MS_REQ (a level, until MS_ACK) asks for
		-- the word MS_ADR(AWIDTH-1 downto 0) of the area MS_ADR(23 downto 16); a write takes the low
		-- DWIDTH bits of MS_WDAT, and a read gives them in MS_RDAT.
		-- Port A is borrowed for it: one clock later the word is read (after the write), then MS_ACK
		-- is high for one clock with MS_RDAT (all zero otherwise), and the next request is taken once
		-- MS_REQ has gone low. ra_a, which the borrowing moves, goes back to its value on MS_REL
		-- (given after the last MS_ACK, at the end of a save, with MS_REQ low by then) or on DIRSet
		-- (a load, after the copy); one of them must come before HOLD falls, but for a reset.
		-- REG shows the borrowed address until then: read it before the first MS_REQ or after MS_REL.
		MS_REQ		:in std_logic := '0';
		MS_WR		:in std_logic := '0';
		MS_ADR		:in std_logic_vector(23 downto 0) := (others=>'0');
		MS_WDAT		:in std_logic_vector(15 downto 0) := (others=>'0');
		MS_RDAT		:out std_logic_vector(15 downto 0);
		MS_ACK		:out std_logic;
		MS_REL		:in std_logic := '0'
	);
end TEXTRAM;

architecture RTL of TEXTRAM is
	type MEM_T is array(0 to 2**AWIDTH-1) of std_logic_vector(DWIDTH-1 downto 0);
	signal	mem		:MEM_T := (others=>(others=>'0'));
	signal	ra_a	:integer range 0 to 2**AWIDTH-1 := 0;
	signal	ra_b	:integer range 0 to 2**AWIDTH-1 := 0;
	signal	ms_st	:integer range 0 to 2 := 0;		-- 0 idle, 1 the word read, 2 waiting for MS_REQ to fall
	signal	ms_ack_r	:std_logic := '0';
	signal	ms_rdat_r	:std_logic_vector(15 downto 0) := (others=>'0');
	signal	ms_sel	:std_logic;
	signal	ra_keep	:integer range 0 to 2**AWIDTH-1 := 0;	-- ra_a before the port was borrowed
	signal	lent	:std_logic := '0';				-- the port is borrowed
	signal	qa_i	:std_logic_vector(DWIDTH-1 downto 0);	-- the one read of port A
begin
	assert DWIDTH<=16 and AWIDTH<=16 report "TEXTRAM: too wide for the memory port" severity failure;
	ms_sel<='1' when MS_ID<255 and conv_integer(MS_ADR(23 downto 16))=MS_ID else '0';

	process(clock)begin
		if(clock'event and clock='1')then
		 ms_ack_r<='0';
		 ms_rdat_r<=(others=>'0');
		 if(DIRSet='1')then
			ra_a<=conv_integer(DIR(AWIDTH-1 downto 0));
			ra_b<=conv_integer(DIR(2*AWIDTH-1 downto AWIDTH));
			lent<='0';
			ms_st<=0;
		 elsif(HOLD='1')then
			case ms_st is
				when 0 =>
					if(MS_REQ='1' and ms_sel='1')then
						if(lent='0')then
							ra_keep<=ra_a;
							lent<='1';
						end if;
						if(MS_WR='1')then
							mem(conv_integer(MS_ADR(AWIDTH-1 downto 0)))<=MS_WDAT(DWIDTH-1 downto 0);
						end if;
						ra_a<=conv_integer(MS_ADR(AWIDTH-1 downto 0));
						ms_st<=1;
					elsif(MS_REL='1' and lent='1')then
						ra_a<=ra_keep;
						lent<='0';
					end if;
				when 1 =>
					ms_rdat_r(DWIDTH-1 downto 0)<=qa_i;
					ms_ack_r<='1';
					ms_st<=2;
				when others =>
					if(MS_REQ='0')then
						ms_st<=0;
					end if;
					if(MS_REL='1' and lent='1')then
						ra_a<=ra_keep;
						lent<='0';
					end if;
			end case;
		 else
			ms_st<=0;
			if(lent='1')then
				ra_a<=ra_keep;
				lent<='0';
			end if;
			if(ce_a='1')then
				if(wren_a='1')then
					mem(conv_integer(address_a))<=data_a;
				end if;
				ra_a<=conv_integer(address_a);
			end if;
			if(ce_b='1')then
				ra_b<=conv_integer(address_b);
			end if;
		 end if;
		end if;
	end process;
	REG<=conv_std_logic_vector(ra_b,AWIDTH) & conv_std_logic_vector(ra_a,AWIDTH);

	qa_i<=mem(ra_a);
	q_a<=qa_i;
	q_b<=mem(ra_b);
	MS_RDAT<=ms_rdat_r;
	MS_ACK<=ms_ack_r;

end RTL;
