# SA-NPU-1 — Official GHDL VHDL-2008 Regression Summary

- **Date:** 2026-12-10
- **VHDL Simulator:** `GHDL 4.1.0 (4.0.0.r39.g7188e92cf) [Dunoon edition]` (`--std=08`)
- **Interface Contract Checks (`03_contracts/check_contracts.py`):** `1,892 / 1,892 PASSED (0 FAILED)`
- **RTL Design Units Compiled:** `19 / 19 PASSED`
- **Self-Checking VHDL Testbenches:** `15 / 15 PASSED (0 FAILED)`
- **Measured Latencies (GHDL-Verified):**
  - NPU Core (`sa_top`): **`97` clock cycles** (`1.94 µs` @ `50 MHz`)
  - Board UART Telemetry (`sa_board_top`): **`C:098` (`98` clock cycles = `1.96 µs`)**, comprising `97` core clocks + `1` clock for registered `core_start_r` launch in `sa_board_top`.
- **GHDL-Generated Waveform (VCD):** `03_Simulation_And_Self_Test/SA_TOP_Waveform.vcd` (also saved at `09_waveforms/SA_TOP_VER-SYS-ALL_GHDL.vcd` in full repo)

## Testbench Execution Log Summary
```text
  [PASS] INP    | sa_input_if_tb         -> INP_TC-INP-ALL_v02.log
         07_testbench/sa_input_if_tb.vhd:116:5:@1992ns:(report note): SA_INPUT_IF_TB: PASS
  [PASS] ABUF   | sa_input_buffer_tb     -> ABUF_TC-ABUF-ALL_v02.log
         07_testbench/sa_input_buffer_tb.vhd:89:5:@151ns:(report note): SA_INPUT_BUFFER_TB: PASS
  [PASS] WMEM   | sa_weight_mem_tb       -> WMEM_TC-WMEM-ALL_v02.log
         07_testbench/sa_weight_mem_tb.vhd:74:5:@391ns:(report note): SA_WEIGHT_MEM_TB: PASS (12/12 words matched)
  [PASS] BMEM   | sa_bias_mem_tb         -> BMEM_TC-BMEM-ALL_v02.log
         07_testbench/sa_bias_mem_tb.vhd:67:5:@211ns:(report note): SA_BIAS_MEM_TB: PASS (5/5 words matched)
  [PASS] RBUF   | sa_result_buffer_tb    -> RBUF_TC-RBUF-ALL_v02.log
         07_testbench/sa_result_buffer_tb.vhd:83:5:@211ns:(report note): SA_RESULT_BUFFER_TB: PASS
  [PASS] ADDR   | sa_addr_gen_tb         -> ADDR_TC-ADDR-ALL_v02.log
         07_testbench/sa_addr_gen_tb.vhd:124:5:@311ns:(report note): SA_ADDR_GEN_TB: PASS
  [PASS] MULT   | sa_multiplier_tb       -> MULT_MAC-SB01_v02.log
         07_testbench/sa_multiplier_tb.vhd:100:9:@136ns:(report note): TEST PASSED
  [PASS] ACC    | sa_accumulator_tb      -> ACC_MAC-SB02_v02.log
         07_testbench/sa_accumulator_tb.vhd:123:9:@106ns:(report note): TEST PASSED
  [PASS] MAC    | sa_mac_tb              -> MAC_MAC-SB06_v02.log
         07_testbench/sa_mac_tb.vhd:208:9:@2351ns:(report note): SA_MAC_TB: TEST PASSED
  [PASS] ACT    | sa_activation_tb       -> ACT_TC-ACT-ALL_v02.log
         07_testbench/sa_activation_tb.vhd:151:5:@2371ns:(report note): SA_ACTIVATION_TB: PASS
  [PASS] CTRL   | sa_ctrl_tb             -> CTRL_TC-CTRL-ALL_v02.log
         07_testbench/sa_ctrl_tb.vhd:225:5:@3671ns:(report note): SA_CTRL_TB: PASS
  [PASS] CLS    | sa_classifier_tb       -> CLS_TC-CLS-ALL_v02.log
         07_testbench/sa_classifier_tb.vhd:87:5:@311ns:(report note): SA_CLASSIFIER_TB: PASS
  [PASS] OUTIF  | sa_output_if_tb        -> OUTIF_TC-OUTIF-ALL_v02.log
         07_testbench/sa_output_if_tb.vhd:87:5:@91ns:(report note): SA_OUTPUT_IF_TB: PASS
  [PASS] TOP    | sa_top_tb              -> TOP_VER-SYS-ALL_v02.log
         07_testbench/sa_top_tb.vhd:195:9:@2131ns:(report note): XOR('0','0') -> H_act=[0,60,0,45] Raw=-5961 Class='0' Latency=97 clk [BIT-EXACT PASS]
         07_testbench/sa_top_tb.vhd:195:9:@4151ns:(report note): XOR('0','1') -> H_act=[0,0,0,0] Raw=4074 Class='1' Latency=97 clk [BIT-EXACT PASS]
         07_testbench/sa_top_tb.vhd:195:9:@6171ns:(report note): XOR('1','0') -> H_act=[110,0,81,127] Raw=6407 Class='1' Latency=97 clk [BIT-EXACT PASS]
         07_testbench/sa_top_tb.vhd:195:9:@8191ns:(report note): XOR('1','1') -> H_act=[0,0,0,82] Raw=-6340 Class='0' Latency=97 clk [BIT-EXACT PASS]
         07_testbench/sa_top_tb.vhd:246:5:@48811ns:(report note): ST-06 PASS: 20/20 back-to-back inferences bit-exact without reset!
         07_testbench/sa_top_tb.vhd:195:9:@51411ns:(report note): XOR('1','0') -> H_act=[110,0,81,127] Raw=6407 Class='1' Latency=97 clk [BIT-EXACT PASS]
         07_testbench/sa_top_tb.vhd:195:9:@53431ns:(report note): XOR('1','1') -> H_act=[0,0,0,82] Raw=-6340 Class='0' Latency=97 clk [BIT-EXACT PASS]
         07_testbench/sa_top_tb.vhd:271:5:@53451ns:(report note): SA_TOP_TB: ALL SYSTEM TESTS (ST-01..ST-15) PASSED BIT-EXACT (100%)
  [PASS] BOARD  | sa_board_top_tb        -> BOARD_BRD-UART-ALL_v02.log
         07_testbench/sa_board_top_tb.vhd:102:5:@37210ns:(report note): PC Received UART Telemetry [0]: X:0,0|Y:0|C:098
         07_testbench/sa_board_top_tb.vhd:108:5:@74130ns:(report note): PC Received UART Telemetry [1]: X:0,1|Y:1|C:098
         07_testbench/sa_board_top_tb.vhd:114:5:@111050ns:(report note): PC Received UART Telemetry [2]: X:1,0|Y:1|C:098
         07_testbench/sa_board_top_tb.vhd:120:5:@147970ns:(report note): PC Received UART Telemetry [3]: X:1,1|Y:0|C:098
         07_testbench/sa_board_top_tb.vhd:133:5:@183350ns:(report note): PC Received Pushbutton Telemetry: X:0,1|Y:1|C:098
         07_testbench/sa_board_top_tb.vhd:138:5:@183350ns:(report note): SA_BOARD_TOP_TB: PC UART + LED + PUSHBUTTON DEMO PASSED (100%)
```
