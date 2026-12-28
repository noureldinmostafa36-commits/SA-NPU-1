#!/usr/bin/env python3
"""
Task: AI-SB05 (Python Integer Golden Model) & AI-SB06 (Test Vector Generator)
Project: SA-NPU-1 (Contract Version v0.3)
Author: MM (Mostafa Mahmoud)
Version: v02

Bit-exact integer model of the XOR MLP (2-4-1). No floating point, no round().
  - Input mapping (IC-01): bit 0 -> C_X_LOW, bit 1 -> C_X_HIGH (INT8)
  - Layer 0 (hidden): 4 neurons, 2 inputs each.
      sum = x0*w0 + x1*w1 (products accumulate, must not wrap)
      acc = saturate_int32(sum + bias)        (IC-07 R6: bias added once, saturating)
      y   = requant(acc) -> clamp(round_half_up(acc*C_M0 >> (31+C_SHIFT)), 0, 127)   (IC-08 R4)
  - Layer 1 (output): 1 neuron, 4 inputs (the INT8 hidden values).
      raw = saturate_int32(sum + bias)        (IC-08 R6: raw = acc, no clamp / no ReLU)
  - Classifier (IC-10): class = 1 when raw > C_THRESHOLD  (working proposal, OI-08).
      The rule is selectable with --threshold-rule {gt,ge} until MI freezes it.

Overflow policy: any accumulator value outside INT32 is saturated exactly like the
hardware and REPORTED (printed + 'overflow' column in the CSV).

Dummy mode is used ONLY with an explicit --dummy flag. Both CSV outputs are
restricted to golden_model/dummy/ so they cannot overwrite real deliverables.
"""

import argparse
import csv
import importlib
from pathlib import Path
import sys

try:
    from pack_params import (
        NUM_BIASES,
        NUM_WEIGHTS,
        get_dummy_parameters,
        parse_quantization_spec,
        parse_signed_hex_file,
        validate_parameters,
    )
except ModuleNotFoundError:
    _script_dir = str(Path(__file__).resolve().parent)
    if _script_dir not in sys.path:
        sys.path.insert(0, _script_dir)
    _pack_params = importlib.import_module("pack_params")
    NUM_BIASES = _pack_params.NUM_BIASES
    NUM_WEIGHTS = _pack_params.NUM_WEIGHTS
    get_dummy_parameters = _pack_params.get_dummy_parameters
    parse_quantization_spec = _pack_params.parse_quantization_spec
    parse_signed_hex_file = _pack_params.parse_signed_hex_file
    validate_parameters = _pack_params.validate_parameters

INT32_MIN = -(1 << 31)
INT32_MAX = (1 << 31) - 1


def sat_int32(value: int) -> tuple[int, bool]:
    """Saturate to signed INT32. Returns (saturated_value, overflowed?)."""
    if value > INT32_MAX:
        return INT32_MAX, True
    if value < INT32_MIN:
        return INT32_MIN, True
    return value, False


def round_half_up_shift(product: int, total_shift: int) -> int:
    """Arithmetic right shift with round-half-up: (product + 2^(n-1)) >> n."""
    if total_shift <= 0:
        return product
    return (product + (1 << (total_shift - 1))) >> total_shift


def requant(acc: int, c_m0: int, c_shift: int) -> int:
    """IC-08 R4: clamp(round_half_up(acc * C_M0 >> (31 + C_SHIFT)), 0, 127). No bias here."""
    if acc <= 0:  # ReLU lower bound (C_M0 is non-negative)
        return 0
    scaled = round_half_up_shift(acc * c_m0, 31 + c_shift)
    return max(0, min(127, scaled))


def classify(raw: int, c_threshold: int, rule: str) -> int:
    """IC-10 classifier. rule 'gt': raw > thr (contract proposal). rule 'ge': raw >= thr."""
    if rule == "gt":
        return 1 if raw > c_threshold else 0
    if rule == "ge":
        return 1 if raw >= c_threshold else 0
    raise ValueError(f"Unknown threshold rule: {rule}")


def run_xor_inference(x0_bit: int, x1_bit: int, params: dict, rule: str = "gt") -> dict:
    """Bit-exact inference for one XOR input pair. Returns every intermediate value."""
    x0 = params["C_X_HIGH"] if x0_bit == 1 else params["C_X_LOW"]
    x1 = params["C_X_HIGH"] if x1_bit == 1 else params["C_X_LOW"]

    weights = params["C_WEIGHTS"]
    biases = params["C_BIASES"]
    overflow_events = []

    # Layer 0 (hidden): weights 0..7 (neuron-major), biases 0..3
    h_products, h_sum, h_acc, h_act = [], [], [], []
    for n in range(4):
        products = [x0 * weights[2 * n], x1 * weights[2 * n + 1]]
        s = sum(products)
        acc, ovf = sat_int32(s + biases[n])
        if ovf:
            overflow_events.append(f"hidden neuron {n}: sum+bias={s + biases[n]} saturated to {acc}")
        h_products.append(products)
        h_sum.append(s)
        h_acc.append(acc)
        h_act.append(requant(acc, params["C_M0"], params["C_SHIFT"]))

    # Layer 1 (output): weights 8..11, bias 4
    out_products = [h_act[n] * weights[8 + n] for n in range(4)]
    out_sum = sum(out_products)
    out_acc, ovf = sat_int32(out_sum + biases[4])
    if ovf:
        overflow_events.append(f"output neuron: sum+bias={out_sum + biases[4]} saturated to {out_acc}")

    result = {
        "x0_bit": x0_bit, "x1_bit": x1_bit,
        "x0_int8": x0, "x1_int8": x1,
        "h0_sum": h_sum[0], "h1_sum": h_sum[1], "h2_sum": h_sum[2], "h3_sum": h_sum[3],
        "h0_acc": h_acc[0], "h1_acc": h_acc[1], "h2_acc": h_acc[2], "h3_acc": h_acc[3],
        "h0_act": h_act[0], "h1_act": h_act[1], "h2_act": h_act[2], "h3_act": h_act[3],
        "out_sum": out_sum, "out_acc": out_acc,
        "y_pred": classify(out_acc, params["C_THRESHOLD"], rule),
        "y_expected": x0_bit ^ x1_bit,
        "overflow": 1 if overflow_events else 0,
        "_overflow_events": overflow_events,
    }
    for n in range(4):
        result[f"h{n}_prod_k0"] = h_products[n][0]
        result[f"h{n}_prod_k1"] = h_products[n][1]
        result[f"h{n}_bias"] = biases[n]
        result[f"h{n}_bias_sum"] = h_acc[n]
    for k, product in enumerate(out_products):
        result[f"out_prod_h{k}"] = product
    result["out_bias"] = biases[4]
    result["out_bias_sum"] = out_acc
    return result


VECTOR_FIELDS = [
    "x0_bit", "x1_bit", "x0_int8", "x1_int8",
    "h0_sum", "h1_sum", "h2_sum", "h3_sum",
    "h0_acc", "h1_acc", "h2_acc", "h3_acc",
    "h0_act", "h1_act", "h2_act", "h3_act",
    "out_sum", "out_acc", "y_pred", "y_expected", "overflow",
]

# Compact 21-column test vectors for consumers that need one row per XOR input.
# h*_sum is the product sum; h*_acc is the saturated product-sum-plus-bias.

GOLDEN_RESULTS_FIELDS = [
    "x0_bit", "x1_bit", "x0_int8", "x1_int8",
    *[f"h{n}_prod_k{k}" for n in range(4) for k in range(2)],
    *[f"h{n}_sum" for n in range(4)],
    *[f"h{n}_bias" for n in range(4)],
    *[f"h{n}_bias_sum" for n in range(4)],
    *[f"h{n}_acc" for n in range(4)],
    *[f"h{n}_act" for n in range(4)],
    *[f"out_prod_h{k}" for k in range(4)],
    "out_sum", "out_bias", "out_bias_sum", "out_acc",
    "y_pred", "y_expected", "overflow",
]


def export_csv(results: list[dict], csv_path: Path, fields: list[str]) -> None:
    csv_path.parent.mkdir(parents=True, exist_ok=True)
    with csv_path.open("w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=fields, extrasaction="ignore")
        writer.writeheader()
        writer.writerows(results)


def dummy_output_path(path: Path, dummy_dir: Path, option_name: str, parser: argparse.ArgumentParser) -> Path:
    """Resolve a dummy output and reject any path outside golden_model/dummy/."""
    resolved_path = path.expanduser().resolve()
    resolved_dummy_dir = dummy_dir.resolve()
    try:
        resolved_path.relative_to(resolved_dummy_dir)
    except ValueError:
        parser.error(
            f"--dummy requires {option_name} to be inside {resolved_dummy_dir}; got {resolved_path}"
        )
    return resolved_path


def self_test() -> None:
    """Small built-in checks: rounding ties, clamps, hand-calculated neuron, threshold rule, saturation."""
    def expect(condition: bool, description: str) -> None:
        if not condition:
            raise RuntimeError(f"[FAIL] self-test: {description}")

    m0, sh = 1 << 30, 6  # factor 2^-7
    expect(requant(63, m0, sh) == 0, "requant below the half tie")
    expect(requant(64, m0, sh) == 1, "requant positive half tie")
    expect(requant(192, m0, sh) == 2, "requant 1.5 tie")
    expect(requant(20000, m0, sh) == 127, "requant upper clamp")
    expect(requant(-5, m0, sh) == 0, "ReLU lower clamp")
    expect(classify(0, 0, "gt") == 0 and classify(0, 0, "ge") == 1, "threshold boundary")
    expect(sat_int32(INT32_MAX + 1) == (INT32_MAX, True), "positive INT32 saturation")
    expect(sat_int32(INT32_MIN - 1) == (INT32_MIN, True), "negative INT32 saturation")
    p = get_dummy_parameters()
    r = run_xor_inference(0, 0, p)
    expect(
        (r["h0_acc"], r["h1_acc"], r["h1_act"], r["h2_act"], r["out_acc"])
        == (-18256, 14256, 111, 8, 7100),
        "hand-calculated dummy neuron trace",
    )
    print("[SELFTEST] all checks passed")


def main() -> int:
    repo_root = Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(description="SA-NPU-1 Integer Golden Model (v02)")
    parser.add_argument("--weights", type=Path, default=repo_root / "06_golden_model" / "weights_int8.hex")
    parser.add_argument("--biases", type=Path, default=repo_root / "06_golden_model" / "biases_int32.hex")
    parser.add_argument("--spec", type=Path, default=repo_root / "06_golden_model" / "quantization_spec.md")
    parser.add_argument("--out-csv", type=Path, default=None,
                        help="test-vector output; dummy mode permits paths only under golden_model/dummy/")
    parser.add_argument("--out-results", type=Path, default=None,
                        help="detailed-results output; dummy mode permits paths only under golden_model/dummy/")
    parser.add_argument("--dummy", action="store_true", help="Explicitly use dummy parameters and isolated dummy outputs")
    parser.add_argument("--threshold-rule", choices=["gt", "ge"], default="gt",
                        help="gt: raw > C_THRESHOLD (IC-10 proposal, default); ge: raw >= C_THRESHOLD")
    parser.add_argument("--selftest", action="store_true", help="Run built-in checks and exit")
    args = parser.parse_args()

    if args.selftest:
        self_test()
        return 0

    if args.dummy:
        print("[INFO] Golden Model in explicit DUMMY mode (output isolated in golden_model/dummy/)...")
        params = get_dummy_parameters()
        dummy_dir = repo_root / "06_golden_model" / "dummy"
        out_csv = dummy_output_path(
            args.out_csv or (dummy_dir / "xor_test_vectors.csv"), dummy_dir, "--out-csv", parser
        )
        out_results = dummy_output_path(
            args.out_results or (dummy_dir / "golden_results.csv"), dummy_dir, "--out-results", parser
        )
    else:
        missing = [str(p) for p in (args.weights, args.biases, args.spec) if not p.exists()]
        if missing:
            raise FileNotFoundError(
                "Cannot run without --dummy because required input file(s) are missing:\n  - "
                + "\n  - ".join(missing)
            )
        print("[INFO] Golden Model loading MI's quantized parameters...")
        params = parse_quantization_spec(args.spec)
        params["C_WEIGHTS"] = parse_signed_hex_file(args.weights, 8, NUM_WEIGHTS)
        params["C_BIASES"] = parse_signed_hex_file(args.biases, 32, NUM_BIASES)
        out_csv = args.out_csv or (repo_root / "06_golden_model" / "xor_test_vectors.csv")
        out_results = args.out_results or (repo_root / "06_golden_model" / "golden_results.csv")

    if out_csv.resolve() == out_results.resolve():
        parser.error("--out-csv and --out-results must name different files")

    validate_parameters(params)

    truth_table = [(0, 0), (0, 1), (1, 0), (1, 1)]
    results = [run_xor_inference(a, b, params, args.threshold_rule) for a, b in truth_table]

    print(f"\n=== XOR Golden Model Results (threshold rule: {args.threshold_rule}) ===")
    wrong = 0
    for r in results:
        ok = r["y_pred"] == r["y_expected"]
        wrong += 0 if ok else 1
        print(
            f"Input=({r['x0_bit']},{r['x1_bit']}) -> Mapped=({r['x0_int8']},{r['x1_int8']}) | "
            f"H_act=[{r['h0_act']}, {r['h1_act']}, {r['h2_act']}, {r['h3_act']}] | "
            f"Out_Acc={r['out_acc']} | Pred={r['y_pred']} (Expected={r['y_expected']}) {'OK' if ok else 'MISMATCH'}"
        )
        for ev in r["_overflow_events"]:
            print(f"   [OVERFLOW] input=({r['x0_bit']},{r['x1_bit']}) {ev}")

    export_csv(results, out_csv, VECTOR_FIELDS)
    export_csv(results, out_results, GOLDEN_RESULTS_FIELDS)
    if wrong:
        print(
            f"\n[FAIL] {wrong}/4 XOR case(s) failed. "
            f"Vectors: {out_csv}; detailed results: {out_results}"
        )
        return 1
    print(f"\n[SUCCESS] 4/4 classes match XOR. Vectors: {out_csv}; detailed results: {out_results}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
