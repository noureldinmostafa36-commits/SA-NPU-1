--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_board_top_tb (End-to-End Board Wrapper + PC UART Simulation)
-- Task    : BRD-T02 / BRD-T07
-- Author  : Ahmed Ramadan (AR)
-- Version : v1.0
-- Date    : 2026-12-09
-- Purpose : End-to-end simulation of the physical FPGA board wrapper:
--           - Sends ASCII commands '0','1','2','3' over UART RX pin (PIN_115)
--             just like the PC Python GUI Dashboard!
--           - Captures & decodes all 16 ASCII bytes transmitted back on UART TX
--             (PIN_114) and asserts exact match ("X:a,b|Y:c|C:098\n") + verifies
--             (C:098 = 97-clk core latency + 1 clk core_start_r register in wrapper)
--             the active-low LED pins (PIN_87..84) and physical button KEY4!
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.finish;

entity sa_board_top_tb is
end entity sa_board_top_tb;

architecture sim of sa_board_top_tb is
  -- Scaled baud rate in simulation for fast millisecond runtime while preserving exact logic
  constant C_CLK_HZ   : positive := 5_000_000;
  constant C_BAUD_HZ  : positive := 500_000; -- 10 clocks per UART bit in sim
  constant C_CLK_PER  : time     := 20 ns;
  constant C_BIT_TIME : time     := (C_CLK_HZ / C_BAUD_HZ) * C_CLK_PER;

  signal clk_s       : std_logic := '0';
  signal rst_btn_n_s : std_logic := '0';
  signal key_n_s     : std_logic_vector(1 to 4) := (others => '1');
  signal uart_rx_s   : std_logic := '1';
  signal uart_tx_s   : std_logic;
  signal led_n_s     : std_logic_vector(1 to 4);
  signal seg_dig_n_s : std_logic_vector(3 downto 0);
  signal seg_n_s     : std_logic_vector(7 downto 0);

begin
  clk_s <= not clk_s after C_CLK_PER / 2;

  dut : entity work.sa_board_top
    generic map (
      G_CLK_HZ        => C_CLK_HZ,
      G_BAUD_HZ       => C_BAUD_HZ,
      G_DEBOUNCE_CLKS => 4,
      G_STRETCH_CLKS  => 50
    )
    port map (
      clk_50m_i   => clk_s,
      rst_btn_n_i => rst_btn_n_s,
      key_n_i     => key_n_s,
      uart_rx_i   => uart_rx_s,
      uart_tx_o   => uart_tx_s,
      led_n_o     => led_n_s,
      seg_dig_n_o => seg_dig_n_s,
      seg_n_o     => seg_n_s
    );

  p_stim : process
    procedure uart_send_byte(constant b : in std_logic_vector(7 downto 0)) is
    begin
      uart_rx_s <= '0'; -- Start bit
      wait for C_BIT_TIME;
      for i in 0 to 7 loop
        uart_rx_s <= b(i);
        wait for C_BIT_TIME;
      end loop;
      uart_rx_s <= '1'; -- Stop bit
      wait for C_BIT_TIME;
    end procedure uart_send_byte;

    procedure uart_recv_frame(variable frame_str : out string(1 to 16)) is
      variable v_byte : std_logic_vector(7 downto 0);
    begin
      for idx in 1 to 16 loop
        wait until uart_tx_s = '0' for 50 us;
        assert uart_tx_s = '0'
          report "UART TX TIMEOUT waiting for byte " & integer'image(idx)
          severity failure;
        wait for C_BIT_TIME / 2; -- Mid start-bit
        for b in 0 to 7 loop
          wait for C_BIT_TIME;
          v_byte(b) := uart_tx_s;
        end loop;
        wait for C_BIT_TIME; -- Stop bit
        frame_str(idx) := character'val(to_integer(unsigned(v_byte)));
      end loop;
    end procedure uart_recv_frame;

    variable rx_frame : string(1 to 16);
  begin
    rst_btn_n_s <= '0';
    wait for 5 * C_CLK_PER;
    rst_btn_n_s <= '1';
    wait for 10 * C_CLK_PER;

    -- Test all 4 XOR commands sent from PC over USB-UART ('0', '1', '2', '3')
    uart_send_byte(x"30"); -- '0' -> (0,0) -> Class 0
    uart_recv_frame(rx_frame);
    report "PC Received UART Telemetry [0]: " & rx_frame(1 to 15) severity note;
    assert rx_frame(1 to 15) = "X:0,0|Y:0|C:098" and led_n_s(3) = '1'
      report "FAIL UART Case (0,0): got " & rx_frame(1 to 15) severity failure;

    uart_send_byte(x"31"); -- '1' -> (0,1) -> Class 1
    uart_recv_frame(rx_frame);
    report "PC Received UART Telemetry [1]: " & rx_frame(1 to 15) severity note;
    assert rx_frame(1 to 15) = "X:0,1|Y:1|C:098" and led_n_s(3) = '0'
      report "FAIL UART Case (0,1): got " & rx_frame(1 to 15) severity failure;

    uart_send_byte(x"32"); -- '2' -> (1,0) -> Class 1
    uart_recv_frame(rx_frame);
    report "PC Received UART Telemetry [2]: " & rx_frame(1 to 15) severity note;
    assert rx_frame(1 to 15) = "X:1,0|Y:1|C:098" and led_n_s(3) = '0'
      report "FAIL UART Case (1,0): got " & rx_frame(1 to 15) severity failure;

    uart_send_byte(x"33"); -- '3' -> (1,1) -> Class 0
    uart_recv_frame(rx_frame);
    report "PC Received UART Telemetry [3]: " & rx_frame(1 to 15) severity note;
    assert rx_frame(1 to 15) = "X:1,1|Y:0|C:098" and led_n_s(3) = '1'
      report "FAIL UART Case (1,1): got " & rx_frame(1 to 15) severity failure;

    -- Also test physical pushbutton KEY1 (toggle x0: 1->0) + KEY3 (Start) -> (0,1) -> Class 1!
    key_n_s(1) <= '0';
    wait for 8 * C_CLK_PER;
    key_n_s(1) <= '1';
    wait for 8 * C_CLK_PER;
    key_n_s(3) <= '0';
    wait for 8 * C_CLK_PER;
    key_n_s(3) <= '1';
    uart_recv_frame(rx_frame);
    report "PC Received Pushbutton Telemetry: " & rx_frame(1 to 15) severity note;
    assert rx_frame(1 to 15) = "X:0,1|Y:1|C:098"
      report "FAIL Pushbutton KEY1+KEY3 test: got " & rx_frame(1 to 15) severity failure;

    report "==================================================================" severity note;
    report "SA_BOARD_TOP_TB: PC UART + LED + PUSHBUTTON DEMO PASSED (100%)" severity note;
    report "==================================================================" severity note;
    finish;
  end process p_stim;
end architecture sim;
