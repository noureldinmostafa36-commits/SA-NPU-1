--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_input_if_tb
-- Task    : INPUT-SB05
-- Author  : Nour Eldin (NA)
-- Version : v01
-- Date    : 2026-11-25
-- Purpose : Self-checking testbench for M-01 sa_input_if per IC-01 v0.3.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.sa_params_pkg.all;

entity sa_input_if_tb is
end entity sa_input_if_tb;

architecture tb of sa_input_if_tb is
  constant C_CLK_PERIOD : time := 20 ns;
  signal clk_s       : std_logic := '0';
  signal rst_n_s     : std_logic := '0';
  signal x0_s        : std_logic := '0';
  signal x1_s        : std_logic := '0';
  signal start_s     : std_logic := '0';
  signal busy_s      : std_logic := '0';
  signal in_vld_s    : std_logic;
  signal x0_out_s    : signed(7 downto 0);
  signal x1_out_s    : signed(7 downto 0);
  signal start_out_s : std_logic;
  signal start_err_s : std_logic;
  signal stop_sim    : boolean := false;
begin
  clk_s <= not clk_s after C_CLK_PERIOD / 2 when not stop_sim else '0';

  dut : entity work.sa_input_if
    generic map (G_DEBOUNCE_EN => false)
    port map (
      clk_i       => clk_s,
      rst_n_i     => rst_n_s,
      x0_i        => x0_s,
      x1_i        => x1_s,
      start_i     => start_s,
      busy_i      => busy_s,
      in_vld_o    => in_vld_s,
      x0_o        => x0_out_s,
      x1_o        => x1_out_s,
      start_o     => start_out_s,
      start_err_o => start_err_s
    );

  stim : process
    type t_pair is array (0 to 1) of std_logic;
    type t_pairs is array (0 to 3) of t_pair;
    constant C_CASES : t_pairs := (('0','0'), ('0','1'), ('1','0'), ('1','1'));
    variable exp_x0, exp_x1 : signed(7 downto 0);
  begin
    -- TC-INP-03: Reset check
    rst_n_s <= '0';
    wait for 3 * C_CLK_PERIOD;
    assert start_out_s = '0' and in_vld_s = '0' and start_err_s = '0'
      report "TC-INP-03 FAIL: Outputs not cleared on reset" severity failure;
    rst_n_s <= '1';
    wait until rising_edge(clk_s);

    -- TC-INP-01: All 4 XOR input pairs + exact 3-clk start_o & 4-clk in_vld_o latency
    for i in 0 to 3 loop
      x0_s <= C_CASES(i)(0);
      x1_s <= C_CASES(i)(1);
      wait for 3 * C_CLK_PERIOD;
      start_s <= '1';
      wait until rising_edge(clk_s);
      wait until rising_edge(clk_s);
      wait until rising_edge(clk_s);
      wait for 1 ns;
      assert start_out_s = '1'
        report "TC-INP-01 FAIL: start_o did not pulse at 3rd clk" severity failure;

      wait until rising_edge(clk_s);
      wait for 1 ns;
      assert start_out_s = '0' and in_vld_s = '1'
        report "TC-INP-01 FAIL: in_vld_o did not pulse 1 clk after capture" severity failure;

      exp_x0 := C_X_HIGH when C_CASES(i)(0) = '1' else C_X_LOW;
      exp_x1 := C_X_HIGH when C_CASES(i)(1) = '1' else C_X_LOW;
      assert x0_out_s = exp_x0 and x1_out_s = exp_x1
        report "TC-INP-01 FAIL: Mapped INT8 mismatch" severity failure;

      start_s <= '0';
      wait for 2 * C_CLK_PERIOD;
    end loop;

    -- TC-INP-02: Long 50-clk start_i gives single pulse
    start_s <= '1';
    wait for 3 * C_CLK_PERIOD;
    wait for 1 ns;
    assert start_out_s = '1' report "TC-INP-02 FAIL: Missing pulse" severity failure;
    for k in 1 to 50 loop
      wait until rising_edge(clk_s);
      wait for 1 ns;
      assert start_out_s = '0' report "TC-INP-02 FAIL: Multiple pulses on long start" severity failure;
    end loop;
    start_s <= '0';
    wait for 2 * C_CLK_PERIOD;

    -- TC-INP-04: Start while busy raises start_err_o and suppresses start_o
    busy_s  <= '1';
    start_s <= '1';
    wait for 3 * C_CLK_PERIOD;
    wait for 1 ns;
    assert start_out_s = '0' and start_err_s = '1'
      report "TC-INP-04 FAIL: start_err_o not asserted while busy" severity failure;
    start_s <= '0';
    busy_s  <= '0';
    wait for 2 * C_CLK_PERIOD;

    report "SA_INPUT_IF_TB: PASS" severity note;
    stop_sim <= true;
    wait;
  end process;
end architecture tb;
