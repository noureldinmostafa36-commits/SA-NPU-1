--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_addr_gen (M-06)
-- Task    : ADDR-SB01..SB05
-- Author  : Nour Eldin (NA) | Quartus Synthesis Fix: Ahmed Ramadan (AR)
-- Version : v02
-- Date    : 2026-12-09
-- Purpose : Generates input/hidden index, weight address, bias address, and
--           last-step flags for 2-4-1 sequence with 1-clk registered outputs
--           per Interface Contract IC-06. Uses max_positive() and standard
--           if/else inside sequential process for 100% Quartus compatibility.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.sa_types_pkg.all;

entity sa_addr_gen is
  generic (
    G_IN_N  : positive := 2;
    G_HID_N : positive := 4;
    G_OUT_N : positive := 1
  );
  port (
    clk_i         : in  std_logic;
    rst_n_i       : in  std_logic;
    clr_i         : in  std_logic;
    step_k_i      : in  std_logic;
    next_neuron_i : in  std_logic;
    next_layer_i  : in  std_logic;
    in_addr_o     : out unsigned(C_IDX_AW - 1 downto 0);
    w_addr_o      : out unsigned(C_WADDR_W - 1 downto 0);
    b_addr_o      : out unsigned(C_BADDR_W - 1 downto 0);
    neuron_idx_o  : out unsigned(C_HID_AW - 1 downto 0);
    layer_idx_o   : out std_logic;
    last_k_o      : out std_logic;
    last_neuron_o : out std_logic;
    last_layer_o  : out std_logic
  );
end entity sa_addr_gen;

architecture rtl of sa_addr_gen is
  constant C_MAX_K : natural := max_positive(G_IN_N, G_HID_N) - 1;
  constant C_MAX_N : natural := max_positive(G_HID_N, G_OUT_N) - 1;

  signal layer_r  : std_logic := '0';
  signal neuron_r : natural range 0 to C_MAX_N := 0;
  signal k_r      : natural range 0 to C_MAX_K := 0;
begin

  assert (2 ** C_IDX_AW) >= max_positive(G_IN_N, G_HID_N) and
         (2 ** C_HID_AW) >= G_HID_N and
         (2 ** C_WADDR_W) >= (G_IN_N * G_HID_N + G_HID_N * G_OUT_N) and
         (2 ** C_BADDR_W) >= (G_HID_N + G_OUT_N)
    report "IC-06 Elaboration Error: Address width too small for network dimensions"
    severity failure;

  process (clk_i)
    variable v_layer  : std_logic;
    variable v_neuron : natural range 0 to C_MAX_N;
    variable v_k      : natural range 0 to C_MAX_K;
    variable v_w_addr : natural;
    variable v_b_addr : natural;
  begin
    if rising_edge(clk_i) then
      if rst_n_i = '0' then
        layer_r      <= '0';
        neuron_r     <= 0;
        k_r          <= 0;
        in_addr_o    <= (others => '0');
        w_addr_o     <= (others => '0');
        b_addr_o     <= (others => '0');
        neuron_idx_o <= (others => '0');
        layer_idx_o  <= '0';
        if G_IN_N = 1 then
          last_k_o <= '1';
        else
          last_k_o <= '0';
        end if;
        if G_HID_N = 1 then
          last_neuron_o <= '1';
        else
          last_neuron_o <= '0';
        end if;
        last_layer_o <= '0';
      else
        v_layer  := layer_r;
        v_neuron := neuron_r;
        v_k      := k_r;

        if clr_i = '1' then
          v_layer  := '0';
          v_neuron := 0;
          v_k      := 0;
        elsif next_layer_i = '1' then
          v_layer  := '1';
          v_neuron := 0;
          v_k      := 0;
        elsif next_neuron_i = '1' then
          if v_layer = '0' then
            if v_neuron < G_HID_N - 1 then
              v_neuron := v_neuron + 1;
              v_k      := 0;
            end if;
          else
            if v_neuron < G_OUT_N - 1 then
              v_neuron := v_neuron + 1;
              v_k      := 0;
            end if;
          end if;
        elsif step_k_i = '1' then
          if v_layer = '0' then
            if v_k < G_IN_N - 1 then
              v_k := v_k + 1;
            end if;
          else
            if v_k < G_HID_N - 1 then
              v_k := v_k + 1;
            end if;
          end if;
        end if;

        layer_r  <= v_layer;
        neuron_r <= v_neuron;
        k_r      <= v_k;

        in_addr_o    <= to_unsigned(v_k, C_IDX_AW);
        neuron_idx_o <= to_unsigned(v_neuron, C_HID_AW);
        layer_idx_o  <= v_layer;
        last_layer_o <= v_layer;

        if v_layer = '0' then
          v_w_addr := v_neuron * G_IN_N + v_k;
          v_b_addr := v_neuron;
          if v_k = (G_IN_N - 1) then
            last_k_o <= '1';
          else
            last_k_o <= '0';
          end if;
          if v_neuron = (G_HID_N - 1) then
            last_neuron_o <= '1';
          else
            last_neuron_o <= '0';
          end if;
        else
          v_w_addr := (G_IN_N * G_HID_N) + v_neuron * G_HID_N + v_k;
          v_b_addr := G_HID_N + v_neuron;
          if v_k = (G_HID_N - 1) then
            last_k_o <= '1';
          else
            last_k_o <= '0';
          end if;
          if v_neuron = (G_OUT_N - 1) then
            last_neuron_o <= '1';
          else
            last_neuron_o <= '0';
          end if;
        end if;

        w_addr_o <= to_unsigned(v_w_addr, C_WADDR_W);
        b_addr_o <= to_unsigned(v_b_addr, C_BADDR_W);
      end if;
    end if;
  end process;

end architecture rtl;
