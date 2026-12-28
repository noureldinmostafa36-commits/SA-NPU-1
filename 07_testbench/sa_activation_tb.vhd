--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_activation_tb
-- Task    : ACT-SB07 (IC-08 Verification vs Frozen Golden Model Vectors)
-- Author  : Nour Eldin (NA) | Golden Vector & Latency Fix: Ahmed Ramadan (AR)
-- Version : v02
-- Date    : 2026-12-09
-- Purpose : Self-checking testbench for M-08 sa_activation verifying exact
--           4-clk latency, round-half-up boundary, ReLU negative clamp,
--           [0,127] saturation, Layer 1 raw INT32 passthrough, reset, hold,
--           and bit-exact match against all real trained Golden Model vectors.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.sa_params_pkg.all;

entity sa_activation_tb is
end entity sa_activation_tb;

architecture tb of sa_activation_tb is
  constant C_CLK_PERIOD : time := 20 ns;
  signal clk_s     : std_logic := '0';
  signal rst_n_s   : std_logic := '0';
  signal in_vld_s  : std_logic := '0';
  signal acc_s     : signed(31 downto 0) := (others => '0');
  signal lyr_s     : std_logic := '0';
  signal y_s       : signed(7 downto 0);
  signal raw_s     : signed(31 downto 0);
  signal out_vld_s : std_logic;
  signal stop_sim  : boolean := false;
begin
  clk_s <= not clk_s after C_CLK_PERIOD / 2 when not stop_sim else '0';

  dut : entity work.sa_activation
    port map (
      clk_i       => clk_s,
      rst_n_i     => rst_n_s,
      in_vld_i    => in_vld_s,
      acc_i       => acc_s,
      layer_idx_i => lyr_s,
      y_o         => y_s,
      raw_o       => raw_s,
      out_vld_o   => out_vld_s
    );

  stim : process
    procedure verify_act(
      constant p_acc   : in integer;
      constant p_lyr   : in std_logic;
      constant exp_y   : in integer;
      constant exp_raw : in integer;
      constant msg     : in string
    ) is
    begin
      acc_s    <= to_signed(p_acc, 32);
      lyr_s    <= p_lyr;
      in_vld_s <= '1';
      wait until rising_edge(clk_s); -- Edge 0: input sampled
      in_vld_s <= '0';
      acc_s    <= to_signed(0, 32);

      for c in 1 to 3 loop
        wait until rising_edge(clk_s);
        wait for 1 ns;
        assert out_vld_s = '0'
          report "IC-08 R1 FAIL [" & msg & "]: out_vld_o asserted early at +" & integer'image(c) & " clk"
          severity failure;
      end loop;

      wait until rising_edge(clk_s); -- Edge 4: +4 clk exact latency
      wait for 1 ns;
      assert out_vld_s = '1'
        report "IC-08 R1 FAIL [" & msg & "]: out_vld_o missing at +4 clk"
        severity failure;
      assert to_integer(y_s) = exp_y
        report "FAIL [" & msg & "] y_o expected=" & integer'image(exp_y) &
               " got=" & integer'image(to_integer(y_s))
        severity failure;
      assert to_integer(raw_s) = exp_raw
        report "FAIL [" & msg & "] raw_o expected=" & integer'image(exp_raw) &
               " got=" & integer'image(to_integer(raw_s))
        severity failure;

      -- IC-08 R7: single-cycle pulse, outputs held stable afterwards
      wait until rising_edge(clk_s);
      wait for 1 ns;
      assert out_vld_s = '0' and to_integer(y_s) = exp_y and to_integer(raw_s) = exp_raw
        report "IC-08 R7 FAIL [" & msg & "]: pulse or output hold violated"
        severity failure;
    end procedure verify_act;
  begin
    rst_n_s <= '0';
    wait for 2 * C_CLK_PERIOD;
    rst_n_s <= '1';
    wait until rising_edge(clk_s);

    -- 1. TC-ACT-02: Rounding boundary around 0.5 with real C_M0=1872683578, C_SHIFT=7
    --    73 * M_real = 0.4973 -> 0 ; 74 * M_real = 0.5041 -> 1
    verify_act(73,    '0', 0,   73,    "TC-ACT-02 Below 0.5 rounds to 0");
    verify_act(74,    '0', 1,   74,    "TC-ACT-02 Above 0.5 rounds to 1");
    verify_act(-500,  '0', 0,   -500,  "TC-ACT-02 Negative ReLU clamp");
    verify_act(50000, '0', 127, 50000, "TC-ACT-02 Upper INT8 saturation");

    -- 2. TC-ACT-01: All Real Golden Model Hidden & Output Vectors (golden_results.csv)
    verify_act(-3,     '0', 0,   -3,     "Golden H0 (0,0)");
    verify_act(8740,   '0', 60,  8740,   "Golden H1 (0,0) -> 60");
    verify_act(1,      '0', 0,   1,      "Golden H2 (0,0) -> 0");
    verify_act(6633,   '0', 45,  6633,   "Golden H3 (0,0) -> 45");
    verify_act(16126,  '0', 110, 16126,  "Golden H0 (1,0) -> 110");
    verify_act(-23,    '0', 0,   -23,    "Golden H1 (1,0) -> 0");
    verify_act(11939,  '0', 81,  11939,  "Golden H2 (1,0) -> 81");
    verify_act(18698,  '0', 127, 18698,  "Golden H3 (1,0) -> 127");
    verify_act(12094,  '0', 82,  12094,  "Golden H3 (1,1) -> 82");

    -- Layer 1 raw INT32 passthrough for all 4 XOR cases
    verify_act(-5961, '1', 0, -5961, "Golden Out (0,0) raw=-5961");
    verify_act(4074,  '1', 0, 4074,  "Golden Out (0,1) raw=+4074");
    verify_act(6407,  '1', 0, 6407,  "Golden Out (1,0) raw=+6407");
    verify_act(-6340, '1', 0, -6340, "Golden Out (1,1) raw=-6340");

    -- 3. TC-ACT-04: Changing acc_i with in_vld_i='0' produces no valid pulse
    in_vld_s <= '0';
    for k in 1 to 6 loop
      acc_s <= to_signed(k * 1000, 32);
      wait until rising_edge(clk_s);
      wait for 1 ns;
      assert out_vld_s = '0' report "TC-ACT-04 FAIL: spurious out_vld_o" severity failure;
    end loop;

    -- 4. TC-ACT-03: Mid-pipeline synchronous reset clears pipeline
    acc_s    <= to_signed(16126, 32);
    lyr_s    <= '0';
    in_vld_s <= '1';
    wait until rising_edge(clk_s);
    in_vld_s <= '0';
    wait until rising_edge(clk_s);
    rst_n_s  <= '0';
    wait until rising_edge(clk_s);
    wait for 1 ns;
    assert out_vld_s = '0' and to_integer(y_s) = 0 and to_integer(raw_s) = 0
      report "TC-ACT-03 FAIL: Mid-pipeline reset did not clear outputs"
      severity failure;
    rst_n_s <= '1';
    for k in 1 to 5 loop
      wait until rising_edge(clk_s);
      wait for 1 ns;
      assert out_vld_s = '0' report "TC-ACT-03 FAIL: Pipeline leaked pulse after reset" severity failure;
    end loop;

    report "SA_ACTIVATION_TB: PASS" severity note;
    stop_sim <= true;
    wait;
  end process;
end architecture tb;
