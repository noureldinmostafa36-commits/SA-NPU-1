--------------------------------------------------------------------------------
-- Project : SA-NPU-1 (Silicon Architects Tiny NPU on FPGA)
-- Module  : sa_types_pkg
-- Task    : ICR-T02
-- Author  : Ahmed Ramadan (AR)
-- Version : v1.0 (Frozen Baseline)
-- Date    : 2026-12-09
-- Purpose : Shared address/index widths and helper functions for SA-NPU-1
--           (Interface Contracts IC-01..IC-12 v1.0). Uses deferred constant
--           for C_IDX_AW so GHDL --std=08 and Quartus Prime compile cleanly
--           with zero elaboration-order warnings.
--------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package sa_types_pkg is
  -- Return the larger of two positive integers (vendor-neutral, VHDL-93/2008 safe).
  function max_positive(a : positive; b : positive) return positive;

  constant C_IN_AW   : positive := 2;  -- Input index width (addresses 0..1)
  constant C_HID_AW  : positive := 2;  -- Hidden neuron index width (addresses 0..3)
  constant C_IDX_AW  : positive;       -- Shared read index width = max(C_IN_AW, C_HID_AW)
  constant C_WADDR_W : positive := 4;  -- Weight ROM address width (12 words: 0..11)
  constant C_BADDR_W : positive := 3;  -- Bias ROM address width (5 words: 0..4)
end package sa_types_pkg;

package body sa_types_pkg is
  function max_positive(a : positive; b : positive) return positive is
  begin
    if a > b then
      return a;
    else
      return b;
    end if;
  end function max_positive;

  constant C_IDX_AW : positive := max_positive(C_IN_AW, C_HID_AW);
end package body sa_types_pkg;
