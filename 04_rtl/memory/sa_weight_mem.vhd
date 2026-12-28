--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_weight_mem (M-03)
-- Task    : WMEM-SB01..SB04
-- Author  : Nour Eldin (NA) | Integration Fix: Ahmed Ramadan (AR)
-- Version : v02
-- Date    : 2026-12-09
-- Purpose : Read-only 12xINT8 weight memory from sa_params_pkg with 1-clk
--           synchronous registered read per Interface Contract IC-03.
--           Fixed array type to t_weights_arr matching sa_params_pkg.vhd.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.sa_types_pkg.all;
use work.sa_params_pkg.all;

entity sa_weight_mem is
  generic (
    G_DATA_W : positive := 8;
    G_IN_N   : positive := 2;
    G_HID_N  : positive := 4;
    G_OUT_N  : positive := 1
  );
  port (
    clk_i     : in  std_logic;
    rst_n_i   : in  std_logic;
    rd_en_i   : in  std_logic;
    rd_addr_i : in  unsigned(C_WADDR_W - 1 downto 0);
    rd_data_o : out signed(G_DATA_W - 1 downto 0);
    rd_vld_o  : out std_logic
  );
end entity sa_weight_mem;

architecture rtl of sa_weight_mem is
  constant C_TOTAL_W : positive := G_IN_N * G_HID_N + G_HID_N * G_OUT_N;
  constant C_ROM     : t_weights_arr := C_WEIGHTS;
begin

  assert (2 ** C_WADDR_W) >= C_TOTAL_W
    report "IC-03 Elaboration Error: 2**C_WADDR_W must be >= total weights"
    severity failure;

  process (clk_i)
    variable v_addr : natural;
  begin
    if rising_edge(clk_i) then
      if rst_n_i = '0' then
        rd_data_o <= (others => '0');
        rd_vld_o  <= '0';
      else
        if rd_en_i = '1' then
          v_addr := to_integer(rd_addr_i);
          if v_addr < C_TOTAL_W then
            rd_data_o <= C_ROM(v_addr);
            rd_vld_o  <= '1';
          else
            rd_data_o <= (others => '0');
            rd_vld_o  <= '0';
          end if;
        else
          rd_vld_o <= '0';
        end if;
      end if;
    end if;
  end process;

end architecture rtl;
