--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_board_top (Physical Cyclone IV EP4CE6E22C8N Board Wrapper)
-- Task    : BRD-T02 (Decision D-08 Board Wrapper + PC UART Telemetry Bridge)
-- Author  : Ahmed Ramadan (AR) — Project Leader & System Architect
-- Version : v1.0
-- Date    : 2026-12-09
-- Purpose : Complete hardware wrapper for RZ-EasyFPGA / OurFPGA EP4CE6E22C8N:
--           - Instantiates unmodified IC-12 core `sa_top`
--           - Debounces 4 active-low pushbuttons (PIN_88..91):
--               KEY1: Toggle x0 | KEY2: Toggle x1 | KEY3: Run Start | KEY4: Auto-Step 00..11
--           - Receives PC USB-UART commands (PIN_115 @ 115200 8N1):
--               '0'->(0,0), '1'->(0,1), '2'->(1,0), '3'->(1,1), 'S'->Run current
--           - Measures exact hardware clock cycles from start_i to done_o
--           - Transmits 16-byte ASCII telemetry `X:a,b|Y:c|C:ddd\n` over UART TX (PIN_114)
--           - Drives 4 active-low LEDs (PIN_87..84) + 4-digit 7-Segment (PIN_133..127).
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity sa_board_top is
  generic (
    G_CLK_HZ        : positive := 50_000_000;
    G_BAUD_HZ       : positive := 115_200;
    G_DEBOUNCE_CLKS : positive := 500_000;    -- 10 ms @ 50 MHz
    G_STRETCH_CLKS  : positive := 10_000_000  -- 200 ms LED4 done flash @ 50 MHz
  );
  port (
    clk_50m_i   : in  std_logic;                     -- PIN_23 (50 MHz oscillator)
    rst_btn_n_i : in  std_logic;                     -- PIN_25 (Active-low RESET button)
    key_n_i     : in  std_logic_vector(1 to 4);      -- PIN_88..91 (Active-low KEY1..KEY4)
    uart_rx_i   : in  std_logic;                     -- PIN_115 (CH340 USB-UART RX from PC)
    uart_tx_o   : out std_logic;                     -- PIN_114 (CH340 USB-UART TX to PC)
    led_n_o     : out std_logic_vector(1 to 4);      -- PIN_87..84 (Active-low LED1..LED4)
    seg_dig_n_o : out std_logic_vector(3 downto 0);  -- PIN_137..133 (DIG4..DIG1, [0]=PIN_133)
    seg_n_o     : out std_logic_vector(7 downto 0)   -- PIN_127..128 (dp,g,f,e,d,c,b,a, [0]=PIN_128)
  );
end entity sa_board_top;

architecture rtl of sa_board_top is
  -- Board-level synchronized reset
  signal rst_ff1_r    : std_logic := '0';
  signal rst_sync_n_r : std_logic := '0';

  -- Latched XOR inputs & NPU trigger sequencer (holds x0/x1 4 clk before start)
  signal reg_x0_r     : std_logic := '0';
  signal reg_x1_r     : std_logic := '0';
  signal auto_idx_r   : unsigned(1 downto 0) := "00";
  signal trig_cnt_r   : natural range 0 to 6 := 0;
  signal core_start_r : std_logic := '0';

  -- Core outputs (active-high logical inside wrapper; inverted only at LED pins)
  signal core_class_s : std_logic;
  signal core_busy_s  : std_logic;
  signal core_done_s  : std_logic;

  -- Hardware latency cycle counter (counts clocks from core_start pulse to core_done_s)
  signal counting_r   : std_logic := '0';
  signal cyc_cnt_r    : natural range 0 to 999 := 0;
  signal last_cyc_r   : natural range 0 to 999 := 0;

  -- Stretched done pulse for human-visible LED4 flash (OI-07)
  signal stretch_cnt_r : natural range 0 to G_STRETCH_CLKS := 0;
  signal done_led_r    : std_logic := '0';

  -- Button synchronizers & debouncers (4 buttons)
  signal key_ff1_r   : std_logic_vector(1 to 4) := (others => '1');
  signal key_ff2_r   : std_logic_vector(1 to 4) := (others => '1');
  signal key_clean_r : std_logic_vector(1 to 4) := (others => '1');
  signal key_prev_r  : std_logic_vector(1 to 4) := (others => '1');
  signal key_press_s : std_logic_vector(1 to 4);
  type t_db_arr is array (1 to 4) of natural range 0 to G_DEBOUNCE_CLKS;
  signal db_cnt_r    : t_db_arr := (others => 0);

  -- UART RX / TX signals
  signal rx_vld_s    : std_logic;
  signal rx_data_s   : std_logic_vector(7 downto 0);
  signal tx_start_r  : std_logic := '0';
  signal tx_data_r   : std_logic_vector(7 downto 0) := (others => '0');
  signal tx_busy_s   : std_logic;

  -- 16-byte ASCII packet streamer: "X:0,1|Y:1|C:089\n"
  type t_pkt_state is (S_PKT_IDLE, S_PKT_LOAD, S_PKT_WAIT_BUSY, S_PKT_WAIT_DONE);
  signal pkt_state_r : t_pkt_state := S_PKT_IDLE;
  signal pkt_idx_r   : natural range 0 to 15 := 0;
  type t_msg_buf is array (0 to 15) of std_logic_vector(7 downto 0);
  signal pkt_buf_r   : t_msg_buf := (others => x"20");

  -- 7-Segment multiplexed scanner
  signal scan_cnt_r  : unsigned(15 downto 0) := (others => '0');
  signal scan_dig_s  : unsigned(1 downto 0);

  function bit_to_ascii(b : std_logic) return std_logic_vector is
  begin
    if b = '1' then
      return x"31"; -- '1'
    else
      return x"30"; -- '0'
    end if;
  end function bit_to_ascii;

  function digit_to_ascii(d : natural) return std_logic_vector is
  begin
    return std_logic_vector(to_unsigned(48 + (d mod 10), 8));
  end function digit_to_ascii;

  -- Active-low 7-segment pattern (dp,g,f,e,d,c,b,a)
  function char_to_seg_n(ch : std_logic_vector(1 downto 0)) return std_logic_vector is
  begin
    case ch is
      when "00"   => return "11000000"; -- '0'
      when "01"   => return "11111001"; -- '1'
      when others => return "10111111"; -- '-'
    end case;
  end function char_to_seg_n;

begin

  ------------------------------------------------------------------------------
  -- 1. Reset Synchronizer
  ------------------------------------------------------------------------------
  process (clk_50m_i, rst_btn_n_i)
  begin
    if rst_btn_n_i = '0' then
      rst_ff1_r    <= '0';
      rst_sync_n_r <= '0';
    elsif rising_edge(clk_50m_i) then
      rst_ff1_r    <= '1';
      rst_sync_n_r <= rst_ff1_r;
    end if;
  end process;

  ------------------------------------------------------------------------------
  -- 2. Unmodified SA-NPU-1 Top-Level Core (IC-12 Compliant)
  ------------------------------------------------------------------------------
  u_npu_core : entity work.sa_top
    generic map (
      G_DATA_W         => 8,
      G_ACC_W          => 32,
      G_BIAS_W         => 32,
      G_IN_N           => 2,
      G_HID_N          => 4,
      G_OUT_N          => 1,
      G_LED_ACTIVE_LOW => false
    )
    port map (
      clk_i   => clk_50m_i,
      rst_n_i => rst_btn_n_i,
      x0_i    => reg_x0_r,
      x1_i    => reg_x1_r,
      start_i => core_start_r,
      class_o => core_class_s,
      busy_o  => core_busy_s,
      done_o  => core_done_s
    );

  ------------------------------------------------------------------------------
  -- 3. UART RX & TX (115200 8N1 via CH340 USB-Serial)
  ------------------------------------------------------------------------------
  u_uart_rx : entity work.sa_uart_rx
    generic map (
      G_CLK_HZ  => G_CLK_HZ,
      G_BAUD_HZ => G_BAUD_HZ
    )
    port map (
      clk_i     => clk_50m_i,
      rst_n_i   => rst_sync_n_r,
      rx_pin_i  => uart_rx_i,
      rx_vld_o  => rx_vld_s,
      rx_data_o => rx_data_s
    );

  u_uart_tx : entity work.sa_uart_tx
    generic map (
      G_CLK_HZ  => G_CLK_HZ,
      G_BAUD_HZ => G_BAUD_HZ
    )
    port map (
      clk_i      => clk_50m_i,
      rst_n_i    => rst_sync_n_r,
      tx_start_i => tx_start_r,
      tx_data_i  => tx_data_r,
      tx_busy_o  => tx_busy_s,
      tx_pin_o   => uart_tx_o
    );

  ------------------------------------------------------------------------------
  -- 4. Pushbutton Synchronizers & 10 ms Debouncers (KEY1..KEY4, active-low)
  ------------------------------------------------------------------------------
  process (clk_50m_i)
  begin
    if rising_edge(clk_50m_i) then
      if rst_sync_n_r = '0' then
        key_ff1_r   <= (others => '1');
        key_ff2_r   <= (others => '1');
        key_clean_r <= (others => '1');
        key_prev_r  <= (others => '1');
        db_cnt_r    <= (others => 0);
      else
        key_ff1_r  <= key_n_i;
        key_ff2_r  <= key_ff1_r;
        key_prev_r <= key_clean_r;
        for i in 1 to 4 loop
          if key_ff2_r(i) = key_clean_r(i) then
            db_cnt_r(i) <= 0;
          elsif db_cnt_r(i) = G_DEBOUNCE_CLKS - 1 then
            key_clean_r(i) <= key_ff2_r(i);
            db_cnt_r(i)    <= 0;
          else
            db_cnt_r(i) <= db_cnt_r(i) + 1;
          end if;
        end loop;
      end if;
    end if;
  end process;

  gen_key_edges : for i in 1 to 4 generate
    -- Falling edge of active-low button = single clean press event
    key_press_s(i) <= (not key_clean_r(i)) and key_prev_r(i);
  end generate gen_key_edges;

  ------------------------------------------------------------------------------
  -- 5. Input Command Controller (Buttons + PC UART) & Cycle Latency Timer
  ------------------------------------------------------------------------------
  process (clk_50m_i)
  begin
    if rising_edge(clk_50m_i) then
      if rst_sync_n_r = '0' then
        reg_x0_r      <= '0';
        reg_x1_r      <= '0';
        auto_idx_r    <= "00";
        trig_cnt_r    <= 0;
        core_start_r  <= '0';
        counting_r    <= '0';
        cyc_cnt_r     <= 0;
        last_cyc_r    <= 0;
        stretch_cnt_r <= 0;
        done_led_r    <= '0';
      else
        -- Trigger sequencer ensures x0/x1 settle for 4 clk before pulsing start_i
        if trig_cnt_r > 0 then
          if trig_cnt_r = 2 then
            core_start_r <= '1';
            counting_r   <= '1';
            cyc_cnt_r    <= 1;
          else
            core_start_r <= '0';
          end if;
          trig_cnt_r <= trig_cnt_r - 1;
        else
          core_start_r <= '0';
        end if;

        -- Cycle counter from start pulse until core_done_s
        if core_done_s = '1' then
          if counting_r = '1' then
            last_cyc_r <= cyc_cnt_r;
          end if;
          counting_r    <= '0';
          done_led_r    <= '1';
          stretch_cnt_r <= G_STRETCH_CLKS - 1;
        elsif counting_r = '1' then
          if cyc_cnt_r < 999 then
            cyc_cnt_r <= cyc_cnt_r + 1;
          end if;
        end if;

        -- Stretch LED4 flash for 200 ms so human eye sees inference completion
        if core_done_s = '0' then
          if stretch_cnt_r > 0 then
            stretch_cnt_r <= stretch_cnt_r - 1;
          else
            done_led_r <= '0';
          end if;
        end if;

        -- Accept new commands when NPU is idle
        if core_busy_s = '0' and trig_cnt_r = 0 then
          if rx_vld_s = '1' then
            case rx_data_s is
              when x"30" => -- '0' -> (0,0) + Run
                reg_x0_r   <= '0';
                reg_x1_r   <= '0';
                trig_cnt_r <= 6;
              when x"31" => -- '1' -> (0,1) + Run
                reg_x0_r   <= '0';
                reg_x1_r   <= '1';
                trig_cnt_r <= 6;
              when x"32" => -- '2' -> (1,0) + Run
                reg_x0_r   <= '1';
                reg_x1_r   <= '0';
                trig_cnt_r <= 6;
              when x"33" => -- '3' -> (1,1) + Run
                reg_x0_r   <= '1';
                reg_x1_r   <= '1';
                trig_cnt_r <= 6;
              when x"53" | x"73" => -- 'S' / 's' -> Run current
                trig_cnt_r <= 6;
              when others =>
                null;
            end case;
          elsif key_press_s(1) = '1' then
            reg_x0_r <= not reg_x0_r;
          elsif key_press_s(2) = '1' then
            reg_x1_r <= not reg_x1_r;
          elsif key_press_s(3) = '1' then
            trig_cnt_r <= 6;
          elsif key_press_s(4) = '1' then
            reg_x0_r   <= auto_idx_r(1);
            reg_x1_r   <= auto_idx_r(0);
            auto_idx_r <= auto_idx_r + 1;
            trig_cnt_r <= 6;
          end if;
        end if;
      end if;
    end if;
  end process;

  ------------------------------------------------------------------------------
  -- 6. Telemetry Packet Formatter & UART Streamer ("X:a,b|Y:c|C:ddd\n")
  ------------------------------------------------------------------------------
  process (clk_50m_i)
    variable v_cyc  : natural;
    variable v_d100 : natural;
    variable v_d10  : natural;
    variable v_d1   : natural;
  begin
    if rising_edge(clk_50m_i) then
      if rst_sync_n_r = '0' then
        pkt_state_r <= S_PKT_IDLE;
        pkt_idx_r   <= 0;
        tx_start_r  <= '0';
        tx_data_r   <= (others => '0');
      else
        tx_start_r <= '0';

        case pkt_state_r is
          when S_PKT_IDLE =>
            if core_done_s = '1' then
              if counting_r = '1' then
                v_cyc := cyc_cnt_r;
              else
                v_cyc := last_cyc_r;
              end if;
              v_d100 := (v_cyc / 100) mod 10;
              v_d10  := (v_cyc / 10) mod 10;
              v_d1   := v_cyc mod 10;

              pkt_buf_r(0)  <= x"58";                     -- 'X'
              pkt_buf_r(1)  <= x"3A";                     -- ':'
              pkt_buf_r(2)  <= bit_to_ascii(reg_x0_r);    -- x0 ('0'/'1')
              pkt_buf_r(3)  <= x"2C";                     -- ','
              pkt_buf_r(4)  <= bit_to_ascii(reg_x1_r);    -- x1 ('0'/'1')
              pkt_buf_r(5)  <= x"7C";                     -- '|'
              pkt_buf_r(6)  <= x"59";                     -- 'Y'
              pkt_buf_r(7)  <= x"3A";                     -- ':'
              pkt_buf_r(8)  <= bit_to_ascii(core_class_s);-- class ('0'/'1')
              pkt_buf_r(9)  <= x"7C";                     -- '|'
              pkt_buf_r(10) <= x"43";                     -- 'C'
              pkt_buf_r(11) <= x"3A";                     -- ':'
              pkt_buf_r(12) <= digit_to_ascii(v_d100);
              pkt_buf_r(13) <= digit_to_ascii(v_d10);
              pkt_buf_r(14) <= digit_to_ascii(v_d1);
              pkt_buf_r(15) <= x"0A";                     -- '\n'

              pkt_idx_r   <= 0;
              pkt_state_r <= S_PKT_LOAD;
            end if;

          when S_PKT_LOAD =>
            if tx_busy_s = '0' then
              tx_data_r   <= pkt_buf_r(pkt_idx_r);
              tx_start_r  <= '1';
              pkt_state_r <= S_PKT_WAIT_BUSY;
            end if;

          when S_PKT_WAIT_BUSY =>
            if tx_busy_s = '1' then
              pkt_state_r <= S_PKT_WAIT_DONE;
            end if;

          when S_PKT_WAIT_DONE =>
            if tx_busy_s = '0' then
              if pkt_idx_r = 15 then
                pkt_state_r <= S_PKT_IDLE;
              else
                pkt_idx_r   <= pkt_idx_r + 1;
                pkt_state_r <= S_PKT_LOAD;
              end if;
            end if;
        end case;
      end if;
    end if;
  end process;

  ------------------------------------------------------------------------------
  -- 7. Onboard Active-Low LEDs & 4-Digit 7-Segment Display
  ------------------------------------------------------------------------------
  led_n_o(1) <= not reg_x0_r;     -- PIN_87: Input x0
  led_n_o(2) <= not reg_x1_r;     -- PIN_86: Input x1
  led_n_o(3) <= not core_class_s; -- PIN_85: XOR NPU Prediction Class
  led_n_o(4) <= not (done_led_r or core_busy_s); -- PIN_84: Inference Flash

  process (clk_50m_i)
  begin
    if rising_edge(clk_50m_i) then
      if rst_sync_n_r = '0' then
        scan_cnt_r <= (others => '0');
      else
        scan_cnt_r <= scan_cnt_r + 1;
      end if;
    end if;
  end process;

  scan_dig_s <= scan_cnt_r(15 downto 14);

  process (scan_dig_s, reg_x0_r, reg_x1_r, core_class_s)
  begin
    seg_dig_n_o <= "1111";
    case scan_dig_s is
      when "00" => -- DIG1 (leftmost, seg_dig_n_o(0) = PIN_133 = '0') -> x0
        seg_dig_n_o <= "1110";
        seg_n_o     <= char_to_seg_n('0' & reg_x0_r);
      when "01" => -- DIG2 (seg_dig_n_o(1) = PIN_135 = '0') -> x1
        seg_dig_n_o <= "1101";
        seg_n_o     <= char_to_seg_n('0' & reg_x1_r);
      when "10" => -- DIG3 (seg_dig_n_o(2) = PIN_136 = '0') -> '-'
        seg_dig_n_o <= "1011";
        seg_n_o     <= char_to_seg_n("10"); -- '-'
      when others => -- DIG4 (rightmost, seg_dig_n_o(3) = PIN_137 = '0') -> Class
        seg_dig_n_o <= "0111";
        seg_n_o     <= char_to_seg_n('0' & core_class_s);
    end case;
  end process;

end architecture rtl;
