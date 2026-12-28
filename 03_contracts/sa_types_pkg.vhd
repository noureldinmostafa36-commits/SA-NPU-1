-- sa_types_pkg.vhd
-- Shared address and memory widths for SA-NPU-1 (contracts v0.3).
-- Compile with: ghdl -a --std=08 sa_types_pkg.vhd

library ieee;
use ieee.numeric_std.all;

package sa_types_pkg is
  -- Return the larger of two positive widths.
  function max_positive(a : positive; b : positive) return positive;

  constant C_IN_AW   : positive := 2;  -- input index width
  constant C_HID_AW  : positive := 2;  -- hidden index width
  constant C_IDX_AW  : positive := max_positive(C_IN_AW, C_HID_AW);
  constant C_WADDR_W : positive := 4;  -- weight address width (12 words)
  constant C_BADDR_W : positive := 3;  -- bias address width (5 words)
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
end package body sa_types_pkg;
