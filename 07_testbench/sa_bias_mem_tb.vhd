--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_bias_mem_tb
-- Task    : BMEM-SB05
-- Author  : Nour Eldin (NA)
-- Version : v01
-- Date    : 2026-11-25
-- Purpose : Self-checking testbench for M-04 sa_bias_mem per IC-04 v0.3.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.sa_types_pkg.all;
use work.sa_params_pkg.all;

entity sa_bias_mem_tb is
end entity sa_bias_mem_tb;

architecture tb of sa_bias_mem_tb is
  constant C_CLK_PERIOD : time := 20 ns;
  signal clk_s     : std_logic := '0';
  signal rst_n_s   : std_logic := '0';
  signal rd_en_s   : std_logic := '0';
  signal rd_addr_s : unsigned(C_BADDR_W - 1 downto 0) := (others => '0');
  signal rd_data_s : signed(31 downto 0);
  signal rd_vld_s  : std_logic;
  signal stop_sim  : boolean := false;
begin
  clk_s <= not clk_s after C_CLK_PERIOD / 2 when not stop_sim else '0';

  dut : entity work.sa_bias_mem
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

    -- TC-BMEM-01: Read all 5 biases
    rd_en_s <= '1';
    for addr in 0 to 4 loop
      rd_addr_s <= to_unsigned(addr, C_BADDR_W);
      wait until rising_edge(clk_s);
      wait for 1 ns;
      assert rd_vld_s = '1' and rd_data_s = C_BIASES(addr)
        report "TC-BMEM-01 FAIL at addr " & integer'image(addr) severity failure;
    end loop;

    -- TC-BMEM-04: Out-of-range 5..7
    for addr in 5 to 7 loop
      rd_addr_s <= to_unsigned(addr, C_BADDR_W);
      wait until rising_edge(clk_s);
      wait for 1 ns;
      assert rd_vld_s = '0' and rd_data_s = to_signed(0, 32)
        report "TC-BMEM-04 FAIL at addr " & integer'image(addr) severity failure;
    end loop;

    report "SA_BIAS_MEM_TB: PASS (5/5 words matched)" severity note;
    stop_sim <= true;
    wait;
  end process;
end architecture tb;
