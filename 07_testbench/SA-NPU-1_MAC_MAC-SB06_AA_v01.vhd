--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Tiny Neural Processing Unit on FPGA)
-- Module  : M-07 MAC Unit (sa_mac_tb)
-- Task    : MAC-SB06 - Comprehensive Testbench with Integer Reference Model
-- Author  : Ahmed Amr (AA)
-- Version : v01
-- Date    : 2026-12-02
-- Purpose : Self-checking testbench comparing sa_mac outputs against an
--           independent pure-integer reference model across zero, +/-1,
--           INT8 min/max corners, 4-term dot products, mid-sequence clear,
--           back-to-back neurons, 32-bit bias saturation limits, XOR 2-4-1
--           layer passes, synchronous reset, and exact 3-clk IC-07 latency.
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.finish;

entity sa_mac_tb is
end entity sa_mac_tb;

architecture sim of sa_mac_tb is
    constant C_DATA_W  : positive := 8;
    constant C_ACC_W   : positive := 32;
    constant C_BIAS_W  : positive := 32;
    constant C_CLK_PER : time     := 10 ns;
    constant C_MAX_INT : integer  := 2147483647;
    constant C_MIN_INT : integer  := -2147483648;

    type t_int_arr is array (natural range <>) of integer;

    function ref_sat_add_int(
        acc_val  : integer;
        bias_val : integer
    ) return integer is
    begin
        if bias_val > 0 and acc_val > C_MAX_INT - bias_val then
            return C_MAX_INT;
        elsif bias_val < 0 and acc_val < C_MIN_INT - bias_val then
            return C_MIN_INT;
        else
            return acc_val + bias_val;
        end if;
    end function ref_sat_add_int;

    signal clk_i        : std_logic := '0';
    signal rst_n_i      : std_logic := '0';
    signal clr_i        : std_logic := '0';
    signal en_i         : std_logic := '0';
    signal a_i          : signed(C_DATA_W - 1 downto 0) := (others => '0');
    signal w_i          : signed(C_DATA_W - 1 downto 0) := (others => '0');
    signal add_bias_i   : std_logic := '0';
    signal bias_i       : signed(C_BIAS_W - 1 downto 0) := (others => '0');
    signal acc_o        : signed(C_ACC_W - 1 downto 0);
    signal result_vld_o : std_logic;
begin
    clk_i <= not clk_i after C_CLK_PER / 2;

    dut : entity work.sa_mac
        generic map (
            G_DATA_W => C_DATA_W,
            G_ACC_W  => C_ACC_W,
            G_BIAS_W => C_BIAS_W
        )
        port map (
            clk_i        => clk_i,
            rst_n_i      => rst_n_i,
            clr_i        => clr_i,
            en_i         => en_i,
            a_i          => a_i,
            w_i          => w_i,
            add_bias_i   => add_bias_i,
            bias_i       => bias_i,
            acc_o        => acc_o,
            result_vld_o => result_vld_o
        );
    p_stim : process
        variable ref_acc   : integer := 0;
        variable exp_final : integer := 0;

        procedure drive_cycle(
            constant p_clr      : in std_logic;
            constant p_en       : in std_logic;
            constant p_add_bias : in std_logic;
            constant p_a        : in integer;
            constant p_w        : in integer;
            constant p_bias     : in integer
        ) is
        begin
            clr_i      <= p_clr;
            en_i       <= p_en;
            add_bias_i <= p_add_bias;
            a_i        <= to_signed(p_a, C_DATA_W);
            w_i        <= to_signed(p_w, C_DATA_W);
            bias_i     <= to_signed(p_bias, C_BIAS_W);
            wait until rising_edge(clk_i);
            wait for 1 ns;
        end procedure drive_cycle;

        procedure check_vld(
            constant exp_vld : in std_logic;
            constant msg     : in string
        ) is
        begin
            assert result_vld_o = exp_vld
                report "FAIL [" & msg & "] result_vld_o mismatch"
                severity failure;
        end procedure check_vld;

        procedure check_result(
            constant exp_val : in integer;
            constant exp_vld : in std_logic;
            constant msg     : in string
        ) is
        begin
            assert to_integer(acc_o) = exp_val
                report "FAIL [" & msg & "] acc_o expected=" &
                       integer'image(exp_val) & " got=" &
                       integer'image(to_integer(acc_o))
                severity failure;
            check_vld(exp_vld, msg);
        end procedure check_result;

        procedure run_and_verify_neuron(
            constant acts       : in t_int_arr;
            constant wgts       : in t_int_arr;
            constant bias_val   : in integer;
            constant sim_clear  : in boolean;
            constant label_name : in string
        ) is
            variable k : integer;
        begin
            ref_acc := 0;
            if not sim_clear then
                drive_cycle('1', '0', '0', 0, 0, 0);
                check_result(0, '0', label_name & " explicit clear");
            end if;

            for k in acts'range loop
                ref_acc := ref_acc + (acts(k) * wgts(k));
                if k = acts'left and sim_clear then
                    if k = acts'right then
                        drive_cycle('1', '1', '1', acts(k), wgts(k), bias_val);
                    else
                        drive_cycle('1', '1', '0', acts(k), wgts(k), bias_val);
                    end if;
                elsif k = acts'right then
                    drive_cycle('0', '1', '1', acts(k), wgts(k), bias_val);
                else
                    drive_cycle('0', '1', '0', acts(k), wgts(k), bias_val);
                end if;
                check_vld('0', label_name & " sample " & integer'image(k));
            end loop;

            exp_final := ref_sat_add_int(ref_acc, bias_val);
            drive_cycle('0', '0', '0', 0, 0, 0);
            check_vld('0', label_name & " latency +1 clk");
            drive_cycle('0', '0', '0', 0, 0, 0);
            check_vld('0', label_name & " latency +2 clk");
            drive_cycle('0', '0', '0', 0, 0, 0);
            check_result(exp_final, '1', label_name & " latency +3 clk final");
        end procedure run_and_verify_neuron;
    begin
        rst_n_i <= '0';
        drive_cycle('0', '1', '1', 45, -12, 999);
        check_result(0, '0', "T01 Synchronous Reset");
        rst_n_i <= '1';

        run_and_verify_neuron((0 => 0), (0 => 0), 0, false, "T02 Zero");
        drive_cycle('0', '0', '0', 0, 0, 0);
        check_vld('0', "T02 result_vld_o pulse deassert +4 clk");

        run_and_verify_neuron((1, -1, -1), (-1, -1, 1), 0, false, "T03 +/-1");
        run_and_verify_neuron((0 => 127), (0 => 127), 0, false, "T04 127*127");
        run_and_verify_neuron((-128, -128), (-128, 127), 0, false, "T05 -128 corners");
        run_and_verify_neuron((10, -20, 35, -15), (5, 4, -2, 6), 250, false, "T06 4-term dot product");
        run_and_verify_neuron((12, -8, 4), (3, 5, -7), -40, true, "T07 Back-to-back Neuron B");

        drive_cycle('0', '1', '0', 64, 64, 0);
        drive_cycle('0', '1', '0', 32, 32, 0);
        drive_cycle('1', '0', '0', 0, 0, 0);
        check_result(0, '0', "T08 Mid-sequence clear");

        run_and_verify_neuron((10, 5), (10, 2), C_MAX_INT, false, "T09 Upper INT32 Saturation");
        run_and_verify_neuron((-10, -5), (10, 2), C_MIN_INT, false, "T10 Lower INT32 Saturation");

        run_and_verify_neuron((127, 0), (64, -64), -3000, false, "T11 XOR Hidden H0");
        run_and_verify_neuron((127, 0), (-64, 64), -3000, true,  "T11 XOR Hidden H1");
        run_and_verify_neuron((127, 0), (48, 48),  -1500, true,  "T11 XOR Hidden H2");
        run_and_verify_neuron((127, 0), (-32, -32), 2000, true,  "T11 XOR Hidden H3");
        run_and_verify_neuron((80, 0, 72, 31), (90, 90, -45, 20), 120, true, "T11 XOR Output Y0");

        drive_cycle('0', '1', '0', 50, 50, 0);
        rst_n_i <= '0';
        drive_cycle('0', '1', '1', 20, 20, 500);
        check_result(0, '0', "T12 Mid-operation Reset");

        report "TEST PASSED" severity note;
        finish;
    end process p_stim;
end architecture sim;
