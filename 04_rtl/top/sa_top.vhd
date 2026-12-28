--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_top (M-12 Top-Level NPU Integration)
-- Task    : TOP-SB01..SB06
-- Author  : Ahmed Ramadan (AR) — Project Leader & System Architect
-- Version : v1.0
-- Date    : 2026-12-09
-- Purpose : Complete IC-12 top-level integration of modules M-01..M-11:
--           - Owns the 2-FF asynchronous-assert / synchronous-release reset
--             synchronizer driving rst_n_i of M-01..M-11 (Decision D-05)
--           - Owns the 2:1 layer-selected operand mux feeding MAC a_i (IC-12 R2)
--           - Implements all 49 contract-audited netlist connections with
--             strict s_m<NN>_<port> naming and zero implicit type conversions.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.sa_types_pkg.all;
use work.sa_params_pkg.all;

entity sa_top is
  generic (
    G_DATA_W         : positive := 8;
    G_ACC_W          : positive := 32;
    G_BIAS_W         : positive := 32;
    G_IN_N           : positive := 2;
    G_HID_N          : positive := 4;
    G_OUT_N          : positive := 1;
    G_LED_ACTIVE_LOW : boolean  := false
  );
  port (
    clk_i   : in  std_logic;
    rst_n_i : in  std_logic;
    x0_i    : in  std_logic;
    x1_i    : in  std_logic;
    start_i : in  std_logic;
    class_o : out std_logic;
    busy_o  : out std_logic;
    done_o  : out std_logic
  );
end entity sa_top;

architecture rtl of sa_top is
  -- 2-FF Reset Synchronizer (async assert, sync release per IC-12 Section 4)
  signal s_rst_ff1    : std_logic := '0';
  signal s_rst_sync_n : std_logic := '0';

  -- M-01 Input Interface outputs
  signal s_m01_in_vld    : std_logic;
  signal s_m01_x0        : signed(G_DATA_W - 1 downto 0);
  signal s_m01_x1        : signed(G_DATA_W - 1 downto 0);
  signal s_m01_start     : std_logic;
  signal s_m01_start_err : std_logic; -- Intentional open per IC-12 Section 7b

  -- M-02 Input Buffer outputs
  signal s_m02_rd_data : signed(G_DATA_W - 1 downto 0);
  signal s_m02_rd_vld  : std_logic; -- Intentional open per OI-04

  -- M-03 Weight Memory outputs
  signal s_m03_rd_data : signed(G_DATA_W - 1 downto 0);
  signal s_m03_rd_vld  : std_logic; -- Intentional open per OI-04

  -- M-04 Bias Memory outputs
  signal s_m04_rd_data : signed(G_BIAS_W - 1 downto 0);
  signal s_m04_rd_vld  : std_logic; -- Intentional open per OI-04

  -- M-05 Hidden-Output Result Buffer outputs
  signal s_m05_rd_hid : signed(G_DATA_W - 1 downto 0);
  signal s_m05_fin    : signed(G_ACC_W - 1 downto 0);
  signal s_m05_rd_vld : std_logic; -- Intentional open per OI-04

  -- M-06 Address Generator outputs
  signal s_m06_in_addr     : unsigned(C_IDX_AW - 1 downto 0);
  signal s_m06_w_addr      : unsigned(C_WADDR_W - 1 downto 0);
  signal s_m06_b_addr      : unsigned(C_BADDR_W - 1 downto 0);
  signal s_m06_neuron_idx  : unsigned(C_HID_AW - 1 downto 0);
  signal s_m06_layer_idx   : std_logic;
  signal s_m06_last_k      : std_logic;
  signal s_m06_last_neuron : std_logic;
  signal s_m06_last_layer  : std_logic;

  -- Muxed MAC activation operand (IC-12 R2 & R6)
  signal s_a : signed(G_DATA_W - 1 downto 0);

  -- M-07 MAC Unit outputs
  signal s_m07_acc        : signed(G_ACC_W - 1 downto 0);
  signal s_m07_result_vld : std_logic;

  -- M-08 Activation-Requantization outputs
  signal s_m08_y       : signed(G_DATA_W - 1 downto 0);
  signal s_m08_raw     : signed(G_ACC_W - 1 downto 0);
  signal s_m08_out_vld : std_logic;

  -- M-09 Control Unit outputs
  signal s_m09_ld_in       : std_logic;
  signal s_m09_rd_en       : std_logic;
  signal s_m09_mac_clr     : std_logic;
  signal s_m09_mac_en      : std_logic;
  signal s_m09_add_bias    : std_logic;
  signal s_m09_act_start   : std_logic; -- Intentional open per OI-01
  signal s_m09_wr_hid_en   : std_logic;
  signal s_m09_wr_fin_en   : std_logic;
  signal s_m09_step_k      : std_logic;
  signal s_m09_next_neuron : std_logic;
  signal s_m09_next_layer  : std_logic;
  signal s_m09_addr_clr    : std_logic;
  signal s_m09_cls_start   : std_logic;
  signal s_m09_busy        : std_logic;
  signal s_m09_done        : std_logic;
  signal s_m09_state_dbg   : unsigned(3 downto 0); -- Waveform probe per IC-12

  -- M-10 Output Classifier outputs
  signal s_m10_class   : std_logic;
  signal s_m10_cls_vld : std_logic;

  -- M-11 Output Interface outputs
  signal s_m11_led_class : std_logic;
  signal s_m11_led_busy  : std_logic;
  signal s_m11_led_done  : std_logic;

begin

  ------------------------------------------------------------------------------
  -- 2-FF Reset Synchronizer: Async Assert ('0'), Synchronous Release ('1')
  ------------------------------------------------------------------------------
  p_rst_sync : process (clk_i, rst_n_i)
  begin
    if rst_n_i = '0' then
      s_rst_ff1    <= '0';
      s_rst_sync_n <= '0';
    elsif rising_edge(clk_i) then
      s_rst_ff1    <= '1';
      s_rst_sync_n <= s_rst_ff1;
    end if;
  end process p_rst_sync;

  ------------------------------------------------------------------------------
  -- Layer-Selected MAC Operand Mux (IC-12 R2)
  ------------------------------------------------------------------------------
  s_a <= s_m02_rd_data when s_m06_layer_idx = '0' else s_m05_rd_hid;

  ------------------------------------------------------------------------------
  -- M-01: Input Interface
  ------------------------------------------------------------------------------
  u_m01_input_if : entity work.sa_input_if
    generic map (
      G_DATA_W      => G_DATA_W,
      G_DEBOUNCE_EN => false
    )
    port map (
      clk_i       => clk_i,
      rst_n_i     => s_rst_sync_n,
      x0_i        => x0_i,
      x1_i        => x1_i,
      start_i     => start_i,
      busy_i      => s_m09_busy,
      in_vld_o    => s_m01_in_vld,
      x0_o        => s_m01_x0,
      x1_o        => s_m01_x1,
      start_o     => s_m01_start,
      start_err_o => s_m01_start_err
    );

  ------------------------------------------------------------------------------
  -- M-02: Input Buffer
  ------------------------------------------------------------------------------
  u_m02_input_buffer : entity work.sa_input_buffer
    generic map (
      G_DATA_W => G_DATA_W,
      G_IN_N   => G_IN_N
    )
    port map (
      clk_i     => clk_i,
      rst_n_i   => s_rst_sync_n,
      ld_i      => s_m09_ld_in,
      x0_data_i => s_m01_x0,
      x1_data_i => s_m01_x1,
      rd_en_i   => s_m09_rd_en,
      rd_addr_i => s_m06_in_addr,
      rd_data_o => s_m02_rd_data,
      rd_vld_o  => s_m02_rd_vld
    );

  ------------------------------------------------------------------------------
  -- M-03: Weight Memory (ROM)
  ------------------------------------------------------------------------------
  u_m03_weight_mem : entity work.sa_weight_mem
    generic map (
      G_DATA_W => G_DATA_W,
      G_IN_N   => G_IN_N,
      G_HID_N  => G_HID_N,
      G_OUT_N  => G_OUT_N
    )
    port map (
      clk_i     => clk_i,
      rst_n_i   => s_rst_sync_n,
      rd_en_i   => s_m09_rd_en,
      rd_addr_i => s_m06_w_addr,
      rd_data_o => s_m03_rd_data,
      rd_vld_o  => s_m03_rd_vld
    );

  ------------------------------------------------------------------------------
  -- M-04: Bias Memory (ROM)
  ------------------------------------------------------------------------------
  u_m04_bias_mem : entity work.sa_bias_mem
    generic map (
      G_BIAS_W => G_BIAS_W,
      G_HID_N  => G_HID_N,
      G_OUT_N  => G_OUT_N
    )
    port map (
      clk_i     => clk_i,
      rst_n_i   => s_rst_sync_n,
      rd_en_i   => s_m09_rd_en,
      rd_addr_i => s_m06_b_addr,
      rd_data_o => s_m04_rd_data,
      rd_vld_o  => s_m04_rd_vld
    );

  ------------------------------------------------------------------------------
  -- M-05: Hidden-Output Result Buffer
  ------------------------------------------------------------------------------
  u_m05_result_buffer : entity work.sa_result_buffer
    generic map (
      G_DATA_W => G_DATA_W,
      G_ACC_W  => G_ACC_W,
      G_HID_N  => G_HID_N
    )
    port map (
      clk_i       => clk_i,
      rst_n_i     => s_rst_sync_n,
      wr_hid_en_i => s_m09_wr_hid_en,
      wr_addr_i   => s_m06_neuron_idx,
      wr_hid_i    => s_m08_y,
      wr_fin_en_i => s_m09_wr_fin_en,
      wr_fin_i    => s_m08_raw,
      rd_addr_i   => s_m06_in_addr,
      rd_hid_o    => s_m05_rd_hid,
      fin_o       => s_m05_fin,
      rd_vld_o    => s_m05_rd_vld
    );

  ------------------------------------------------------------------------------
  -- M-06: Address Generator
  ------------------------------------------------------------------------------
  u_m06_addr_gen : entity work.sa_addr_gen
    generic map (
      G_IN_N  => G_IN_N,
      G_HID_N => G_HID_N,
      G_OUT_N => G_OUT_N
    )
    port map (
      clk_i         => clk_i,
      rst_n_i       => s_rst_sync_n,
      clr_i         => s_m09_addr_clr,
      step_k_i      => s_m09_step_k,
      next_neuron_i => s_m09_next_neuron,
      next_layer_i  => s_m09_next_layer,
      in_addr_o     => s_m06_in_addr,
      w_addr_o      => s_m06_w_addr,
      b_addr_o      => s_m06_b_addr,
      neuron_idx_o  => s_m06_neuron_idx,
      layer_idx_o   => s_m06_layer_idx,
      last_k_o      => s_m06_last_k,
      last_neuron_o => s_m06_last_neuron,
      last_layer_o  => s_m06_last_layer
    );

  ------------------------------------------------------------------------------
  -- M-07: Single Sequential MAC Unit
  ------------------------------------------------------------------------------
  u_m07_mac : entity work.sa_mac
    generic map (
      G_DATA_W => G_DATA_W,
      G_ACC_W  => G_ACC_W,
      G_BIAS_W => G_BIAS_W
    )
    port map (
      clk_i        => clk_i,
      rst_n_i      => s_rst_sync_n,
      clr_i        => s_m09_mac_clr,
      en_i         => s_m09_mac_en,
      a_i          => s_a,
      w_i          => s_m03_rd_data,
      add_bias_i   => s_m09_add_bias,
      bias_i       => s_m04_rd_data,
      acc_o        => s_m07_acc,
      result_vld_o => s_m07_result_vld
    );

  ------------------------------------------------------------------------------
  -- M-08: Activation & Requantization Unit
  ------------------------------------------------------------------------------
  u_m08_activation : entity work.sa_activation
    generic map (
      G_ACC_W  => G_ACC_W,
      G_DATA_W => G_DATA_W
    )
    port map (
      clk_i       => clk_i,
      rst_n_i     => s_rst_sync_n,
      in_vld_i    => s_m07_result_vld,
      acc_i       => s_m07_acc,
      layer_idx_i => s_m06_layer_idx,
      y_o         => s_m08_y,
      raw_o       => s_m08_raw,
      out_vld_o   => s_m08_out_vld
    );

  ------------------------------------------------------------------------------
  -- M-09: Control Unit FSM
  ------------------------------------------------------------------------------
  u_m09_ctrl : entity work.sa_ctrl
    port map (
      clk_i         => clk_i,
      rst_n_i       => s_rst_sync_n,
      start_i       => s_m01_start,
      in_cap_i      => s_m01_in_vld,
      mac_vld_i     => s_m07_result_vld,
      act_vld_i     => s_m08_out_vld,
      last_k_i      => s_m06_last_k,
      last_neuron_i => s_m06_last_neuron,
      last_layer_i  => s_m06_last_layer,
      ld_in_o       => s_m09_ld_in,
      rd_en_o       => s_m09_rd_en,
      mac_clr_o     => s_m09_mac_clr,
      mac_en_o      => s_m09_mac_en,
      add_bias_o    => s_m09_add_bias,
      act_start_o   => s_m09_act_start,
      wr_hid_en_o   => s_m09_wr_hid_en,
      wr_fin_en_o   => s_m09_wr_fin_en,
      step_k_o      => s_m09_step_k,
      next_neuron_o => s_m09_next_neuron,
      next_layer_o  => s_m09_next_layer,
      addr_clr_o    => s_m09_addr_clr,
      cls_start_o   => s_m09_cls_start,
      busy_o        => s_m09_busy,
      done_o        => s_m09_done,
      state_dbg_o   => s_m09_state_dbg
    );

  ------------------------------------------------------------------------------
  -- M-10: Output Classifier
  ------------------------------------------------------------------------------
  u_m10_classifier : entity work.sa_classifier
    generic map (
      G_ACC_W => G_ACC_W
    )
    port map (
      clk_i       => clk_i,
      rst_n_i     => s_rst_sync_n,
      cls_start_i => s_m09_cls_start,
      raw_i       => s_m05_fin,
      class_o     => s_m10_class,
      cls_vld_o   => s_m10_cls_vld
    );

  ------------------------------------------------------------------------------
  -- M-11: Output Interface
  ------------------------------------------------------------------------------
  u_m11_output_if : entity work.sa_output_if
    generic map (
      G_LED_ACTIVE_LOW => G_LED_ACTIVE_LOW
    )
    port map (
      clk_i       => clk_i,
      rst_n_i     => s_rst_sync_n,
      class_i     => s_m10_class,
      cls_vld_i   => s_m10_cls_vld,
      busy_i      => s_m09_busy,
      done_i      => s_m09_done,
      led_class_o => s_m11_led_class,
      led_busy_o  => s_m11_led_busy,
      led_done_o  => s_m11_led_done
    );

  class_o <= s_m11_led_class;
  busy_o  <= s_m11_led_busy;
  done_o  <= s_m11_led_done;

end architecture rtl;
