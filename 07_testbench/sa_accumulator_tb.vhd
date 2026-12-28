--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Tiny Neural Processing Unit on FPGA)
-- Module  : M-07 MAC Unit (sa_accumulator_tb)
-- Task    : MAC-SB02 - Unit Testbench for INT32 Accumulator
-- Author  : Ahmed Amr (AA)
-- Version : v01
-- Date    : 2026-11-23
-- Purpose : Self-checking testbench with integer reference model verifying
--           sign-extended accumulation, 4-term sum, clear priority, hold, and reset.
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.finish;

entity sa_accumulator_tb is
end entity sa_accumulator_tb;

architecture sim of sa_accumulator_tb is
    constant C_DATA_W  : positive := 8;
    constant C_ACC_W   : positive := 32;
    constant C_CLK_PER : time     := 10 ns;

    signal clk_i     : std_logic := '0';
    signal rst_n_i   : std_logic := '0';
    signal clr_i     : std_logic := '0';
    signal en_i      : std_logic := '0';
    signal product_i : signed(2 * C_DATA_W - 1 downto 0) := (others => '0');
    signal acc_o     : signed(C_ACC_W - 1 downto 0);
begin

    clk_i <= not clk_i after C_CLK_PER / 2;

    dut : entity work.sa_accumulator
        generic map (
            G_DATA_W => C_DATA_W,
            G_ACC_W  => C_ACC_W
        )
        port map (
            clk_i     => clk_i,
            rst_n_i   => rst_n_i,
            clr_i     => clr_i,
            en_i      => en_i,
            product_i => product_i,
            acc_o     => acc_o
        );

    p_stim : process
        variable v_ref_acc : integer := 0;

        procedure step_and_check(
            constant p_clr  : in std_logic;
            constant p_en   : in std_logic;
            constant p_prod : in integer;
            constant label_str : in string
        ) is
        begin
            clr_i     <= p_clr;
            en_i      <= p_en;
            product_i <= to_signed(p_prod, 2 * C_DATA_W);
            wait until rising_edge(clk_i);
            wait for 1 ns;

            if p_clr = '1' then
                v_ref_acc := 0;
            elsif p_en = '1' then
                v_ref_acc := v_ref_acc + p_prod;
            end if;

            assert to_integer(acc_o) = v_ref_acc
                report "FAIL [" & label_str & "]: Expected=" &
                       integer'image(v_ref_acc) &
                       " | Got=" & integer'image(to_integer(acc_o))
                severity failure;
        end procedure step_and_check;
    begin
        -- 1. Initial synchronous reset (TC-MAC-03)
        rst_n_i   <= '0';
        clr_i     <= '0';
        en_i      <= '1';
        product_i <= to_signed(1234, 2 * C_DATA_W);
        wait until rising_edge(clk_i);
        wait for 1 ns;
        v_ref_acc := 0;
        assert to_integer(acc_o) = 0
            report "FAIL: acc_o not zero on initial reset"
            severity failure;

        rst_n_i <= '1';

        -- 2. Full 4-term accumulation with positive and negative values (sign extension)
        step_and_check('0', '1',  100,   "Term 1 (+100)");
        step_and_check('0', '1', -250,   "Term 2 (-250)");
        step_and_check('0', '1',  16384, "Term 3 (+16384 corner)");
        step_and_check('0', '1', -16256, "Term 4 (-16256 corner)");

        -- 3. Hold behavior when en_i='0' and clr_i='0' (TC-MAC-04)
        step_and_check('0', '0',  9999,  "Hold value");

        -- 4. Clear in the middle of a sequence & priority over en_i (IC-07 R2)
        step_and_check('1', '1',  5000,  "Clear priority over enable");

        -- 5. Back-to-back neuron accumulation
        step_and_check('0', '1',  16129, "Neuron 2 Term 1");
        step_and_check('0', '1',  16384, "Neuron 2 Term 2");

        -- 6. Synchronous reset during operation (TC-MAC-03)
        rst_n_i   <= '0';
        clr_i     <= '0';
        en_i      <= '1';
        product_i <= to_signed(500, 2 * C_DATA_W);
        wait until rising_edge(clk_i);
        wait for 1 ns;
        v_ref_acc := 0;
        assert to_integer(acc_o) = 0
            report "FAIL: acc_o failed to clear on mid-operation reset"
            severity failure;

        rst_n_i <= '1';
        step_and_check('0', '1', -42, "Post-reset negative term");

        report "TEST PASSED" severity note;
        finish;
    end process p_stim;

end architecture sim;
