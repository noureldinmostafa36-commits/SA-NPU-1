--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_uart_rx (Board Wrapper UART Receiver - 8N1)
-- Task    : BRD-T02 (PC Command Receiver via Onboard CH340 USB-UART PIN_115)
-- Author  : Ahmed Ramadan (AR)
-- Version : v1.0
-- Date    : 2026-12-09
-- Purpose : Vendor-neutral synthesizable 8N1 UART receiver with 2-FF input
--           synchronizer and mid-bit sampling, allowing the PC GUI to send
--           XOR inputs ('0','1','2','3') directly to the FPGA NPU.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity sa_uart_rx is
  generic (
    G_CLK_HZ  : positive := 50_000_000;
    G_BAUD_HZ : positive := 115_200
  );
  port (
    clk_i     : in  std_logic;
    rst_n_i   : in  std_logic;
    rx_pin_i  : in  std_logic;
    rx_vld_o  : out std_logic;
    rx_data_o : out std_logic_vector(7 downto 0)
  );
end entity sa_uart_rx;

architecture rtl of sa_uart_rx is
  constant C_CLKS_PER_BIT : positive := G_CLK_HZ / G_BAUD_HZ;
  constant C_HALF_BIT     : natural  := C_CLKS_PER_BIT / 2;

  type t_rx_state is (S_IDLE, S_START_BIT, S_DATA_BITS, S_STOP_BIT);
  signal state_r      : t_rx_state := S_IDLE;
  signal rx_ff1_r     : std_logic  := '1';
  signal rx_ff2_r     : std_logic  := '1';
  signal clk_cnt_r    : natural range 0 to C_CLKS_PER_BIT - 1 := 0;
  signal bit_idx_r    : natural range 0 to 7 := 0;
  signal shreg_r      : std_logic_vector(7 downto 0) := (others => '0');
begin

  process (clk_i)
  begin
    if rising_edge(clk_i) then
      if rst_n_i = '0' then
        rx_ff1_r  <= '1';
        rx_ff2_r  <= '1';
        state_r   <= S_IDLE;
        clk_cnt_r <= 0;
        bit_idx_r <= 0;
        shreg_r   <= (others => '0');
        rx_vld_o  <= '0';
        rx_data_o <= (others => '0');
      else
        rx_ff1_r <= rx_pin_i;
        rx_ff2_r <= rx_ff1_r;
        rx_vld_o <= '0';

        case state_r is
          when S_IDLE =>
            clk_cnt_r <= 0;
            bit_idx_r <= 0;
            if rx_ff2_r = '0' then
              state_r <= S_START_BIT;
            end if;

          when S_START_BIT =>
            if clk_cnt_r = C_HALF_BIT then
              if rx_ff2_r = '0' then
                clk_cnt_r <= 0;
                state_r   <= S_DATA_BITS;
              else
                state_r <= S_IDLE;
              end if;
            else
              clk_cnt_r <= clk_cnt_r + 1;
            end if;

          when S_DATA_BITS =>
            if clk_cnt_r = C_CLKS_PER_BIT - 1 then
              clk_cnt_r          <= 0;
              shreg_r(bit_idx_r) <= rx_ff2_r;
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
            if clk_cnt_r = C_CLKS_PER_BIT - 1 then
              clk_cnt_r <= 0;
              state_r   <= S_IDLE;
              if rx_ff2_r = '1' then
                rx_data_o <= shreg_r;
                rx_vld_o  <= '1';
              end if;
            else
              clk_cnt_r <= clk_cnt_r + 1;
            end if;
        end case;
      end if;
    end if;
  end process;

end architecture rtl;
