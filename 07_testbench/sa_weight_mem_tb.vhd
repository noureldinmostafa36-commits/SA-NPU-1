--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_weight_mem_tb
-- Task    : WMEM-SB05
-- Author  : Nour Eldin (NA)
-- Version : v01
-- Date    : 2026-11-25
-- Purpose : Self-checking testbench for M-03 sa_weight_mem per IC-03 v0.3.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.sa_types_pkg.all;
use work.sa_params_pkg.all;

entity sa_weight_mem_tb is
end entity sa_weight_mem_tb;

architecture tb of sa_weight_mem_tb is
  constant C_CLK_PERIOD : time := 20 ns;
  signal clk_s     : std_logic := '0';
  signal rst_n_s   : std_logic := '0';
  signal rd_en_s   : std_logic := '0';
  signal rd_addr_s : unsigned(C_WADDR_W - 1 downto 0) := (others => '0');
  signal rd_data_s : signed(7 downto 0);
  signal rd_vld_s  : std_logic;
  signal stop_sim  : boolean := false;
begin
  clk_s <= not clk_s after C_CLK_PERIOD / 2 when not stop_sim else '0';

  dut : entity work.sa_weight_mem
    port map (
      clk_i     => clk_s,
      rst_n_i   => rst_n_s,
      rd_en_i   => rd_en_s,
      rd_addr_i => rd_addr_s,
      rd_data_o => rd_data_s,
      rd_vld_o  => rd_vld_s
    );

  stim : process
  begin
    rst_n_s <= '0';
    wait for 2 * C_CLK_PERIOD;
    rst_n_s <= '1';
    wait until rising_edge(clk_s);

    -- TC-WMEM-01: Read all 12 weights and verify 1-clk latency
    rd_en_s <= '1';
    for addr in 0 to 11 loop
      rd_addr_s <= to_unsigned(addr, C_WADDR_W);
      wait until rising_edge(clk_s);
      wait for 1 ns;
      assert rd_vld_s = '1' and rd_data_s = C_WEIGHTS(addr)
        report "TC-WMEM-01 FAIL at addr " & integer'image(addr) severity failure;
    end loop;

    -- TC-WMEM-02: Out-of-range address 12..15
    for addr in 12 to 15 loop
      rd_addr_s <= to_unsigned(addr, C_WADDR_W);
      wait until rising_edge(clk_s);
      wait for 1 ns;
      assert rd_vld_s = '0' and rd_data_s = to_signed(0, 8)
        report "TC-WMEM-02 FAIL at out-of-range addr " & integer'image(addr) severity failure;
    end loop;

    -- TC-WMEM-04: rd_en_i = 0 holds output
    rd_en_s   <= '0';
    rd_addr_s <= to_unsigned(0, C_WADDR_W);
    wait until rising_edge(clk_s);
    wait for 1 ns;
    assert rd_vld_s = '0' report "TC-WMEM-04 FAIL" severity failure;

    report "SA_WEIGHT_MEM_TB: PASS (12/12 words matched)" severity note;
    stop_sim <= true;
    wait;
  end process;
end architecture tb;
