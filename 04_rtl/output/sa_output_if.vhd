--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_output_if (M-11)
-- Task    : OUT-SB04
-- Author  : Nour Eldin (NA)
-- Version : v01
-- Date    : 2026-11-25
-- Purpose : Registered output stage driving class, busy, and done LEDs with
--           configurable active polarity per Interface Contract IC-11 v0.3.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity sa_output_if is
  generic (
    G_LED_ACTIVE_LOW : boolean := false
  );
  port (
    clk_i       : in  std_logic;
    rst_n_i     : in  std_logic;
    class_i     : in  std_logic;
    cls_vld_i   : in  std_logic;
    busy_i      : in  std_logic;
    done_i      : in  std_logic;
    led_class_o : out std_logic;
    led_busy_o  : out std_logic;
    led_done_o  : out std_logic
  );
end entity sa_output_if;

architecture rtl of sa_output_if is
  signal class_r : std_logic := '0';
  signal busy_r  : std_logic := '0';
  signal done_r  : std_logic := '0';
begin

  process (clk_i)
  begin
    if rising_edge(clk_i) then
      if rst_n_i = '0' then
        class_r <= '0';
        busy_r  <= '0';
        done_r  <= '0';
      else
        if cls_vld_i = '1' then
          class_r <= class_i;
        end if;
        busy_r <= busy_i;
        done_r <= done_i;
      end if;
    end if;
  end process;

  led_class_o <= not class_r when G_LED_ACTIVE_LOW else class_r;
  led_busy_o  <= not busy_r  when G_LED_ACTIVE_LOW else busy_r;
  led_done_o  <= not done_r  when G_LED_ACTIVE_LOW else done_r;

end architecture rtl;
