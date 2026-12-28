--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_output_if_tb
-- Task    : OUT-SB05
-- Author  : Nour Eldin (NA)
-- Version : v01
-- Date    : 2026-11-25
-- Purpose : Self-checking testbench for M-11 sa_output_if verifying both
--           active-high and active-low generics per IC-11 v0.3.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity sa_output_if_tb is
end entity sa_output_if_tb;

architecture tb of sa_output_if_tb is
  constant C_CLK_PERIOD : time := 20 ns;
  signal clk_s      : std_logic := '0';
  signal rst_n_s    : std_logic := '0';
  signal class_s    : std_logic := '0';
  signal cls_vld_s  : std_logic := '0';
  signal busy_s     : std_logic := '0';
  signal done_s     : std_logic := '0';
  signal hi_cls_s, hi_busy_s, hi_done_s : std_logic;
  signal lo_cls_s, lo_busy_s, lo_done_s : std_logic;
  signal stop_sim   : boolean := false;
begin
  clk_s <= not clk_s after C_CLK_PERIOD / 2 when not stop_sim else '0';

  dut_active_high : entity work.sa_output_if
    generic map (G_LED_ACTIVE_LOW => false)
    port map (
      clk_i       => clk_s,
      rst_n_i     => rst_n_s,
      class_i     => class_s,
      cls_vld_i   => cls_vld_s,
      busy_i      => busy_s,
      done_i      => done_s,
      led_class_o => hi_cls_s,
      led_busy_o  => hi_busy_s,
      led_done_o  => hi_done_s
    );

  dut_active_low : entity work.sa_output_if
    generic map (G_LED_ACTIVE_LOW => true)
    port map (
      clk_i       => clk_s,
      rst_n_i     => rst_n_s,
      class_i     => class_s,
      cls_vld_i   => cls_vld_s,
      busy_i      => busy_s,
      done_i      => done_s,
      led_class_o => lo_cls_s,
      led_busy_o  => lo_busy_s,
      led_done_o  => lo_done_s
    );

  stim : process
  begin
    -- TC-OUTIF-03: Reset
    rst_n_s <= '0';
    wait for 2 * C_CLK_PERIOD;
    wait for 1 ns;
    assert hi_cls_s = '0' and lo_cls_s = '1' report "TC-OUTIF-03 FAIL" severity failure;
    rst_n_s <= '1';
    wait until rising_edge(clk_s);

    -- TC-OUTIF-01 & 02: Class 1 with cls_vld_i = 1
    class_s   <= '1';
    cls_vld_s <= '1';
    busy_s    <= '1';
    wait until rising_edge(clk_s);
    cls_vld_s <= '0';
    wait for 1 ns;
    assert hi_cls_s = '1' and lo_cls_s = '0' and hi_busy_s = '1' and lo_busy_s = '0'
      report "TC-OUTIF-01/02 FAIL" severity failure;

    -- TC-OUTIF-04: Toggle class_i while cls_vld_i = 0 -> LEDs hold
    class_s <= '0';
    wait until rising_edge(clk_s);
    wait for 1 ns;
    assert hi_cls_s = '1' and lo_cls_s = '0'
      report "TC-OUTIF-04 FAIL: LED changed without cls_vld_i" severity failure;

    report "SA_OUTPUT_IF_TB: PASS" severity note;
    stop_sim <= true;
    wait;
  end process;
end architecture tb;
