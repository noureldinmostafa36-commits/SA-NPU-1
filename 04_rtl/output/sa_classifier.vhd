--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_classifier (M-10)
-- Task    : OUT-SB01..SB03
-- Author  : Ahmed Ramadan (AR) (Completing M-10 per Contract IC-10)
-- Version : v01
-- Date    : 2026-12-09
-- Purpose : Output classifier converting final raw INT32 accumulator output
--           into 1-bit XOR class (raw_i > C_THRESHOLD -> '1', else '0') with
--           1-clk registered latency and stable output hold per IC-10.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.sa_params_pkg.all;

entity sa_classifier is
  generic (
    G_ACC_W : positive := 32
  );
  port (
    clk_i       : in  std_logic;
    rst_n_i     : in  std_logic;
    cls_start_i : in  std_logic;
    raw_i       : in  signed(G_ACC_W - 1 downto 0);
    class_o     : out std_logic;
    cls_vld_o   : out std_logic
  );
end entity sa_classifier;

architecture rtl of sa_classifier is
  signal class_r   : std_logic := '0';
  signal cls_vld_r : std_logic := '0';
begin

  assert G_ACC_W = C_THRESHOLD'length
    report "IC-10 Elaboration Error: G_ACC_W must match C_THRESHOLD width (32)"
    severity failure;

  process (clk_i)
  begin
    if rising_edge(clk_i) then
      if rst_n_i = '0' then
        class_r   <= '0';
        cls_vld_r <= '0';
      else
        cls_vld_r <= '0';
        if cls_start_i = '1' then
          if raw_i > resize(C_THRESHOLD, G_ACC_W) then
            class_r <= '1';
          else
            class_r <= '0';
          end if;
          cls_vld_r <= '1';
        end if;
      end if;
    end if;
  end process;

  class_o   <= class_r;
  cls_vld_o <= cls_vld_r;

end architecture rtl;
