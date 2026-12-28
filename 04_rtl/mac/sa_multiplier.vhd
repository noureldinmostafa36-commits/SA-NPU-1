--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Tiny Neural Processing Unit on FPGA)
-- Module  : M-07 MAC Unit (sa_multiplier)
-- Task    : MAC-SB01 - Signed multiplier INT8xINT8->INT16
-- Author  : Ahmed Amr (AA)
-- Version : v01
-- Date    : 2026-11-21
-- Purpose : Signed INT8 x INT8 -> INT16 multiplier with registered output
--           compliant with Interface Contract IC-07 (v0.3) and VHDL-2008.
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library work;
use work.sa_types_pkg.all;

entity sa_multiplier is
    generic (
        G_DATA_W : positive := 8
    );
    port (
        clk_i     : in  std_logic;
        rst_n_i   : in  std_logic;
        a_i       : in  signed(G_DATA_W - 1 downto 0);
        w_i       : in  signed(G_DATA_W - 1 downto 0);
        product_o : out signed(2 * G_DATA_W - 1 downto 0)
    );
end entity sa_multiplier;

architecture rtl of sa_multiplier is
    constant C_PROD_W : positive := 2 * G_DATA_W;
    signal product_reg : signed(C_PROD_W - 1 downto 0) := (others => '0');
begin

    p_mult_reg : process(clk_i)
    begin
        if rising_edge(clk_i) then
            if rst_n_i = '0' then
                product_reg <= (others => '0');
            else
                product_reg <= a_i * w_i;
            end if;
        end if;
    end process p_mult_reg;

    product_o <= product_reg;

end architecture rtl;
