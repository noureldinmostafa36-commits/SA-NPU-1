--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_result_buffer_tb
-- Task    : RBUF-SB05
-- Author  : Nour Eldin (NA)
-- Version : v01
-- Date    : 2026-11-25
-- Purpose : Self-checking testbench for M-05 sa_result_buffer per IC-05 v0.3.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.sa_types_pkg.all;

entity sa_result_buffer_tb is
end entity sa_result_buffer_tb;

architecture tb of sa_result_buffer_tb is
  constant C_CLK_PERIOD : time := 20 ns;
  signal clk_s       : std_logic := '0';
  signal rst_n_s     : std_logic := '0';
  signal wr_hid_en_s : std_logic := '0';
  signal wr_addr_s   : unsigned(C_HID_AW - 1 downto 0) := (others => '0');
  signal wr_hid_s    : signed(7 downto 0) := (others => '0');
  signal wr_fin_en_s : std_logic := '0';
  signal wr_fin_s    : signed(31 downto 0) := (others => '0');
  signal rd_addr_s   : unsigned(C_IDX_AW - 1 downto 0) := (others => '0');
  signal rd_hid_s    : signed(7 downto 0);
  signal fin_s       : signed(31 downto 0);
  signal rd_vld_s    : std_logic;
  signal stop_sim    : boolean := false;
begin
  clk_s <= not clk_s after C_CLK_PERIOD / 2 when not stop_sim else '0';

  dut : entity work.sa_result_buffer
    port map (
      clk_i       => clk_s,
      rst_n_i     => rst_n_s,
      wr_hid_en_i => wr_hid_en_s,
      wr_addr_i   => wr_addr_s,
      wr_hid_i    => wr_hid_s,
      wr_fin_en_i => wr_fin_en_s,
      wr_fin_i    => wr_fin_s,
      rd_addr_i   => rd_addr_s,
      rd_hid_o    => rd_hid_s,
      fin_o       => fin_s,
      rd_vld_o    => rd_vld_s
    );

  stim : process
  begin
    rst_n_s <= '0';
    wait for 2 * C_CLK_PERIOD;
    rst_n_s <= '1';
    wait until rising_edge(clk_s);
    wait for 1 ns;
    assert rd_vld_s = '1' report "IC-05 R4 FAIL: Free-running rd_vld_o not 1" severity failure;

    -- TC-RBUF-01 & TC-RBUF-02: Write 4 hidden values including -128 & 127
    wr_hid_en_s <= '1';
    wr_addr_s   <= to_unsigned(0, C_HID_AW); wr_hid_s <= to_signed(-128, 8); wait until rising_edge(clk_s);
    wr_addr_s   <= to_unsigned(1, C_HID_AW); wr_hid_s <= to_signed(127, 8);  wait until rising_edge(clk_s);
    wr_addr_s   <= to_unsigned(2, C_HID_AW); wr_hid_s <= to_signed(0, 8);    wait until rising_edge(clk_s);
    wr_addr_s   <= to_unsigned(3, C_HID_AW); wr_hid_s <= to_signed(42, 8);   wait until rising_edge(clk_s);
    wr_hid_en_s <= '0';

    -- Write final INT32 extreme value
    wr_fin_en_s <= '1';
    wr_fin_s    <= to_signed(-123456789, 32);
    wait until rising_edge(clk_s);
    wr_fin_en_s <= '0';
    wait for 1 ns;
    assert fin_s = to_signed(-123456789, 32) report "TC-RBUF-01 FAIL: fin_o mismatch" severity failure;

    -- Read back in reverse order
    rd_addr_s <= to_unsigned(3, C_IDX_AW); wait until rising_edge(clk_s); wait for 1 ns;
    assert rd_hid_s = to_signed(42, 8) report "TC-RBUF-01 FAIL idx 3" severity failure;
    rd_addr_s <= to_unsigned(1, C_IDX_AW); wait until rising_edge(clk_s); wait for 1 ns;
    assert rd_hid_s = to_signed(127, 8) report "TC-RBUF-02 FAIL idx 1" severity failure;
    rd_addr_s <= to_unsigned(0, C_IDX_AW); wait until rising_edge(clk_s); wait for 1 ns;
    assert rd_hid_s = to_signed(-128, 8) report "TC-RBUF-02 FAIL idx 0" severity failure;

    report "SA_RESULT_BUFFER_TB: PASS" severity note;
    stop_sim <= true;
    wait;
  end process;
end architecture tb;
