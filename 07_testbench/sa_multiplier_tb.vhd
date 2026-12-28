--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Tiny Neural Processing Unit on FPGA)
-- Module  : M-07 MAC Unit (sa_multiplier_tb)
-- Task    : MAC-SB01 - Unit Testbench for Signed Multiplier
-- Author  : Ahmed Amr (AA)
-- Version : v01
-- Date    : 2026-11-21
-- Purpose : Self-checking testbench with integer reference model verifying
--           zero, +/-1, corner cases (127*127, -128*-128, -128*127), and reset.
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.finish;

entity sa_multiplier_tb is
end entity sa_multiplier_tb;

architecture sim of sa_multiplier_tb is
    constant C_DATA_W  : positive := 8;
    constant C_CLK_PER : time     := 10 ns;

    signal clk_i     : std_logic := '0';
    signal rst_n_i   : std_logic := '0';
    signal a_i       : signed(C_DATA_W - 1 downto 0) := (others => '0');
    signal w_i       : signed(C_DATA_W - 1 downto 0) := (others => '0');
    signal product_o : signed(2 * C_DATA_W - 1 downto 0);
begin

    clk_i <= not clk_i after C_CLK_PER / 2;

    dut : entity work.sa_multiplier
        generic map (
            G_DATA_W => C_DATA_W
        )
        port map (
            clk_i     => clk_i,
            rst_n_i   => rst_n_i,
            a_i       => a_i,
            w_i       => w_i,
            product_o => product_o
        );

    p_stim : process
        procedure verify_mult(constant a_val, w_val : in integer) is
            variable v_ref_product : integer;
        begin
            a_i <= to_signed(a_val, C_DATA_W);
            w_i <= to_signed(w_val, C_DATA_W);
            wait until rising_edge(clk_i);
            wait for 1 ns;

            v_ref_product := a_val * w_val;
            assert to_integer(product_o) = v_ref_product
                report "FAIL: a_i=" & integer'image(a_val) &
                       " * w_i=" & integer'image(w_val) &
                       " | Expected=" & integer'image(v_ref_product) &
                       " | Got=" & integer'image(to_integer(product_o))
                severity failure;
        end procedure verify_mult;
    begin
        rst_n_i <= '0';
        a_i     <= to_signed(42, C_DATA_W);
        w_i     <= to_signed(-10, C_DATA_W);
        wait until rising_edge(clk_i);
        wait for 1 ns;
        assert to_integer(product_o) = 0
            report "FAIL: product_o not cleared during initial reset"
            severity failure;

        rst_n_i <= '1';

        verify_mult(0, 0);
        verify_mult(0, 127);
        verify_mult(-128, 0);

        verify_mult(1, 1);
        verify_mult(-1, 1);
        verify_mult(1, -1);
        verify_mult(-1, -1);

        verify_mult(127, 127);
        verify_mult(-128, -128);
        verify_mult(-128, 127);
        verify_mult(127, -128);

        rst_n_i <= '0';
        a_i     <= to_signed(127, C_DATA_W);
        w_i     <= to_signed(127, C_DATA_W);
        wait until rising_edge(clk_i);
        wait for 1 ns;
        assert to_integer(product_o) = 0
            report "FAIL: product_o failed to clear on mid-operation reset"
            severity failure;

        rst_n_i <= '1';
        verify_mult(-64, 32);

        report "TEST PASSED" severity note;
        finish;
    end process p_stim;

end architecture sim;
