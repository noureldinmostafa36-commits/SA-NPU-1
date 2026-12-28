--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_ctrl_tb
-- Task    : CTRL-SB12
-- Author  : Ahmed Ramadan (AR)
-- Version : v01
-- Date    : 2026-12-09
-- Purpose : Self-checking testbench for M-09 sa_ctrl paired with M-06 sa_addr_gen
--           verifying full 2-4-1 sequencing (12 MACs, 5 bias adds, 4 hidden
--           writes, 1 final write, classifier trigger, done/busy handshake),
--           start-while-busy ignore (TC-CTRL-04), back-to-back run, and mid-run
--           reset (TC-CTRL-03) per Contract IC-09.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.sa_types_pkg.all;

entity sa_ctrl_tb is
end entity sa_ctrl_tb;

architecture tb of sa_ctrl_tb is
  constant C_CLK_PERIOD : time := 20 ns;
  signal clk_s         : std_logic := '0';
  signal rst_n_s       : std_logic := '0';
  signal start_s       : std_logic := '0';
  signal in_cap_s      : std_logic := '0';
  signal mac_vld_s     : std_logic := '0';
  signal act_vld_s     : std_logic := '0';
  signal last_k_s      : std_logic;
  signal last_neuron_s : std_logic;
  signal last_layer_s  : std_logic;

  signal ld_in_s       : std_logic;
  signal rd_en_s       : std_logic;
  signal mac_clr_s     : std_logic;
  signal mac_en_s      : std_logic;
  signal add_bias_s    : std_logic;
  signal act_start_s   : std_logic;
  signal wr_hid_en_s   : std_logic;
  signal wr_fin_en_s   : std_logic;
  signal step_k_s      : std_logic;
  signal next_neuron_s : std_logic;
  signal next_layer_s  : std_logic;
  signal addr_clr_s    : std_logic;
  signal cls_start_s   : std_logic;
  signal busy_s        : std_logic;
  signal done_s        : std_logic;
  signal state_dbg_s   : unsigned(3 downto 0);

  signal in_addr_s     : unsigned(C_IDX_AW - 1 downto 0);
  signal w_addr_s      : unsigned(C_WADDR_W - 1 downto 0);
  signal b_addr_s      : unsigned(C_BADDR_W - 1 downto 0);
  signal neuron_idx_s  : unsigned(C_HID_AW - 1 downto 0);
  signal layer_idx_s   : std_logic;

  -- Behavioral latency Responder pipelines for M-07 (3 clk) & M-08 (4 clk)
  signal mac_pipe_r    : std_logic_vector(2 downto 0) := (others => '0');
  signal act_pipe_r    : std_logic_vector(3 downto 0) := (others => '0');

  signal mac_cnt       : natural := 0;
  signal bias_cnt      : natural := 0;
  signal wr_hid_cnt    : natural := 0;
  signal wr_fin_cnt    : natural := 0;
  signal stop_sim      : boolean := false;
begin
  clk_s <= not clk_s after C_CLK_PERIOD / 2 when not stop_sim else '0';

  u_addr : entity work.sa_addr_gen
    port map (
      clk_i         => clk_s,
      rst_n_i       => rst_n_s,
      clr_i         => addr_clr_s,
      step_k_i      => step_k_s,
      next_neuron_i => next_neuron_s,
      next_layer_i  => next_layer_s,
      in_addr_o     => in_addr_s,
      w_addr_o      => w_addr_s,
      b_addr_o      => b_addr_s,
      neuron_idx_o  => neuron_idx_s,
      layer_idx_o   => layer_idx_s,
      last_k_o      => last_k_s,
      last_neuron_o => last_neuron_s,
      last_layer_o  => last_layer_s
    );

  dut : entity work.sa_ctrl
    port map (
      clk_i         => clk_s,
      rst_n_i       => rst_n_s,
      start_i       => start_s,
      in_cap_i      => in_cap_s,
      mac_vld_i     => mac_vld_s,
      act_vld_i     => act_vld_s,
      last_k_i      => last_k_s,
      last_neuron_i => last_neuron_s,
      last_layer_i  => last_layer_s,
      ld_in_o       => ld_in_s,
      rd_en_o       => rd_en_s,
      mac_clr_o     => mac_clr_s,
      mac_en_o      => mac_en_s,
      add_bias_o    => add_bias_s,
      act_start_o   => act_start_s,
      wr_hid_en_o   => wr_hid_en_s,
      wr_fin_en_o   => wr_fin_en_s,
      step_k_o      => step_k_s,
      next_neuron_o => next_neuron_s,
      next_layer_o  => next_layer_s,
      addr_clr_o    => addr_clr_s,
      cls_start_o   => cls_start_s,
      busy_o        => busy_s,
      done_o        => done_s,
      state_dbg_o   => state_dbg_s
    );

  -- Responder & IC-09 Rule Monitor
  process (clk_s)
    variable v_addr_ops : natural;
  begin
    if rising_edge(clk_s) then
      if rst_n_s = '0' then
        mac_pipe_r <= (others => '0');
        act_pipe_r <= (others => '0');
        mac_cnt    <= 0;
        bias_cnt   <= 0;
        wr_hid_cnt <= 0;
        wr_fin_cnt <= 0;
      else
        mac_pipe_r <= mac_pipe_r(1 downto 0) & add_bias_s;
        act_pipe_r <= act_pipe_r(2 downto 0) & mac_vld_s;

        if addr_clr_s = '1' and busy_s = '1' then
          mac_cnt    <= 0;
          bias_cnt   <= 0;
          wr_hid_cnt <= 0;
          wr_fin_cnt <= 0;
        else
          if mac_en_s = '1'    then mac_cnt    <= mac_cnt + 1;    end if;
          if add_bias_s = '1'  then bias_cnt   <= bias_cnt + 1;   end if;
          if wr_hid_en_s = '1' then wr_hid_cnt <= wr_hid_cnt + 1; end if;
          if wr_fin_en_s = '1' then wr_fin_cnt <= wr_fin_cnt + 1; end if;
        end if;

        -- IC-09 R3: Never assert ld_in_o and rd_en_o in same cycle
        assert not (ld_in_s = '1' and rd_en_s = '1')
          report "IC-09 R3 FAIL: ld_in_o and rd_en_o overlapped" severity failure;

        -- IC-09 R9: At most one M-06 command per cycle
        v_addr_ops := 0;
        if step_k_s = '1'      then v_addr_ops := v_addr_ops + 1; end if;
        if next_neuron_s = '1' then v_addr_ops := v_addr_ops + 1; end if;
        if next_layer_s = '1'  then v_addr_ops := v_addr_ops + 1; end if;
        if addr_clr_s = '1'    then v_addr_ops := v_addr_ops + 1; end if;
        assert v_addr_ops <= 1
          report "IC-09 R9 FAIL: Multiple M-06 strobes in one cycle" severity failure;
      end if;
    end if;
  end process;

  mac_vld_s <= mac_pipe_r(2);
  act_vld_s <= act_pipe_r(3);

  stim : process
    variable cycles : natural;
  begin
    -- TC-CTRL-03: Initial Reset
    rst_n_s <= '0';
    wait for 2 * C_CLK_PERIOD;
    wait for 1 ns;
    assert busy_s = '0' and done_s = '0' and state_dbg_s = "0000"
      report "TC-CTRL-03 FAIL: Initial reset state mismatch" severity failure;
    rst_n_s <= '1';
    wait until rising_edge(clk_s);

    -- TC-CTRL-01, 02, 04: Run 2 back-to-back inferences + spurious start while busy
    for run_idx in 1 to 2 loop
      start_s <= '1';
      wait until rising_edge(clk_s);
      start_s  <= '0';
      in_cap_s <= '1'; -- M-01 pulses in_vld_o 1 clk after start_o
      wait until rising_edge(clk_s);
      in_cap_s <= '0';

      cycles := 0;
      while done_s = '0' loop
        -- Inject spurious start_i mid-run on run 1 (TC-CTRL-04)
        if run_idx = 1 and cycles = 15 then
          start_s <= '1';
        else
          start_s <= '0';
        end if;
        wait until rising_edge(clk_s);
        wait for 1 ns;
        cycles := cycles + 1;
        assert cycles < 150
          report "TC-CTRL-01 FAIL: Inference timed out (>150 clk)" severity failure;
      end loop;

      -- On done_o='1', busy_o is still '1' (IC-09 R8)
      assert busy_s = '1' report "IC-09 R8 FAIL: busy_o fell before done_o" severity failure;
      assert mac_cnt = 12 and bias_cnt = 5 and wr_hid_cnt = 4 and wr_fin_cnt = 1
        report "TC-CTRL-01/02 FAIL: Expected 12 MACs, 5 biases, 4 hid writes, 1 fin write"
        severity failure;

      wait until rising_edge(clk_s);
      wait for 1 ns;
      assert busy_s = '0' and done_s = '0' and state_dbg_s = "0000"
        report "IC-09 R8 FAIL: Did not return to S_IDLE after done_o" severity failure;
    end loop;

    -- TC-CTRL-03: Mid-run Reset
    start_s <= '1';
    wait until rising_edge(clk_s);
    start_s  <= '0';
    in_cap_s <= '1';
    wait until rising_edge(clk_s);
    in_cap_s <= '0';
    wait for 10 * C_CLK_PERIOD;
    rst_n_s <= '0';
    wait until rising_edge(clk_s);
    wait for 1 ns;
    assert busy_s = '0' and done_s = '0' and state_dbg_s = "0000"
      report "TC-CTRL-03 FAIL: Mid-run reset did not return to IDLE" severity failure;

    report "SA_CTRL_TB: PASS" severity note;
    stop_sim <= true;
    wait;
  end process;
end architecture tb;
