--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Tiny Neural Processing Unit on FPGA)
-- Module  : M-07 MAC Unit (sa_mac)
-- Task    : MAC-SB05 (IC-07 R2/R3/R4/R5/R6 Compliant Fix)
-- Author  : Ahmed Amr (AA) | Contract Compliance Fix: Ahmed Ramadan (AR)
-- Version : v02
-- Date    : 2026-12-09
-- Purpose : Complete IC-07 compliant Multiply-Accumulate (MAC) unit:
--           - Registered INT8xINT8->INT16 multiplier (1 embedded DSP)
--           - INT32 accumulator with strict clr_i priority over en_i/add_bias_i (R2)
--           - Dedicated bias injection cycle: add_bias_i='1' adds bias_i with
--             33-bit INT32 saturation and ignores product regardless of en_i (R3)
--           - Exact 3-clock latency from add_bias_i='1' to result_vld_o='1'
--             whether en_i='0' (IC-09 R5 FSM sequence) or en_i='1' (R4/R5).
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library work;
use work.sa_types_pkg.all;

entity sa_mac is
    generic (
        G_DATA_W : positive := 8;
        G_ACC_W  : positive := 32;
        G_BIAS_W : positive := 32
    );
    port (
        clk_i        : in  std_logic;
        rst_n_i      : in  std_logic;
        clr_i        : in  std_logic;
        en_i         : in  std_logic;
        a_i          : in  signed(G_DATA_W - 1 downto 0);
        w_i          : in  signed(G_DATA_W - 1 downto 0);
        add_bias_i   : in  std_logic;
        bias_i       : in  signed(G_BIAS_W - 1 downto 0);
        acc_o        : out signed(G_ACC_W - 1 downto 0);
        result_vld_o : out std_logic
    );
end entity sa_mac;

architecture rtl of sa_mac is
    constant C_ONES_LOW  : signed(G_ACC_W - 2 downto 0) := (others => '1');
    constant C_ZEROS_LOW : signed(G_ACC_W - 2 downto 0) := (others => '0');
    constant C_INT32_MAX : signed(G_ACC_W - 1 downto 0) := '0' & C_ONES_LOW;
    constant C_INT32_MIN : signed(G_ACC_W - 1 downto 0) := '1' & C_ZEROS_LOW;

    function sat_add_32(
        val_a : signed(G_ACC_W - 1 downto 0);
        val_b : signed(G_BIAS_W - 1 downto 0)
    ) return signed is
        variable sum_33    : signed(G_ACC_W downto 0);
        constant C_MAX_EXT : signed(G_ACC_W downto 0) := resize(C_INT32_MAX, G_ACC_W + 1);
        constant C_MIN_EXT : signed(G_ACC_W downto 0) := resize(C_INT32_MIN, G_ACC_W + 1);
    begin
        sum_33 := resize(val_a, G_ACC_W + 1) + resize(val_b, G_ACC_W + 1);
        if sum_33 > C_MAX_EXT then
            return C_INT32_MAX;
        elsif sum_33 < C_MIN_EXT then
            return C_INT32_MIN;
        else
            return sum_33(G_ACC_W - 1 downto 0);
        end if;
    end function sat_add_32;

    signal prod_s         : signed(2 * G_DATA_W - 1 downto 0);
    signal acc_raw_s      : signed(G_ACC_W - 1 downto 0);
    signal prod_en_d1     : std_logic := '0';
    signal bias_en_d1     : std_logic := '0';
    signal bias_d1        : signed(G_BIAS_W - 1 downto 0) := (others => '0');
    signal bias_en_d2     : std_logic := '0';
    signal bias_d2        : signed(G_BIAS_W - 1 downto 0) := (others => '0');
    signal acc_bias_reg   : signed(G_ACC_W - 1 downto 0) := (others => '0');
    signal vld_d3         : std_logic := '0';
    signal acc_o_reg      : signed(G_ACC_W - 1 downto 0) := (others => '0');
    signal result_vld_reg : std_logic := '0';
begin

    u_multiplier : entity work.sa_multiplier
        generic map (
            G_DATA_W => G_DATA_W
        )
        port map (
            clk_i     => clk_i,
            rst_n_i   => rst_n_i,
            a_i       => a_i,
            w_i       => w_i,
            product_o => prod_s
        );

    u_accumulator : entity work.sa_accumulator
        generic map (
            G_DATA_W => G_DATA_W,
            G_ACC_W  => G_ACC_W
        )
        port map (
            clk_i     => clk_i,
            rst_n_i   => rst_n_i,
            clr_i     => clr_i,
            en_i      => prod_en_d1,
            product_i => prod_s,
            acc_o     => acc_raw_s
        );

    p_mac_ctrl : process(clk_i)
    begin
        if rising_edge(clk_i) then
            if rst_n_i = '0' then
                prod_en_d1     <= '0';
                bias_en_d1     <= '0';
                bias_d1        <= (others => '0');
                bias_en_d2     <= '0';
                bias_d2        <= (others => '0');
                acc_bias_reg   <= (others => '0');
                vld_d3         <= '0';
                acc_o_reg      <= (others => '0');
                result_vld_reg <= '0';
            elsif clr_i = '1' then
                -- IC-07 R2: clr_i has strict priority over en_i and add_bias_i
                prod_en_d1     <= '0';
                bias_en_d1     <= '0';
                bias_d1        <= (others => '0');
                bias_en_d2     <= '0';
                bias_d2        <= (others => '0');
                acc_bias_reg   <= (others => '0');
                vld_d3         <= '0';
                acc_o_reg      <= (others => '0');
                result_vld_reg <= '0';
            else
                -- Stage 1 (+1 clk): product accumulate only when en_i='1' and add_bias_i='0' (IC-07 R3)
                prod_en_d1 <= en_i and (not add_bias_i);
                bias_en_d1 <= add_bias_i;
                if add_bias_i = '1' then
                    bias_d1 <= bias_i;
                end if;

                -- Stage 2 (+2 clk): align bias with accumulated sum (works even back-to-back)
                bias_en_d2 <= bias_en_d1;
                bias_d2    <= bias_d1;

                -- Stage 3 (+3 clk internal): saturating INT32 bias addition
                if bias_en_d2 = '1' then
                    acc_bias_reg <= sat_add_32(acc_raw_s, bias_d2);
                    vld_d3       <= '1';
                else
                    vld_d3       <= '0';
                end if;

                -- Stage 4 (Output valid at +3 clk after bias sampling edge, held until next clr_i)
                if vld_d3 = '1' then
                    acc_o_reg <= acc_bias_reg;
                end if;
                result_vld_reg <= vld_d3;
            end if;
        end if;
    end process p_mac_ctrl;

    acc_o        <= acc_o_reg;
    result_vld_o <= result_vld_reg;

end architecture rtl;
