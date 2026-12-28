#!/usr/bin/env bash
set -e

mkdir -p work simulation waveforms

echo "=== 1. Compiling shared packages ==="
ghdl -a --std=08 --workdir=work rtl/common/sa_types_pkg.vhd
ghdl -a --std=08 --workdir=work rtl/common/sa_params_pkg.vhd

run_unit() {
  local mod_code=$1
  local dut_path=$2
  local tb_name=$3
  local test_id=$4

  echo "=== Testing $tb_name ($test_id) ==="
  ghdl -a --std=08 --workdir=work "$dut_path" "testbench/${tb_name}.vhd"
  ghdl -e --std=08 --workdir=work "$tb_name"
  ghdl -r --std=08 --workdir=work "$tb_name" \
    --wave="waveforms/${mod_code}_${test_id}_v01.ghw" \
    --stop-time=10us > "simulation/${mod_code}_${test_id}_v01.log" 2>&1
  cat "simulation/${mod_code}_${test_id}_v01.log"
}

run_unit "INP"   "rtl/input/sa_input_if.vhd"        "sa_input_if_tb"      "TC-INP-ALL"
run_unit "ABUF"  "rtl/input/sa_input_buffer.vhd"    "sa_input_buffer_tb"  "TC-ABUF-ALL"
run_unit "WMEM"  "rtl/memory/sa_weight_mem.vhd"     "sa_weight_mem_tb"    "TC-WMEM-ALL"
run_unit "BMEM"  "rtl/memory/sa_bias_mem.vhd"       "sa_bias_mem_tb"      "TC-BMEM-ALL"
run_unit "RBUF"  "rtl/memory/sa_result_buffer.vhd"    "sa_result_buffer_tb" "TC-RBUF-ALL"
run_unit "ADDR"  "rtl/address/sa_addr_gen.vhd"      "sa_addr_gen_tb"      "TC-ADDR-ALL"
run_unit "ACT"   "rtl/activation/sa_activation.vhd" "sa_activation_tb"    "TC-ACT-ALL"
run_unit "OUTIF" "rtl/output/sa_output_if.vhd"      "sa_output_if_tb"     "TC-OUTIF-ALL"

echo "=========================================="
echo "ALL 8 UNIT TESTBENCHES PASSED SUCCESSFULLY!"
echo "Logs saved in:      simulation/"
echo "Waveforms saved in: waveforms/"
echo "Handoff files in:   handoffs/"
echo "=========================================="
