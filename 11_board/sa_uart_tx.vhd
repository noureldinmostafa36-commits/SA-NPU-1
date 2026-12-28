--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_uart_tx (Board Wrapper UART Transmitter - 8N1)
-- Task    : BRD-T02 (PC Display Bridge via Onboard CH340 USB-UART PIN_114)
-- Author  : Ahmed Ramadan (AR)
-- Version : v1.0
-- Date    : 2026-12-09
-- Purpose : Vendor-neutral synthesizable 8N1 UART transmitter sending NPU
--           inference telemetry frames from Cyclone IV EP4CE6E22C8N to PC.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity sa_uart_tx is
  generic (
    G_CLK_HZ  : positive := 50_000_000;
    G_BAUD_HZ : positive := 115_200
  );
  port (
    clk_i     : in  std_logic;
    rst_n_i   : in  std_logic;
    tx_start_i: in  std_logic;
    tx_data_i : in  std_logic_vector(7 downto 0);
    tx_busy_o : out std_logic;
    tx_pin_o  : out std_logic
  );
end entity sa_uart_tx;

architecture rtl of sa_uart_tx is
  constant C_CLKS_PER_BIT : positive := G_CLK_HZ / G_BAUD_HZ;

  type t_tx_state is (S_IDLE, S_START_BIT, S_DATA_BITS, S_STOP_BIT);
  signal state_r   : t_tx_state := S_IDLE;
  signal clk_cnt_r : natural range 0 to C_CLKS_PER_BIT - 1 := 0;
  signal bit_idx_r : natural range 0 to 7 := 0;
  signal shreg_r   : std_logic_vector(7 downto 0) := (others => '0');
begin

  process (clk_i)
  begin
    if rising_edge(clk_i) then
      if rst_n_i = '0' then
        state_r   <= S_IDLE;
        clk_cnt_r <= 0;
        bit_idx_r <= 0;
        shreg_r   <= (others => '0');
        tx_busy_o <= '0';
        tx_pin_o  <= '1';
      else
        case state_r is
          when S_IDLE =>
            tx_pin_o  <= '1';
            clk_cnt_r <= 0;
            bit_idx_r <= 0;
            if tx_start_i = '1' then
              shreg_r   <= tx_data_i;
              tx_busy_o <= '1';
              state_r   <= S_START_BIT;
            else
              tx_busy_o <= '0';
            end if;

          when S_START_BIT =>
            tx_pin_o <= '0';
            if clk_cnt_r = C_CLKS_PER_BIT - 1 then
              clk_cnt_r <= 0;
              state_r   <= S_DATA_BITS;
            else
              clk_cnt_r <= clk_cnt_r + 1;
            end if;

          when S_DATA_BITS =>
            tx_pin_o <= shreg_r(bit_idx_r);
            if clk_cnt_r = C_CLKS_PER_BIT - 1 then
              clk_cnt_r <= 0;
              if bit_idx_r = 7 then
                bit_idx_r <= 0;
                state_r   <= S_STOP_BIT;
              else
                bit_idx_r <= bit_idx_r + 1;
              end if;
            else
              clk_cnt_r <= clk_cnt_r + 1;
            end if;

          when S_STOP_BIT =>
            tx_pin_o <= '1';
            if clk_cnt_r = C_CLKS_PER_BIT - 1 then
              clk_cnt_r <= 0;
              tx_busy_o <= '0';
              state_r   <= S_IDLE;
            else
              clk_cnt_r <= clk_cnt_r + 1;
            end if;
        end case;
      end if;
    end if;
  end process;

end architecture rtl;
