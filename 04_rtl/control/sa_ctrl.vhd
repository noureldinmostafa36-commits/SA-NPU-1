--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Neural Processing Unit on FPGA)
-- Module  : sa_ctrl (M-09 Control Unit FSM)
-- Task    : CTRL-SB01..SB11
-- Author  : Ahmed Ramadan (AR) (Completing M-09 per Contract IC-09)
-- Version : v01
-- Date    : 2026-12-09
-- Purpose : Registered Moore finite-state machine coordinating all 11 datapath
--           and interface modules for the 2-4-1 sequential XOR NPU:
--           - 16 states (4-bit state_dbg_o, S_IDLE = "0000")
--           - Handshake-driven waits for MAC (mac_vld_i) and Activation (act_vld_i)
--           - Exact 1-clk memory/address scheduling per IC-09 Rules R1..R11.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity sa_ctrl is
  port (
    clk_i         : in  std_logic;
    rst_n_i       : in  std_logic;
    start_i       : in  std_logic;
    in_cap_i      : in  std_logic;
    mac_vld_i     : in  std_logic;
    act_vld_i     : in  std_logic;
    last_k_i      : in  std_logic;
    last_neuron_i : in  std_logic;
    last_layer_i  : in  std_logic;
    ld_in_o       : out std_logic;
    rd_en_o       : out std_logic;
    mac_clr_o     : out std_logic;
    mac_en_o      : out std_logic;
    add_bias_o    : out std_logic;
    act_start_o   : out std_logic;
    wr_hid_en_o   : out std_logic;
    wr_fin_en_o   : out std_logic;
    step_k_o      : out std_logic;
    next_neuron_o : out std_logic;
    next_layer_o  : out std_logic;
    addr_clr_o    : out std_logic;
    cls_start_o   : out std_logic;
    busy_o        : out std_logic;
    done_o        : out std_logic;
    state_dbg_o   : out unsigned(3 downto 0)
  );
end entity sa_ctrl;

architecture rtl of sa_ctrl is
  type t_state is (
    S_IDLE,       -- 0000: Idle, waiting for clean start_i pulse
    S_WAIT_IN,    -- 0001: Clear ADDR & MAC, wait for in_cap_i from M-01
    S_LOAD_IN,    -- 0010: Pulse ld_in_o to latch x0/x1 into M-02 Input Buffer
    S_RD,         -- 0011: Pulse rd_en_o (addresses stable from M-06)
    S_MAC_STEP,   -- 0100: Pulse mac_en_o + step_k_o (when not last_k_i)
    S_MAC_LAST,   -- 0101: Pulse mac_en_o only (last weight of current neuron)
    S_RD_BIAS,    -- 0110: Pulse rd_en_o to read neuron bias from M-04
    S_ADD_BIAS,   -- 0111: Pulse add_bias_o (dedicated bias term cycle)
    S_WAIT_MAC,   -- 1000: Wait on mac_vld_i handshake from M-07
    S_WAIT_ACT,   -- 1001: Wait on act_vld_i handshake from M-08
    S_WR_HID,     -- 1010: Pulse wr_hid_en_o to write INT8 activation to M-05
    S_NEXT,       -- 1011: Pulse mac_clr_o + (next_neuron_o or next_layer_o)
    S_WR_FIN,     -- 1100: Pulse wr_fin_en_o to store raw INT32 output in M-05
    S_CLS_START,  -- 1101: Pulse cls_start_o after fin_o is valid
    S_CLS_WAIT,   -- 1110: Wait 1 clk so M-10 cls_vld_o latches into M-11
    S_DONE        -- 1111: Pulse done_o in final busy_o cycle, then return to S_IDLE
  );

  signal state_r : t_state := S_IDLE;

  function state_to_code(s : t_state) return unsigned is
  begin
    case s is
      when S_IDLE      => return "0000";
      when S_WAIT_IN   => return "0001";
      when S_LOAD_IN   => return "0010";
      when S_RD        => return "0011";
      when S_MAC_STEP  => return "0100";
      when S_MAC_LAST  => return "0101";
      when S_RD_BIAS   => return "0110";
      when S_ADD_BIAS  => return "0111";
      when S_WAIT_MAC  => return "1000";
      when S_WAIT_ACT  => return "1001";
      when S_WR_HID    => return "1010";
      when S_NEXT      => return "1011";
      when S_WR_FIN    => return "1100";
      when S_CLS_START => return "1101";
      when S_CLS_WAIT  => return "1110";
      when S_DONE      => return "1111";
    end case;
  end function state_to_code;

begin

  -- Registered Moore FSM (all outputs driven strictly from flip-flops per IC-09 R1)
  process (clk_i)
  begin
    if rising_edge(clk_i) then
      if rst_n_i = '0' then
        state_r       <= S_IDLE;
        ld_in_o       <= '0';
        rd_en_o       <= '0';
        mac_clr_o     <= '0';
        mac_en_o      <= '0';
        add_bias_o    <= '0';
        act_start_o   <= '0';
        wr_hid_en_o   <= '0';
        wr_fin_en_o   <= '0';
        step_k_o      <= '0';
        next_neuron_o <= '0';
        next_layer_o  <= '0';
        addr_clr_o    <= '0';
        cls_start_o   <= '0';
        busy_o        <= '0';
        done_o        <= '0';
        state_dbg_o   <= "0000";
      else
        -- Default: clear all one-cycle strobes
        ld_in_o       <= '0';
        rd_en_o       <= '0';
        mac_clr_o     <= '0';
        mac_en_o      <= '0';
        add_bias_o    <= '0';
        act_start_o   <= '0';
        wr_hid_en_o   <= '0';
        wr_fin_en_o   <= '0';
        step_k_o      <= '0';
        next_neuron_o <= '0';
        next_layer_o  <= '0';
        addr_clr_o    <= '0';
        cls_start_o   <= '0';
        done_o        <= '0';

        case state_r is
          when S_IDLE =>
            busy_o <= '0';
            if start_i = '1' then
              state_r     <= S_WAIT_IN;
              busy_o      <= '1';
              addr_clr_o  <= '1';
              mac_clr_o   <= '1';
              state_dbg_o <= state_to_code(S_WAIT_IN);
            else
              state_dbg_o <= state_to_code(S_IDLE);
            end if;

          when S_WAIT_IN =>
            busy_o <= '1';
            if in_cap_i = '1' then
              state_r     <= S_LOAD_IN;
              ld_in_o     <= '1';
              state_dbg_o <= state_to_code(S_LOAD_IN);
            end if;

          when S_LOAD_IN =>
            -- IC-09 R3: rd_en_o asserted the cycle AFTER ld_in_o
            state_r     <= S_RD;
            rd_en_o     <= '1';
            state_dbg_o <= state_to_code(S_RD);

          when S_RD =>
            -- IC-09 R4: 1 clk after rd_en_o, data is valid -> accumulate & advance k if not last_k_i
            mac_en_o <= '1';
            if last_k_i = '0' then
              state_r     <= S_MAC_STEP;
              step_k_o    <= '1';
              state_dbg_o <= state_to_code(S_MAC_STEP);
            else
              state_r     <= S_MAC_LAST;
              state_dbg_o <= state_to_code(S_MAC_LAST);
            end if;

          when S_MAC_STEP =>
            -- M-06 updated k on this edge; issue next read
            state_r     <= S_RD;
            rd_en_o     <= '1';
            state_dbg_o <= state_to_code(S_RD);

          when S_MAC_LAST =>
            -- IC-09 R5 Cycle C: read bias for current neuron
            state_r     <= S_RD_BIAS;
            rd_en_o     <= '1';
            state_dbg_o <= state_to_code(S_RD_BIAS);

          when S_RD_BIAS =>
            -- IC-09 R5 Cycle C+1: bias data valid -> inject bias term (mac_en_o = '0')
            state_r     <= S_ADD_BIAS;
            add_bias_o  <= '1';
            state_dbg_o <= state_to_code(S_ADD_BIAS);

          when S_ADD_BIAS =>
            state_r     <= S_WAIT_MAC;
            state_dbg_o <= state_to_code(S_WAIT_MAC);

          when S_WAIT_MAC =>
            -- IC-09 R6: wait for mac_vld_i handshake (no fixed cycle count)
            if mac_vld_i = '1' then
              state_r     <= S_WAIT_ACT;
              act_start_o <= '1'; -- diagnostic pulse (open in sa_top per OI-01)
              state_dbg_o <= state_to_code(S_WAIT_ACT);
            end if;

          when S_WAIT_ACT =>
            -- IC-09 R7 & R8: wait for act_vld_i handshake
            if act_vld_i = '1' then
              if last_layer_i = '0' then
                state_r     <= S_WR_HID;
                wr_hid_en_o <= '1';
                state_dbg_o <= state_to_code(S_WR_HID);
              else
                state_r     <= S_WR_FIN;
                wr_fin_en_o <= '1';
                state_dbg_o <= state_to_code(S_WR_FIN);
              end if;
            end if;

          when S_WR_HID =>
            -- IC-09 R7: after writing hidden neuron, clear MAC and advance neuron/layer
            state_r   <= S_NEXT;
            mac_clr_o <= '1';
            if last_neuron_i = '0' then
              next_neuron_o <= '1';
            else
              next_layer_o  <= '1';
            end if;
            state_dbg_o <= state_to_code(S_NEXT);

          when S_NEXT =>
            -- M-06 new addresses are now registered and stable -> start next neuron read
            state_r     <= S_RD;
            rd_en_o     <= '1';
            state_dbg_o <= state_to_code(S_RD);

          when S_WR_FIN =>
            -- IC-09 R8: fin_o is now latched in M-05 -> trigger classifier
            state_r     <= S_CLS_START;
            cls_start_o <= '1';
            state_dbg_o <= state_to_code(S_CLS_START);

          when S_CLS_START =>
            -- Wait 1 clk for M-10 to register class_o and pulse cls_vld_o
            state_r     <= S_CLS_WAIT;
            state_dbg_o <= state_to_code(S_CLS_WAIT);

          when S_CLS_WAIT =>
            -- M-11 latches class_o on this edge; pulse done_o in final busy cycle (IC-09 R8)
            state_r     <= S_DONE;
            done_o      <= '1';
            busy_o      <= '1';
            state_dbg_o <= state_to_code(S_DONE);

          when S_DONE =>
            -- Inference complete: busy_o and done_o fall to '0', return to S_IDLE
            state_r     <= S_IDLE;
            busy_o      <= '0';
            state_dbg_o <= state_to_code(S_IDLE);
        end case;
      end if;
    end if;
  end process;

end architecture rtl;
