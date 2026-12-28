--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_addr_gen_tb
-- Task    : ADDR-SB06
-- Author  : Nour Eldin (NA)
-- Version : v01
-- Date    : 2026-11-25
-- Purpose : Self-checking testbench for M-06 sa_addr_gen per IC-06 v0.3.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.sa_types_pkg.all;

entity sa_addr_gen_tb is
end entity sa_addr_gen_tb;

architecture tb of sa_addr_gen_tb is
  constant C_CLK_PERIOD : time := 20 ns;
  signal clk_s         : std_logic := '0';
  signal rst_n_s       : std_logic := '0';
  signal clr_s         : std_logic := '0';
  signal step_k_s      : std_logic := '0';
  signal next_neuron_s : std_logic := '0';
  signal next_layer_s  : std_logic := '0';
  signal in_addr_s     : unsigned(C_IDX_AW - 1 downto 0);
  signal w_addr_s      : unsigned(C_WADDR_W - 1 downto 0);
  signal b_addr_s      : unsigned(C_BADDR_W - 1 downto 0);
  signal neuron_idx_s  : unsigned(C_HID_AW - 1 downto 0);
  signal layer_idx_s   : std_logic;
  signal last_k_s      : std_logic;
  signal last_neuron_s : std_logic;
  signal last_layer_s  : std_logic;
  signal stop_sim      : boolean := false;
begin
  clk_s <= not clk_s after C_CLK_PERIOD / 2 when not stop_sim else '0';

  dut : entity work.sa_addr_gen
    port map (
      clk_i         => clk_s,
      rst_n_i       => rst_n_s,
      clr_i         => clr_s,
      step_k_i      => step_k_s,
      next_neuron_i => next_neuron_s,
      next_layer_i  => next_layer_s,
      in_addr_o     => in_addr_s,
      w_addr_o      => w_addr_s,
      b_addr_o      => b_addr_s,
      neuron_idx_o  => neuron_idx_s,
      layer_idx_o   => layer_idx_s,
      last_k_o      => last_k_s,
      last_neuron_o => last_neuron_s,
      last_layer_o  => last_layer_s
    );

  stim : process
  begin
    rst_n_s <= '0';
    wait for 2 * C_CLK_PERIOD;
    rst_n_s <= '1';
    wait until rising_edge(clk_s);

    -- TC-ADDR-01 & 02: Full 2-4-1 sequence
    for n in 0 to 3 loop
      for k in 0 to 1 loop
        wait for 1 ns;
        assert to_integer(w_addr_s) = n * 2 + k and to_integer(b_addr_s) = n
          report "TC-ADDR-01 FAIL Layer 0" severity failure;
        if k = 1 then
          assert last_k_s = '1' report "TC-ADDR-02 FAIL last_k_o" severity failure;
        end if;
        if n = 3 then
          assert last_neuron_s = '1' report "TC-ADDR-02 FAIL last_neuron_o" severity failure;
        end if;

        if k < 1 then
          step_k_s <= '1';
          wait until rising_edge(clk_s);
          step_k_s <= '0';
        end if;
      end loop;

      if n < 3 then
        next_neuron_s <= '1';
        wait until rising_edge(clk_s);
        next_neuron_s <= '0';
      end if;
    end loop;

    -- Transition to Layer 1
    next_layer_s <= '1';
    wait until rising_edge(clk_s);
    next_layer_s <= '0';

    for k in 0 to 3 loop
      wait for 1 ns;
      assert layer_idx_s = '1' and last_layer_s = '1' and last_neuron_s = '1'
        report "TC-ADDR-01 FAIL Layer 1 flags" severity failure;
      assert to_integer(w_addr_s) = 8 + k and to_integer(b_addr_s) = 4
        report "TC-ADDR-01 FAIL Layer 1 addrs" severity failure;
      if k < 3 then
        step_k_s <= '1';
        wait until rising_edge(clk_s);
        step_k_s <= '0';
      end if;
    end loop;

    -- TC-ADDR-04: Saturation when next_layer_i pulsed again
    next_layer_s <= '1';
    wait until rising_edge(clk_s);
    next_layer_s <= '0';
    wait for 1 ns;
    assert layer_idx_s = '1' and to_integer(w_addr_s) = 8
      report "TC-ADDR-04 FAIL: Wrapped past layer 1" severity failure;

    -- TC-ADDR-03: clr_i mid-sequence
    clr_s <= '1';
    wait until rising_edge(clk_s);
    clr_s <= '0';
    wait for 1 ns;
    assert layer_idx_s = '0' and to_integer(w_addr_s) = 0 and to_integer(b_addr_s) = 0
      report "TC-ADDR-03 FAIL: clr_i did not reset indices" severity failure;

    report "SA_ADDR_GEN_TB: PASS" severity note;
    stop_sim <= true;
    wait;
  end process;
end architecture tb;
