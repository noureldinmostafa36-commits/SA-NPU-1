--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_result_buffer (M-05)
-- Task    : RBUF-SB01, RBUF-SB02, RBUF-SB03, RBUF-SB04
-- Author  : Nour Eldin (NA)
-- Version : v01
-- Date    : 2026-11-25
-- Purpose : Stores G_HID_N x INT8 hidden activations and final INT32 raw value
--           with free-running 1-clk registered read per IC-05 v0.3.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.sa_types_pkg.all;

entity sa_result_buffer is
  generic (
    G_DATA_W : positive := 8;
    G_ACC_W  : positive := 32;
    G_HID_N  : positive := 4
  );
  port (
    clk_i       : in  std_logic;
    rst_n_i     : in  std_logic;
    wr_hid_en_i : in  std_logic;
    wr_addr_i   : in  unsigned(C_HID_AW - 1 downto 0);
    wr_hid_i    : in  signed(G_DATA_W - 1 downto 0);
    wr_fin_en_i : in  std_logic;
    wr_fin_i    : in  signed(G_ACC_W - 1 downto 0);
    rd_addr_i   : in  unsigned(C_IDX_AW - 1 downto 0);
    rd_hid_o    : out signed(G_DATA_W - 1 downto 0);
    fin_o       : out signed(G_ACC_W - 1 downto 0);
    rd_vld_o    : out std_logic
  );
end entity sa_result_buffer;

architecture rtl of sa_result_buffer is
  type t_hid_mem is array (0 to G_HID_N - 1) of signed(G_DATA_W - 1 downto 0);
  signal hid_mem_r : t_hid_mem := (others => (others => '0'));
  signal fin_r     : signed(G_ACC_W - 1 downto 0) := (others => '0');
begin

  assert (2 ** C_HID_AW) >= G_HID_N and (2 ** C_IDX_AW) >= G_HID_N
    report "IC-05 Elaboration Error: C_HID_AW and C_IDX_AW must address G_HID_N"
    severity failure;

  fin_o <= fin_r;

  process (clk_i)
    variable v_wr_addr : natural;
    variable v_rd_addr : natural;
  begin
    if rising_edge(clk_i) then
      if rst_n_i = '0' then
        hid_mem_r <= (others => (others => '0'));
        fin_r     <= (others => '0');
        rd_hid_o  <= (others => '0');
        rd_vld_o  <= '0';
      else
        if wr_hid_en_i = '1' then
          v_wr_addr := to_integer(wr_addr_i);
          if v_wr_addr < G_HID_N then
            hid_mem_r(v_wr_addr) <= wr_hid_i;
          end if;
        end if;

        if wr_fin_en_i = '1' then
          fin_r <= wr_fin_i;
        end if;

        v_rd_addr := to_integer(rd_addr_i);
        if v_rd_addr < G_HID_N then
          rd_hid_o <= hid_mem_r(v_rd_addr);
        else
          rd_hid_o <= (others => '0');
        end if;
        rd_vld_o <= '1';
      end if;
    end if;
  end process;

end architecture rtl;
