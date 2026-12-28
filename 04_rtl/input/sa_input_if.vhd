--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_input_if (M-01)
-- Task    : INPUT-SB01, INPUT-SB02, INPUT-SB03, INPUT-SB04
-- Author  : Nour Eldin (NA)
-- Version : v01
-- Date    : 2026-11-25
-- Purpose : 2-FF synchronizer for x0_i, x1_i, start_i, edge detector (3 clk
--           to start_o), optional debounce, INT8 mapping via C_X_LOW/C_X_HIGH,
--           and busy check per Interface Contract IC-01 v0.3.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.sa_params_pkg.all;

entity sa_input_if is
  generic (
    G_DATA_W      : positive := 8;
    G_CLK_HZ      : positive := 50_000_000;
    G_DEBOUNCE_EN : boolean  := false;
    G_DEBOUNCE_MS : positive := 10
  );
  port (
    clk_i       : in  std_logic;
    rst_n_i     : in  std_logic;
    x0_i        : in  std_logic;
    x1_i        : in  std_logic;
    start_i     : in  std_logic;
    busy_i      : in  std_logic;
    in_vld_o    : out std_logic;
    x0_o        : out signed(G_DATA_W - 1 downto 0);
    x1_o        : out signed(G_DATA_W - 1 downto 0);
    start_o     : out std_logic;
    start_err_o : out std_logic
  );
end entity sa_input_if;

architecture rtl of sa_input_if is
  constant C_DB_MAX : natural := (G_CLK_HZ / 1000) * G_DEBOUNCE_MS;

  signal x0_ff1_r, x0_ff2_r       : std_logic := '0';
  signal x1_ff1_r, x1_ff2_r       : std_logic := '0';
  signal start_ff1_r, start_ff2_r : std_logic := '0';
  signal start_prev_r             : std_logic := '0';
  signal db_cnt_r                 : natural range 0 to C_DB_MAX := 0;
  signal start_clean_r            : std_logic := '0';
  signal start_dly_r              : std_logic := '0';
  signal pulse_w                  : std_logic;
  signal cap_pending_r            : std_logic := '0';
begin

  assert G_DATA_W = C_X_HIGH'length and G_DATA_W = C_X_LOW'length
    report "IC-01 Elaboration Error: G_DATA_W must match C_X_HIGH/C_X_LOW length (8)"
    severity failure;

  process (clk_i)
  begin
    if rising_edge(clk_i) then
      if rst_n_i = '0' then
        x0_ff1_r      <= '0';
        x0_ff2_r      <= '0';
        x1_ff1_r      <= '0';
        x1_ff2_r      <= '0';
        start_ff1_r   <= '0';
        start_ff2_r   <= '0';
        start_prev_r  <= '0';
        db_cnt_r      <= 0;
        start_clean_r <= '0';
        start_dly_r   <= '0';
      else
        x0_ff1_r    <= x0_i;
        x0_ff2_r    <= x0_ff1_r;
        x1_ff1_r    <= x1_i;
        x1_ff2_r    <= x1_ff1_r;
        start_ff1_r <= start_i;
        start_ff2_r <= start_ff1_r;

        if not G_DEBOUNCE_EN then
          start_prev_r <= start_ff2_r;
        else
          if start_ff2_r = start_clean_r then
            db_cnt_r <= 0;
          elsif db_cnt_r = C_DB_MAX then
            start_clean_r <= start_ff2_r;
            db_cnt_r      <= 0;
          else
            db_cnt_r <= db_cnt_r + 1;
          end if;
          start_dly_r <= start_clean_r;
        end if;
      end if;
    end if;
  end process;

  pulse_w <= (start_ff2_r and not start_prev_r) when not G_DEBOUNCE_EN else
             (start_clean_r and not start_dly_r);

  process (clk_i)
  begin
    if rising_edge(clk_i) then
      if rst_n_i = '0' then
        x0_o          <= (others => '0');
        x1_o          <= (others => '0');
        in_vld_o      <= '0';
        start_o       <= '0';
        start_err_o   <= '0';
        cap_pending_r <= '0';
      else
        start_o       <= '0';
        start_err_o   <= '0';
        in_vld_o      <= cap_pending_r;
        cap_pending_r <= '0';

        if pulse_w = '1' then
          if busy_i = '1' then
            start_err_o <= '1';
          else
            if x0_ff2_r = '1' then
              x0_o <= C_X_HIGH;
            else
              x0_o <= C_X_LOW;
            end if;

            if x1_ff2_r = '1' then
              x1_o <= C_X_HIGH;
            else
              x1_o <= C_X_LOW;
            end if;

            start_o       <= '1';
            cap_pending_r <= '1';
          end if;
        end if;
      end if;
    end if;
  end process;

end architecture rtl;
