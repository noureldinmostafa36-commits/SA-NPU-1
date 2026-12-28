#!/usr/bin/env python3
"""Pack MI's frozen SA-NPU-1 parameters into sa_params_pkg.vhd.

Task: AI-SB08 (HO-018)
Project: SA-NPU-1 (contract baseline v0.3)
Author: MM (Mostafa Mahmoud)
Version: v01

Normal mode reads the final weights_int8.hex, biases_int32.hex and
quantization_spec.md files supplied by MI. Dummy mode is only for local
experiments and writes its package under golden_model/dummy/ by default.
"""

from __future__ import annotations

import argparse
import re
from pathlib import Path
from typing import Any

NUM_WEIGHTS = 12
NUM_BIASES = 5


def find_repo_root(script_path: Path) -> Path:
    """Find the project root whether this script is in golden_model/ or root."""
    for candidate in (script_path.parent, *script_path.parents):
        if (candidate / "06_golden_model").is_dir() and (candidate / "04_rtl" / "common").is_dir():
            return candidate
    raise FileNotFoundError(
        f"Could not locate SA-NPU-1 root from {script_path}; expected golden_model/ and rtl/packages/."
    )


def parse_signed_hex_file(filepath: Path, bit_width: int, expected_count: int) -> list[int]:
    """Read one unsigned hexadecimal two's-complement word per non-comment line."""
    if not filepath.is_file():
        raise FileNotFoundError(f"Missing required hex file: {filepath}")
    if bit_width <= 0 or bit_width % 4:
        raise ValueError("bit_width must be a positive multiple of 4")

    values: list[int] = []
    modulus = 1 << bit_width
    sign_bit = 1 << (bit_width - 1)
    with filepath.open("r", encoding="utf-8") as stream:
        for line_num, raw_line in enumerate(stream, start=1):
            clean = raw_line.split("#", 1)[0].split("//", 1)[0].strip()
            if not clean:
                continue
            token = clean[2:] if clean.lower().startswith("0x") else clean
            try:
                value = int(token, 16)
            except ValueError as exc:
                raise ValueError(f"{filepath}:{line_num}: invalid hexadecimal word {clean!r}") from exc
            if not 0 <= value < modulus:
                raise ValueError(f"{filepath}:{line_num}: 0x{token} does not fit in {bit_width} bits")
            values.append(value - modulus if value >= sign_bit else value)

    if len(values) != expected_count:
        raise ValueError(f"{filepath}: expected {expected_count} words, found {len(values)}")
    return values


def write_signed_hex_file(filepath: Path, values: list[int], bit_width: int) -> None:
    """Write signed integers as fixed-width, uppercase two's-complement hex."""
    if bit_width <= 0 or bit_width % 4:
        raise ValueError("bit_width must be a positive multiple of 4")
    low, high = -(1 << (bit_width - 1)), (1 << (bit_width - 1)) - 1
    digits = bit_width // 4
    mask = (1 << bit_width) - 1
    filepath.parent.mkdir(parents=True, exist_ok=True)
    with filepath.open("w", encoding="ascii", newline="\n") as stream:
        for index, value in enumerate(values):
            require_int(value, f"value[{index}]")
            if not low <= value <= high:
                raise ValueError(f"value[{index}]={value} does not fit signed {bit_width}-bit range")
            stream.write(f"{value & mask:0{digits}X}\n")


def parse_quantization_spec(spec_path: Path) -> dict[str, int]:
    """Read the five package constants from explicit KEY = INTEGER lines.

    Accepted examples include ``C_M0 = 1073741824`` and Markdown table rows
    such as ``| C_M0 | 1073741824 |``. Each value must be an integer literal.
    """
    if not spec_path.is_file():
        raise FileNotFoundError(f"Missing required quantization spec: {spec_path}")

    keys = ("C_X_LOW", "C_X_HIGH", "C_M0", "C_SHIFT", "C_THRESHOLD")
    parsed: dict[str, int] = {}
    conflicts: list[str] = []
    key_pattern = re.compile(r"^\s*\|?\s*`?(C_[A-Z0-9_]+)`?\s*(?:\||:|=)\s*(.*?)\s*\|?\s*$")

    for line_num, line in enumerate(spec_path.read_text(encoding="utf-8").splitlines(), start=1):
        match = key_pattern.match(line)
        if not match or match.group(1) not in keys:
            continue
        key, value_text = match.groups()
        value_text = value_text.strip().strip("`* ")
        # For a table row, only the next cell is considered; other formats must
        # put the integer immediately after ':' or '='.
        value_text = value_text.split("|", 1)[0].strip().strip("`* ")
        number = re.match(r"^([+-]?\d+)(?:\s|$)", value_text)
        if not number:
            raise ValueError(
                f"{spec_path}:{line_num}: expected an integer immediately after {key}; "
                f"use a line like '{key} = 123'"
            )
        value = int(number.group(1), 10)
        if key in parsed and parsed[key] != value:
            conflicts.append(f"{key}: {parsed[key]} and {value} (line {line_num})")
        parsed[key] = value

    if conflicts:
        raise ValueError("Conflicting values in quantization spec: " + "; ".join(conflicts))
    missing = [key for key in keys if key not in parsed]
    if missing:
        raise ValueError(f"Missing integer value(s) in {spec_path}: {', '.join(missing)}")
    return parsed


def get_dummy_parameters() -> dict[str, Any]:
    """Contract-shaped sample parameters; these are not trained XOR weights."""
    return {
        "C_X_LOW": -127,
        "C_X_HIGH": 127,
        "C_WEIGHTS": [64, 64, -64, -64, 64, -64, -64, 64, 80, 80, -80, -80],
        "C_BIASES": [-2000, -2000, 1000, 1000, -500],
        "C_M0": 1073741824,
        "C_SHIFT": 6,
        "C_THRESHOLD": 0,
    }


def require_int(value: Any, name: str) -> None:
    if isinstance(value, bool) or not isinstance(value, int):
        raise ValueError(f"{name} must be an integer, got {type(value).__name__}")


def validate_parameters(params: dict[str, Any]) -> None:
    """Check widths, counts and signed ranges before generating VHDL."""
    for name in ("C_X_LOW", "C_X_HIGH"):
        value = params[name]
        require_int(value, name)
        if not -128 <= value <= 127:
            raise ValueError(f"{name}={value} is outside signed INT8 range [-128, 127]")
    if params["C_X_LOW"] == params["C_X_HIGH"]:
        raise ValueError("C_X_LOW and C_X_HIGH must differ so input bits remain distinguishable")

    weights = params["C_WEIGHTS"]
    if not isinstance(weights, (list, tuple)) or len(weights) != NUM_WEIGHTS:
        raise ValueError(f"Expected {NUM_WEIGHTS} weights, got {len(weights) if hasattr(weights, '__len__') else 'non-sequence'}")
    for index, value in enumerate(weights):
        require_int(value, f"C_WEIGHTS[{index}]")
        if not -127 <= value <= 127:
            raise ValueError(f"C_WEIGHTS[{index}]={value} is outside symmetric INT8 range [-127, 127]")

    biases = params["C_BIASES"]
    if not isinstance(biases, (list, tuple)) or len(biases) != NUM_BIASES:
        raise ValueError(f"Expected {NUM_BIASES} biases, got {len(biases) if hasattr(biases, '__len__') else 'non-sequence'}")
    for index, value in enumerate(biases):
        require_int(value, f"C_BIASES[{index}]")
        if not -(1 << 31) <= value <= (1 << 31) - 1:
            raise ValueError(f"C_BIASES[{index}]={value} is outside signed INT32 range")

    for name in ("C_M0", "C_SHIFT", "C_THRESHOLD"):
        require_int(params[name], name)
    if not 0 <= params["C_M0"] <= (1 << 31) - 1:
        raise ValueError("C_M0 must fit a non-negative signed INT32")
    if params["C_SHIFT"] < 0:
        raise ValueError("C_SHIFT must be a natural number (>= 0)")
    if not -(1 << 31) <= params["C_THRESHOLD"] <= (1 << 31) - 1:
        raise ValueError("C_THRESHOLD must fit signed INT32")


def render_vhdl_package(params: dict[str, Any]) -> str:
    """Render a deterministic VHDL-2008 package string in frozen contract order."""
    weight_lines = []
    for index, value in enumerate(params["C_WEIGHTS"]):
        comma = "," if index < NUM_WEIGHTS - 1 else ""
        weight_lines.append(f"        {index:2d} => to_signed({value:4d}, 8){comma}")
    bias_lines = []
    for index, value in enumerate(params["C_BIASES"]):
        comma = "," if index < NUM_BIASES - 1 else ""
        bias_lines.append(f"        {index:2d} => to_signed({value:11d}, 32){comma}")

    content = f"""-- Auto-generated by pack_params.py (Task AI-SB08 / HO-018)
-- Project: SA-NPU-1 | Contract Version: v0.3 | Utility Version: v01
-- DO NOT EDIT MANUALLY

library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;
use work.sa_types_pkg.all;

package sa_params_pkg is

    -- XOR input mapping constants (IC-01 / M-01)
    constant C_X_LOW     : signed(7 downto 0)  := to_signed({params['C_X_LOW']}, 8);
    constant C_X_HIGH    : signed(7 downto 0)  := to_signed({params['C_X_HIGH']}, 8);

    -- Array types for weights (IC-03 / M-03) and biases (IC-04 / M-04)
    type t_weights_arr is array (0 to {NUM_WEIGHTS - 1}) of signed(7 downto 0);
    type t_biases_arr  is array (0 to {NUM_BIASES - 1}) of signed(31 downto 0);

    -- Neuron-major quantized weights: 0..7 hidden layer, 8..11 output layer
    constant C_WEIGHTS : t_weights_arr := (
{chr(10).join(weight_lines)}
    );

    -- Accumulator-scale INT32 biases: 0..3 hidden layer, 4 output layer
    constant C_BIASES : t_biases_arr := (
{chr(10).join(bias_lines)}
    );

    -- Requantization parameters (IC-08 / M-08)
    constant C_M0        : signed(31 downto 0) := to_signed({params['C_M0']}, 32);
    constant C_SHIFT     : natural             := {params['C_SHIFT']};

    -- Output classifier threshold (IC-10 / M-10)
    constant C_THRESHOLD : signed(31 downto 0) := to_signed({params['C_THRESHOLD']}, 32);

end package sa_params_pkg;
"""
    return content


def generate_vhdl_package(params: dict[str, Any], output_vhd: Path, *, check_only: bool = False, force: bool = False) -> bool:
    """Write or check sa_params_pkg.vhd safely without silently clobbering manual edits."""
    content = render_vhdl_package(params)
    if output_vhd.exists():
        existing = output_vhd.read_text(encoding="utf-8")
        if existing == content:
            return False  # Already byte-identical
        if check_only:
            raise SystemExit(f"[CHECK FAILED] {output_vhd} differs from packed parameters.")
        if not force:
            raise SystemExit(
                f"[REFUSED] {output_vhd} differs from generated output. "
                "Pass --force to overwrite (prevents accidental loss of manual edits)."
            )
    elif check_only:
        raise SystemExit(f"[CHECK FAILED] {output_vhd} does not exist.")
    output_vhd.parent.mkdir(parents=True, exist_ok=True)
    output_vhd.write_text(content, encoding="utf-8", newline="\n")
    return True


def main() -> None:
    script_path = Path(__file__).resolve()
    repo_root = find_repo_root(script_path)
    parser = argparse.ArgumentParser(description="Pack frozen SA-NPU-1 quantized parameters into sa_params_pkg.vhd")
    parser.add_argument("--weights", type=Path, default=repo_root / "06_golden_model" / "weights_int8.hex")
    parser.add_argument("--biases", type=Path, default=repo_root / "06_golden_model" / "biases_int32.hex")
    parser.add_argument("--spec", type=Path, default=repo_root / "06_golden_model" / "quantization_spec.md")
    parser.add_argument("--out-vhd", type=Path, default=None,
                        help="output package path; default is the project package (normal) or dummy/ (dummy mode)")
    parser.add_argument("--dummy", action="store_true", help="use sample parameters and write outputs under golden_model/dummy/")
    parser.add_argument("--check", action="store_true", help="verify sa_params_pkg.vhd matches without writing")
    parser.add_argument("--force", action="store_true", help="overwrite sa_params_pkg.vhd even if manually modified")
    args = parser.parse_args()

    production_pkg = (repo_root / "04_rtl" / "common" / "sa_params_pkg.vhd").resolve()
    dummy_dir = repo_root / "06_golden_model" / "dummy"
    if args.dummy:
        params = get_dummy_parameters()
        write_signed_hex_file(dummy_dir / "weights_int8.hex", params["C_WEIGHTS"], 8)
        write_signed_hex_file(dummy_dir / "biases_int32.hex", params["C_BIASES"], 32)
        output_vhd = args.out_vhd or (dummy_dir / "sa_params_pkg.vhd")
        if output_vhd.resolve() == production_pkg:
            parser.error("refusing to write dummy parameters to rtl/packages/sa_params_pkg.vhd")
        print("[INFO] DUMMY mode: sample outputs are isolated under golden_model/dummy/")
    else:
        inputs = (args.weights, args.biases, args.spec)
        missing = [str(path) for path in inputs if not path.is_file()]
        if missing:
            parser.error("real mode requires MI's final inputs; missing:\n  - " + "\n  - ".join(missing))
        params = parse_quantization_spec(args.spec)
        params["C_WEIGHTS"] = parse_signed_hex_file(args.weights, 8, NUM_WEIGHTS)
        params["C_BIASES"] = parse_signed_hex_file(args.biases, 32, NUM_BIASES)
        output_vhd = args.out_vhd or production_pkg
        print("[INFO] Loading MI's final quantized parameters...")

    validate_parameters(params)
    wrote = generate_vhdl_package(params, output_vhd, check_only=args.check, force=args.force)
    if args.check or not wrote:
        print(f"[VERIFIED] VHDL package is already up-to-date and byte-identical: {output_vhd}")
    else:
        print(f"[SUCCESS] Generated VHDL package: {output_vhd}")


if __name__ == "__main__":
    main()
