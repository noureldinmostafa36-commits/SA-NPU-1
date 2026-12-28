--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Tiny Neural Processing Unit on FPGA)
-- Module  : M-07 MAC Unit Testbench (sa_mac_tb)
-- Task    : MAC-SB06 (IC-07 R1..R6 & Real XOR Golden Vectors Verification)
-- Author  : Ahmed Amr (AA) | Contract Compliance Update: Ahmed Ramadan (AR)
-- Version : v02
-- Date    : 2026-12-09
-- Purpose : Self-checking testbench verifying sa_mac against IC-07:
--           - Dedicated bias cycle (en_i='0', add_bias_i='1') per IC-09 R5
--           - Product ignored when add_bias_i='1' and en_i='1' (IC-07 R3)
--           - Bias-only injection (TC-MAC-04) & clr_i strict priority (IC-07 R2)
--           - INT8 corners (-128*-128, 127*127), INT32 saturation, mid-op reset
--           - Exact bit-match with real trained XOR Golden Model neurons.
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
    constant C_CLK_PER : time     := 20 ns;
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
            constant gap_before_bias : in boolean;
            constant label_name : in string
        ) is
            variable k : integer;
        begin
            ref_acc := 0;
            -- Clear MAC at least 1 clk before first term (IC-07 R2)
            drive_cycle('1', '0', '0', 0, 0, 0);
            check_result(0, '0', label_name & " explicit clear");

            for k in acts'range loop
                ref_acc := ref_acc + (acts(k) * wgts(k));
                drive_cycle('0', '1', '0', acts(k), wgts(k), 0);
                check_vld('0', label_name & " term " & integer'image(k));
            end loop;

            if gap_before_bias then
                -- Simulates IC-09 R5 cycle C (rd_en_o='1' for bias read)
                drive_cycle('0', '0', '0', 0, 0, 0);
                check_vld('0', label_name & " bias read cycle");
            end if;

            -- Dedicated bias cycle: en_i='0', add_bias_i='1' (IC-09 R5 / IC-07 R3)
            exp_final := ref_sat_add_int(ref_acc, bias_val);
            drive_cycle('0', '0', '1', 99, 99, bias_val);
            check_vld('0', label_name & " bias inject cycle");

            drive_cycle('0', '0', '0', 0, 0, 0);
            check_vld('0', label_name & " latency +1 clk");
            drive_cycle('0', '0', '0', 0, 0, 0);
            check_vld('0', label_name & " latency +2 clk");
            drive_cycle('0', '0', '0', 0, 0, 0);
            check_result(exp_final, '1', label_name & " latency +3 clk final");

            -- Verify acc_o holds after result_vld_o falls (IC-07 R5)
            drive_cycle('0', '0', '0', 0, 0, 0);
            check_result(exp_final, '0', label_name & " hold +4 clk");
        end procedure run_and_verify_neuron;
    begin
        -- T01: Synchronous Reset (TC-MAC-03)
        rst_n_i <= '0';
        drive_cycle('0', '1', '1', 45, -12, 999);
        check_result(0, '0', "T01 Synchronous Reset");
        rst_n_i <= '1';

        -- T02..T06: Corners, back-to-back & FSM-gapped bias cycles (TC-MAC-01/02)
        run_and_verify_neuron((0 => 0), (0 => 0), 0, true, "T02 Zero");
        run_and_verify_neuron((1, -1, -1), (-1, -1, 1), 0, false, "T03 +/-1 back-to-back bias");
        run_and_verify_neuron((0 => 127), (0 => 127), 0, true, "T04 127*127");
        run_and_verify_neuron((-128, -128), (-128, 127), 0, true, "T05 -128 corners");
        run_and_verify_neuron((10, -20, 35, -15), (5, 4, -2, 6), 250, true, "T06 4-term dot product");

        -- T07: TC-MAC-04 Bias add alone + product ignored when en_i='1' & add_bias_i='1'
        drive_cycle('1', '1', '0', 100, 100, 0); -- clr_i priority over en_i!
        check_result(0, '0', "T07 clr_i priority over en_i");
        drive_cycle('0', '1', '1', 127, 127, 4074); -- product 127*127 MUST be ignored!
        drive_cycle('0', '0', '0', 0, 0, 0);
        drive_cycle('0', '0', '0', 0, 0, 0);
        drive_cycle('0', '0', '0', 0, 0, 0);
        check_result(4074, '1', "T07 Bias add alone ignoring product (IC-07 R3)");

        -- T08: Saturation limits
        run_and_verify_neuron((10, 5), (10, 2), C_MAX_INT, true, "T08 Upper INT32 Saturation");
        run_and_verify_neuron((-10, -5), (10, 2), C_MIN_INT, true, "T09 Lower INT32 Saturation");

        -- T10: Real Trained XOR Golden Model Sample (1,0) -> Out_Acc = +6407
        run_and_verify_neuron((127, 0), (127, -127), -3,   true, "T10 Golden (1,0) H0=16126");
        run_and_verify_neuron((127, 0), (-69, -69),  8740, true, "T10 Golden (1,0) H1=-23");
        run_and_verify_neuron((127, 0), (94, -94),   1,    true, "T10 Golden (1,0) H2=11939");
        run_and_verify_neuron((127, 0), (95, -52),   6633, true, "T10 Golden (1,0) H3=18698");
        run_and_verify_neuron((110, 0, 81, 127), (78, -72, 122, -127), 4074, true, "T10 Golden (1,0) Out=6407");

        -- T11: Mid-operation Reset
        drive_cycle('0', '1', '0', 50, 50, 0);
        rst_n_i <= '0';
        drive_cycle('0', '1', '1', 20, 20, 500);
        check_result(0, '0', "T11 Mid-operation Reset");

        report "SA_MAC_TB: TEST PASSED" severity note;
        finish;
    end process p_stim;
end architecture sim;
