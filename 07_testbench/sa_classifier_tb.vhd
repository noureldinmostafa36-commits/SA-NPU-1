--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_classifier_tb
-- Task    : OUT-SB06
-- Author  : Ahmed Ramadan (AR)
-- Version : v01
-- Date    : 2026-12-09
-- Purpose : Self-checking testbench for M-10 sa_classifier verifying all 4
--           Golden Model XOR raw outputs (-5961, +4074, +6407, -6340),
--           exact threshold boundary, output stability, and synchronous reset.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.sa_params_pkg.all;

entity sa_classifier_tb is
end entity sa_classifier_tb;

architecture tb of sa_classifier_tb is
  constant C_CLK_PERIOD : time := 20 ns;
  signal clk_s       : std_logic := '0';
  signal rst_n_s     : std_logic := '0';
  signal cls_start_s : std_logic := '0';
  signal raw_s       : signed(31 downto 0) := (others => '0');
  signal class_s     : std_logic;
  signal cls_vld_s   : std_logic;
  signal stop_sim    : boolean := false;
begin
  clk_s <= not clk_s after C_CLK_PERIOD / 2 when not stop_sim else '0';

  dut : entity work.sa_classifier
    port map (
      clk_i       => clk_s,
      rst_n_i     => rst_n_s,
      cls_start_i => cls_start_s,
      raw_i       => raw_s,
      class_o     => class_s,
      cls_vld_o   => cls_vld_s
    );

  stim : process
    procedure verify_cls(constant val : in integer; constant exp_cls : in std_logic; constant msg : in string) is
    begin
      raw_s       <= to_signed(val, 32);
      cls_start_s <= '1';
      wait until rising_edge(clk_s);
      cls_start_s <= '0';
      wait for 1 ns;
      assert cls_vld_s = '1' and class_s = exp_cls
        report "FAIL [" & msg & "] expected class=" & std_logic'image(exp_cls)
        severity failure;

      -- TC-CLS-04: cls_start_i=0 holds class_o even if raw_i toggles
      raw_s <= to_signed(-val, 32);
      wait until rising_edge(clk_s);
      wait for 1 ns;
      assert cls_vld_s = '0' and class_s = exp_cls
        report "TC-CLS-04 FAIL [" & msg & "]: class_o changed while cls_start_i=0"
        severity failure;
    end procedure verify_cls;
  begin
    -- TC-CLS-03: Reset
    rst_n_s <= '0';
    wait for 2 * C_CLK_PERIOD;
    wait for 1 ns;
    assert class_s = '0' and cls_vld_s = '0' report "TC-CLS-03 FAIL" severity failure;
    rst_n_s <= '1';
    wait until rising_edge(clk_s);

    -- TC-CLS-01: All 4 Golden Model XOR raw INT32 outputs
    verify_cls(-5961, '0', "XOR (0,0) raw=-5961 -> 0");
    verify_cls(4074,  '1', "XOR (0,1) raw=+4074 -> 1");
    verify_cls(6407,  '1', "XOR (1,0) raw=+6407 -> 1");
    verify_cls(-6340, '0', "XOR (1,1) raw=-6340 -> 0");

    -- TC-CLS-02: Threshold boundary (raw = C_THRESHOLD = 0 -> '0', raw = 1 -> '1')
    verify_cls(to_integer(C_THRESHOLD),     '0', "Boundary raw == C_THRESHOLD");
    verify_cls(to_integer(C_THRESHOLD) + 1, '1', "Boundary raw == C_THRESHOLD + 1");

    -- Mid-run Reset
    rst_n_s <= '0';
    wait until rising_edge(clk_s);
    wait for 1 ns;
    assert class_s = '0' and cls_vld_s = '0' report "Mid-run reset FAIL" severity failure;

    report "SA_CLASSIFIER_TB: PASS" severity note;
    stop_sim <= true;
    wait;
  end process;
end architecture tb;
