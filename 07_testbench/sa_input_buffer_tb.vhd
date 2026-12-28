--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_input_buffer_tb
-- Task    : ABUF-SB05
-- Author  : Nour Eldin (NA)
-- Version : v01
-- Date    : 2026-11-25
-- Purpose : Self-checking testbench for M-02 sa_input_buffer per IC-02 v0.3.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.sa_types_pkg.all;

entity sa_input_buffer_tb is
end entity sa_input_buffer_tb;

architecture tb of sa_input_buffer_tb is
  constant C_CLK_PERIOD : time := 20 ns;
  signal clk_s     : std_logic := '0';
  signal rst_n_s   : std_logic := '0';
  signal ld_s      : std_logic := '0';
  signal x0_s      : signed(7 downto 0) := (others => '0');
  signal x1_s      : signed(7 downto 0) := (others => '0');
  signal rd_en_s   : std_logic := '0';
  signal rd_addr_s : unsigned(C_IDX_AW - 1 downto 0) := (others => '0');
  signal rd_data_s : signed(7 downto 0);
  signal rd_vld_s  : std_logic;
  signal stop_sim  : boolean := false;
begin
  clk_s <= not clk_s after C_CLK_PERIOD / 2 when not stop_sim else '0';

  dut : entity work.sa_input_buffer
    port map (
      clk_i     => clk_s,
      rst_n_i   => rst_n_s,
      ld_i      => ld_s,
      x0_data_i => x0_s,
      x1_data_i => x1_s,
      rd_en_i   => rd_en_s,
      rd_addr_i => rd_addr_s,
      rd_data_o => rd_data_s,
      rd_vld_o  => rd_vld_s
    );

  stim : process
  begin
    -- TC-ABUF-03: Reset
    rst_n_s <= '0';
    wait for 2 * C_CLK_PERIOD;
    rst_n_s <= '1';
    wait until rising_edge(clk_s);

    -- TC-ABUF-01: Load (-64, 64) and read addr 0 and 1
    x0_s <= to_signed(-64, 8);
    x1_s <= to_signed(64, 8);
    ld_s <= '1';
    wait until rising_edge(clk_s);
    ld_s <= '0';

    rd_en_s   <= '1';
    rd_addr_s <= to_unsigned(0, C_IDX_AW);
    wait until rising_edge(clk_s);
    wait for 1 ns;
    assert rd_vld_s = '1' and rd_data_s = to_signed(-64, 8)
      report "TC-ABUF-01 FAIL: Addr 0 read mismatch" severity failure;

    rd_addr_s <= to_unsigned(1, C_IDX_AW);
    wait until rising_edge(clk_s);
    wait for 1 ns;
    assert rd_vld_s = '1' and rd_data_s = to_signed(64, 8)
      report "TC-ABUF-01 FAIL: Addr 1 read mismatch" severity failure;

    -- TC-ABUF-02: Out-of-range address (2) returns 0 & rd_vld_o = 0
    rd_addr_s <= to_unsigned(2, C_IDX_AW);
    wait until rising_edge(clk_s);
    wait for 1 ns;
    assert rd_vld_s = '0' and rd_data_s = to_signed(0, 8)
      report "TC-ABUF-02 FAIL: Out-of-range check failed" severity failure;

    -- TC-ABUF-04: rd_en_i = 0 keeps rd_vld_o = 0
    rd_en_s   <= '0';
    rd_addr_s <= to_unsigned(0, C_IDX_AW);
    wait until rising_edge(clk_s);
    wait for 1 ns;
    assert rd_vld_s = '0'
      report "TC-ABUF-04 FAIL: rd_vld_o asserted when rd_en_i=0" severity failure;

    report "SA_INPUT_BUFFER_TB: PASS" severity note;
    stop_sim <= true;
    wait;
  end process;
end architecture tb;
