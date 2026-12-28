--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_input_buffer (M-02)
-- Task    : ABUF-SB01, ABUF-SB02, ABUF-SB03, ABUF-SB04
-- Author  : Nour Eldin (NA)
-- Version : v01
-- Date    : 2026-11-25
-- Purpose : Input storage registers (G_IN_N x INT8) with registered 1-clk read
--           per Interface Contract IC-02 v0.3.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.sa_types_pkg.all;

entity sa_input_buffer is
  generic (
    G_DATA_W : positive := 8;
    G_IN_N   : positive := 2
  );
  port (
    clk_i     : in  std_logic;
    rst_n_i   : in  std_logic;
    ld_i      : in  std_logic;
    x0_data_i : in  signed(G_DATA_W - 1 downto 0);
    x1_data_i : in  signed(G_DATA_W - 1 downto 0);
    rd_en_i   : in  std_logic;
    rd_addr_i : in  unsigned(C_IDX_AW - 1 downto 0);
    rd_data_o : out signed(G_DATA_W - 1 downto 0);
    rd_vld_o  : out std_logic
  );
end entity sa_input_buffer;

architecture rtl of sa_input_buffer is
  type t_in_mem is array (0 to G_IN_N - 1) of signed(G_DATA_W - 1 downto 0);
  signal mem_r : t_in_mem := (others => (others => '0'));
begin

  assert (2 ** C_IDX_AW) >= G_IN_N
    report "IC-02 Elaboration Error: 2**C_IDX_AW must be >= G_IN_N"
    severity failure;

  process (clk_i)
    variable v_addr : natural;
  begin
    if rising_edge(clk_i) then
      if rst_n_i = '0' then
        mem_r     <= (others => (others => '0'));
        rd_data_o <= (others => '0');
        rd_vld_o  <= '0';
      else
        if ld_i = '1' then
          mem_r(0) <= x0_data_i;
          if G_IN_N > 1 then
            mem_r(1) <= x1_data_i;
          end if;
        end if;

        if rd_en_i = '1' then
          v_addr := to_integer(rd_addr_i);
          if v_addr < G_IN_N then
            rd_data_o <= mem_r(v_addr);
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
