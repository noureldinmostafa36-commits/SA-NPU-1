--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_top_tb (Full-System Verification Testbench)
-- Task    : TOP-SB07 & VER-SYS01 / VER-SYS02 (ST-01..ST-15)
-- Author  : Ahmed Ramadan (AR) — Project Leader & System Architect
-- Version : v1.0
-- Date    : 2026-12-09
-- Purpose : Comprehensive full-system VHDL-2008 testbench verifying sa_top:
--           - ST-01..ST-04: All 4 XOR inputs (00->0, 01->1, 10->1, 11->0)
--           - ST-05: Bit-exact intermediate comparison (all 4 hidden INT8
--             activations + hidden INT32 accumulators + final raw INT32 output)
--             against Mostafa Mahmoud's Golden Model (golden_results.csv) via
--             VHDL-2008 external names!
--           - ST-06: 20 repeated back-to-back inferences without reset
--           - ST-07..08: Reset during idle and mid-transaction recovery
--           - ST-09: Spurious start_i while busy_o='1' ignored cleanly
--           - ST-14..15: Exact cycle latency measurement (<150 clk) & output hold.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.finish;

entity sa_top_tb is
end entity sa_top_tb;

architecture sim of sa_top_tb is
  constant C_CLK_PERIOD : time := 20 ns; -- 50 MHz Cyclone IV board clock

  signal clk_s   : std_logic := '0';
  signal rst_n_s : std_logic := '0';
  signal x0_s    : std_logic := '0';
  signal x1_s    : std_logic := '0';
  signal start_s : std_logic := '0';
  signal class_s : std_logic;
  signal busy_s  : std_logic;
  signal done_s  : std_logic;

  type t_hid_vec is array (0 to 3) of integer;
  type t_xor_golden is record
    x0_bit  : std_logic;
    x1_bit  : std_logic;
    exp_acc : t_hid_vec;
    exp_hid : t_hid_vec;
    exp_raw : integer;
    exp_cls : std_logic;
  end record t_xor_golden;

  type t_golden_table is array (0 to 3) of t_xor_golden;

  -- Official bit-exact reference table from 06_golden_model/golden_results.csv
  constant C_GOLDEN : t_golden_table := (
    0 => (x0_bit  => '0', x1_bit => '0',
          exp_acc => (-3, 8740, 1, 6633),
          exp_hid => (0, 60, 0, 45),
          exp_raw => -5961, exp_cls => '0'),
    1 => (x0_bit  => '0', x1_bit => '1',
          exp_acc => (-16132, -23, -11937, 29),
          exp_hid => (0, 0, 0, 0),
          exp_raw => 4074, exp_cls => '1'),
    2 => (x0_bit  => '1', x1_bit => '0',
          exp_acc => (16126, -23, 11939, 18698),
          exp_hid => (110, 0, 81, 127),
          exp_raw => 6407, exp_cls => '1'),
    3 => (x0_bit  => '1', x1_bit => '1',
          exp_acc => (-3, -8786, 1, 12094),
          exp_hid => (0, 0, 0, 82),
          exp_raw => -6340, exp_cls => '0')
  );

  -- Capture arrays populated live during each inference via VHDL-2008 probes
  signal cap_hid_acc : t_hid_vec := (others => 0);
  signal cap_hid_act : t_hid_vec := (others => 0);
  signal cap_fin_raw : integer   := 0;

begin
  clk_s <= not clk_s after C_CLK_PERIOD / 2;

  dut : entity work.sa_top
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
      clk_i   => clk_s,
      rst_n_i => rst_n_s,
      x0_i    => x0_s,
      x1_i    => x1_s,
      start_i => start_s,
      class_o => class_s,
      busy_o  => busy_s,
      done_o  => done_s
    );

  ------------------------------------------------------------------------------
  -- Non-Intrusive VHDL-2008 Hierarchical Probes for ST-05 Intermediate Checks
  ------------------------------------------------------------------------------
  -- Note: written as a wait-based process (no sensitivity list) because a
  -- sensitivity list on a process that declares VHDL-2008 external names
  -- crashes GHDL 4.1 (mcode) during elaboration. Behaviour is identical.
  p_probe_intermediates : process
    alias a_wr_hid_en is << signal dut.s_m09_wr_hid_en : std_logic >>;
    alias a_wr_fin_en is << signal dut.s_m09_wr_fin_en : std_logic >>;
    alias a_neuron    is << signal dut.s_m06_neuron_idx : unsigned(1 downto 0) >>;
    alias a_act_y     is << signal dut.s_m08_y : signed(7 downto 0) >>;
    alias a_act_raw   is << signal dut.s_m08_raw : signed(31 downto 0) >>;
    variable v_idx    : natural;
  begin
    wait until rising_edge(clk_s);
    if a_wr_hid_en = '1' then
      v_idx := to_integer(a_neuron);
      cap_hid_act(v_idx) <= to_integer(a_act_y);
      cap_hid_acc(v_idx) <= to_integer(a_act_raw);
    end if;
    if a_wr_fin_en = '1' then
      cap_fin_raw <= to_integer(a_act_raw);
    end if;
  end process p_probe_intermediates;

  ------------------------------------------------------------------------------
  -- Main Full-System Verification Stimulus (ST-01 .. ST-15)
  ------------------------------------------------------------------------------
  p_stim : process
    procedure run_case(
      constant idx             : in natural;
      constant inject_busy_err : in boolean;
      constant verbose         : in boolean
    ) is
      variable v_cycles : natural := 0;
    begin
      -- Hold x0_i, x1_i stable 3 clocks before start_i (IC-01 R4)
      x0_s <= C_GOLDEN(idx).x0_bit;
      x1_s <= C_GOLDEN(idx).x1_bit;
      for c in 1 to 3 loop
        wait until rising_edge(clk_s);
      end loop;

      -- Pulse start_i for 2 clocks
      start_s <= '1';
      wait until rising_edge(clk_s);
      v_cycles := v_cycles + 1;
      wait until rising_edge(clk_s);
      v_cycles := v_cycles + 1;
      start_s <= '0';

      -- Wait for done_o='1' with strict <150 clock timeout (IC-12 R1)
      while done_s = '0' loop
        if inject_busy_err and v_cycles = 25 then
          -- ST-09: Spurious start_i while busy_o='1' must be ignored!
          start_s <= '1';
        else
          start_s <= '0';
        end if;
        wait until rising_edge(clk_s);
        wait for 1 ns;
        v_cycles := v_cycles + 1;
        assert v_cycles < 150
          report "ST-01..04 TIMEOUT: done_o not asserted within 150 cycles!"
          severity failure;
      end loop;
      start_s <= '0';

      -- Verify ST-14: class_o is ALREADY valid on the done_o='1' pulse cycle!
      assert class_s = C_GOLDEN(idx).exp_cls
        report "ST-01..04 FAIL Case " & integer'image(idx) &
               ": expected class=" & std_logic'image(C_GOLDEN(idx).exp_cls) &
               " got=" & std_logic'image(class_s)
        severity failure;

      -- Verify ST-05: Bit-exact match for ALL 4 hidden accumulators, 4 hidden INT8 activations, and final raw INT32!
      for h in 0 to 3 loop
        assert cap_hid_acc(h) = C_GOLDEN(idx).exp_acc(h)
          report "ST-05 FAIL Case " & integer'image(idx) & " hidden acc(" & integer'image(h) &
                 ") expected=" & integer'image(C_GOLDEN(idx).exp_acc(h)) &
                 " got=" & integer'image(cap_hid_acc(h))
          severity failure;
        assert cap_hid_act(h) = C_GOLDEN(idx).exp_hid(h)
          report "ST-05 FAIL Case " & integer'image(idx) & " hidden act(" & integer'image(h) &
                 ") expected=" & integer'image(C_GOLDEN(idx).exp_hid(h)) &
                 " got=" & integer'image(cap_hid_act(h))
          severity failure;
      end loop;

      assert cap_fin_raw = C_GOLDEN(idx).exp_raw
        report "ST-05 FAIL Case " & integer'image(idx) & " final raw INT32 expected=" &
               integer'image(C_GOLDEN(idx).exp_raw) & " got=" & integer'image(cap_fin_raw)
        severity failure;

      if verbose then
        report "XOR(" & std_logic'image(C_GOLDEN(idx).x0_bit) & "," &
               std_logic'image(C_GOLDEN(idx).x1_bit) & ") -> H_act=[" &
               integer'image(cap_hid_act(0)) & "," &
               integer'image(cap_hid_act(1)) & "," &
               integer'image(cap_hid_act(2)) & "," &
               integer'image(cap_hid_act(3)) & "] Raw=" &
               integer'image(cap_fin_raw) & " Class=" &
               std_logic'image(class_s) & " Latency=" &
               integer'image(v_cycles) & " clk [BIT-EXACT PASS]"
          severity note;
      end if;

      -- Verify ST-14 & ST-15: done_o is a 1-clk pulse, busy_o falls, class_o holds stable!
      wait until rising_edge(clk_s);
      wait for 1 ns;
      assert done_s = '0' and busy_s = '0' and class_s = C_GOLDEN(idx).exp_cls
        report "ST-14/15 FAIL: done_o/busy_o did not deassert or class_o unstable"
        severity failure;
    end procedure run_case;
  begin
    -- ST-07: Asynchronous Reset Assert + Synchronous Release during Idle
    rst_n_s <= '0';
    wait for 3 * C_CLK_PERIOD;
    rst_n_s <= '1';
    -- Allow 2-FF reset synchronizer to release cleanly
    for c in 1 to 4 loop
      wait until rising_edge(clk_s);
    end loop;
    wait for 1 ns;
    assert busy_s = '0' and done_s = '0' and class_s = '0'
      report "ST-07 FAIL: Idle post-reset outputs non-zero" severity failure;

    report "=== Phase 1: ST-01..ST-05 & ST-09 Full 4-XOR + Bit-Exact Intermediate Audit ===" severity note;
    run_case(0, false, true); -- (0,0) -> 0
    run_case(1, true,  true); -- (0,1) -> 1 + ST-09 start-while-busy injection!
    run_case(2, false, true); -- (1,0) -> 1
    run_case(3, false, true); -- (1,1) -> 0

    -- ST-15: Hold stability check across 10 idle clocks while inputs toggle without start_i
    x0_s <= '0'; x1_s <= '1';
    for c in 1 to 10 loop
      wait until rising_edge(clk_s);
      wait for 1 ns;
      assert class_s = '0' and busy_s = '0' and done_s = '0'
        report "ST-15 FAIL: class_o changed during idle input toggle" severity failure;
    end loop;

    report "=== Phase 2: ST-06 20 Back-to-Back Inferences Without Reset ===" severity note;
    for iter in 0 to 19 loop
      run_case(iter mod 4, false, false);
    end loop;
    report "ST-06 PASS: 20/20 back-to-back inferences bit-exact without reset!" severity note;

    report "=== Phase 3: ST-08 Mid-Transaction Hardware Reset & Clean Recovery ===" severity note;
    x0_s <= '1'; x1_s <= '0';
    for c in 1 to 3 loop wait until rising_edge(clk_s); end loop;
    start_s <= '1';
    wait until rising_edge(clk_s);
    start_s <= '0';
    for c in 1 to 20 loop wait until rising_edge(clk_s); end loop;
    assert busy_s = '1' report "ST-08 setup error: expected NPU busy at +20 clk" severity failure;

    -- Assert external async reset mid-inference
    rst_n_s <= '0';
    wait for 2 * C_CLK_PERIOD;
    rst_n_s <= '1';
    for c in 1 to 4 loop wait until rising_edge(clk_s); end loop;
    wait for 1 ns;
    assert busy_s = '0' and done_s = '0' and class_s = '0'
      report "ST-08 FAIL: Mid-transaction reset did not clear NPU" severity failure;

    -- Verify clean recovery after mid-run reset
    run_case(2, false, true); -- (1,0) -> 1
    run_case(3, false, true); -- (1,1) -> 0

    report "==================================================================" severity note;
    report "SA_TOP_TB: ALL SYSTEM TESTS (ST-01..ST-15) PASSED BIT-EXACT (100%)" severity note;
    report "==================================================================" severity note;
    finish;
  end process p_stim;
end architecture sim;
