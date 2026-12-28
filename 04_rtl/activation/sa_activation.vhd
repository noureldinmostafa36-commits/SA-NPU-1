--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_activation (M-08)
-- Task    : ACT-SB01..SB06 (IC-08 R1..R7 + OI-09 50 MHz DSP Timing Fix)
-- Author  : Nour Eldin (NA) | Pipeline & Timing Closure Fix: Ahmed Ramadan (AR)
-- Version : v02
-- Date    : 2026-12-09
-- Purpose : Registered input capture + 4-stage pipelined (RQ1..RQ4) fixed-point
--           requantization with round-half-up, ReLU, INT8 saturation [0,127],
--           and raw INT32 passthrough per Interface Contract IC-08:
--           - Exact 4-clock latency from in_vld_i='1' sampling edge to out_vld_o='1'
--           - Registered multiplier input (acc_s0) + registered product (prod_p1_r)
--             maps cleanly into Cyclone IV 18x18 DSP hardware registers (>100 MHz)
--           - Outputs y_o and raw_o held stable until next out_vld_o or reset (R7).
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.sa_params_pkg.all;

entity sa_activation is
  generic (
    G_ACC_W  : positive := 32;
    G_DATA_W : positive := 8
  );
  port (
    clk_i       : in  std_logic;
    rst_n_i     : in  std_logic;
    in_vld_i    : in  std_logic;
    acc_i       : in  signed(G_ACC_W - 1 downto 0);
    layer_idx_i : in  std_logic;
    y_o         : out signed(G_DATA_W - 1 downto 0);
    raw_o       : out signed(G_ACC_W - 1 downto 0);
    out_vld_o   : out std_logic
  );
end entity sa_activation;

architecture rtl of sa_activation is
  constant C_TOTAL_SHIFT : natural := 31 + C_SHIFT;

  signal vld_s0, vld_p1, vld_p2, vld_p3 : std_logic := '0';
  signal lyr_s0, lyr_p1, lyr_p2, lyr_p3 : std_logic := '0';
  signal acc_s0                         : signed(G_ACC_W - 1 downto 0) := (others => '0');
  signal raw_p1, raw_p2, raw_p3         : signed(G_ACC_W - 1 downto 0) := (others => '0');

  signal prod_p1_r    : signed(63 downto 0) := (others => '0');
  signal rounded_p2_r : signed(63 downto 0) := (others => '0');
  signal shifted_p3_r : signed(63 downto 0) := (others => '0');
begin

  process (clk_i)
    variable v_round_const : signed(63 downto 0);
    variable v_clamped     : signed(G_DATA_W - 1 downto 0);
  begin
    if rising_edge(clk_i) then
      if rst_n_i = '0' then
        vld_s0       <= '0';
        vld_p1       <= '0';
        vld_p2       <= '0';
        vld_p3       <= '0';
        lyr_s0       <= '0';
        lyr_p1       <= '0';
        lyr_p2       <= '0';
        lyr_p3       <= '0';
        acc_s0       <= (others => '0');
        raw_p1       <= (others => '0');
        raw_p2       <= (others => '0');
        raw_p3       <= (others => '0');
        prod_p1_r    <= (others => '0');
        rounded_p2_r <= (others => '0');
        shifted_p3_r <= (others => '0');
        y_o          <= (others => '0');
        raw_o        <= (others => '0');
        out_vld_o    <= '0';
      else
        -- Stage 0 (Edge 0): Dedicated DSP input capture register (IC-08 R3 & OI-09)
        vld_s0 <= in_vld_i;
        if in_vld_i = '1' then
          acc_s0 <= acc_i;
          lyr_s0 <= layer_idx_i;
        end if;

        -- Stage 1 / RQ1 (+1 clk): 32x32 -> 64-bit signed DSP multiplication
        vld_p1 <= vld_s0;
        if vld_s0 = '1' then
          lyr_p1    <= lyr_s0;
          raw_p1    <= acc_s0;
          prod_p1_r <= resize(acc_s0, 32) * resize(C_M0, 32);
        end if;

        -- Stage 2 / RQ2 (+2 clk): Add round-half-up offset 2**(31 + C_SHIFT - 1)
        vld_p2 <= vld_p1;
        lyr_p2 <= lyr_p1;
        raw_p2 <= raw_p1;
        if vld_p1 = '1' then
          if C_TOTAL_SHIFT > 0 then
            v_round_const := shift_left(to_signed(1, 64), C_TOTAL_SHIFT - 1);
          else
            v_round_const := (others => '0');
          end if;
          rounded_p2_r <= prod_p1_r + v_round_const;
        end if;

        -- Stage 3 / RQ3 (+3 clk): Arithmetic right shift by (31 + C_SHIFT)
        vld_p3 <= vld_p2;
        lyr_p3 <= lyr_p2;
        raw_p3 <= raw_p2;
        if vld_p2 = '1' then
          shifted_p3_r <= shift_right(rounded_p2_r, C_TOTAL_SHIFT);
        end if;

        -- Stage 4 / RQ4 (+4 clk): ReLU + Clamp [0, 127] & output valid pulse (IC-08 R1/R4..R7)
        out_vld_o <= vld_p3;
        if vld_p3 = '1' then
          raw_o <= raw_p3;
          if lyr_p3 = '0' then
            if shifted_p3_r <= 0 then
              v_clamped := to_signed(0, G_DATA_W);
            elsif shifted_p3_r > 127 then
              v_clamped := to_signed(127, G_DATA_W);
            else
              v_clamped := resize(shifted_p3_r, G_DATA_W);
            end if;
            y_o <= v_clamped;
          else
            y_o <= (others => '0');
          end if;
        end if;
      end if;
    end if;
  end process;

end architecture rtl;
