--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Tiny Neural Processing Unit on FPGA)
-- Module  : M-07 MAC Unit (sa_accumulator)
-- Task    : MAC-SB02 - Accumulator register INT32
-- Author  : Ahmed Amr (AA)
-- Version : v01
-- Date    : 2026-11-23
-- Purpose : 32-bit signed accumulator register with synchronous active-low
--           reset, clear priority, enable, and sign-extended product addition
--           compliant with Interface Contract IC-07 (v0.3).
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library work;
use work.sa_types_pkg.all;

entity sa_accumulator is
    generic (
        G_DATA_W : positive := 8;   -- Activation & Weight width (INT8)
        G_ACC_W  : positive := 32   -- Accumulator width (INT32) per IC-07
    );
    port (
        clk_i     : in  std_logic;
        rst_n_i   : in  std_logic;
        clr_i     : in  std_logic;
        en_i      : in  std_logic;
        product_i : in  signed(2 * G_DATA_W - 1 downto 0);
        acc_o     : out signed(G_ACC_W - 1 downto 0)
    );
end entity sa_accumulator;

architecture rtl of sa_accumulator is
    constant C_PROD_W : positive := 2 * G_DATA_W;
    signal acc_reg    : signed(G_ACC_W - 1 downto 0) := (others => '0');
begin

    p_acc_reg : process(clk_i)
    begin
        if rising_edge(clk_i) then
            if rst_n_i = '0' then
                -- Synchronous active-low reset inside module (D-05)
                acc_reg <= (others => '0');
            elsif clr_i = '1' then
                -- Clear accumulator for new neuron (priority over en_i per IC-07 R2)
                acc_reg <= (others => '0');
            elsif en_i = '1' then
                -- Sign-extend 16-bit product to 32-bit before adding
                acc_reg <= acc_reg + resize(product_i, G_ACC_W);
            end if;
        end if;
    end process p_acc_reg;

    acc_o <= acc_reg;

end architecture rtl;
