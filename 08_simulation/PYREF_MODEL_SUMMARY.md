# SA-NPU-1 — Python Reference Model Summary (NOT the RTL proof)

- This file is produced by `verify_npu_hardware_sim.py`, a Python reference model of the design.
- The official RTL evidence is `GHDL_REGRESSION_SUMMARY.md` (real VHDL on GHDL 4.1).
- Static checks: `1892` contract checks (`check_contracts.py`) + `109` structural port-map checks.
- Model suites: `15 / 15` passed. Core latency 97 clk; board telemetry `C:098`.

```text
[PASS] Official Interface Contracts Verifier (check_contracts.py): 1892/1892 checks PASSED, 0 FAILED
[PASS] All 19 synthesizable RTL VHDL units audited (IEEE.numeric_std clean, Quartus-safe)
[PASS] Verified all 33 hierarchical entity port maps across 19 RTL files & 15 testbenches (0 port mismatches)
[PASS] 01/15 | M-01 sa_input_if      | 3-clk sync, INT8 (0/127) mapping & start-while-busy reject
[PASS] 02/15 | M-02 sa_input_buffer  | 1-clk synchronous load/read & out-of-range guard
[PASS] 03/15 | M-03 sa_weight_mem    | All 12 trained INT8 weights verified 1-clk ROM read
[PASS] 04/15 | M-04 sa_bias_mem      | All 5 trained INT32 biases verified 1-clk ROM read
[PASS] 05/15 | M-05 sa_result_buffer | 4xINT8 hidden bank + INT32 final register verified
[PASS] 06/15 | M-06 sa_addr_gen      | Exact 2-4-1 sequence w_addr=0..11, b_addr=0..4 & flags
[PASS] 07/15 | M-07a sa_multiplier   | Signed INT8xINT8->INT16 (-128*-128=+16384, 127*127=+16129)
[PASS] 08/15 | M-07b sa_accumulator  | INT32 sign-extended accumulate & clr_i priority
[PASS] 09/15 | M-07  sa_mac          | Exact +3 clk latency, bias-only R3 rule & INT32 saturation
[PASS] 10/15 | M-08 sa_activation    | Exact +4 clk Q0.31 requant, 0.5 rounding, ReLU & Golden match
[PASS] 11/15 | M-09 sa_ctrl          | All 16 registered Moore FSM states & IC-09 R1..R11 handshakes
[PASS] 12/15 | M-10 sa_classifier    | Boundary raw_i > 0 (-1, 0 -> '0'; +1 -> '1') & hold
[PASS] 13/15 | M-11 sa_output_if     | Registered LED stage (active-high & active-low polarity)
[PASS] 14/15 | M-12 sa_top           | ST-01..15 4/4 bit-exact Golden match, Latency=97 clk (1.94 us @ 50 MHz)
              -> XOR(0,0) -> H_acc=[-3, 8740, 1, 6633] | H_act=[0, 60, 0, 45] | Out_Raw=-5961 | Class=0 | Latency=97 clk [BIT-EXACT PASS]
              -> XOR(0,1) -> H_acc=[-16132, -23, -11937, 29] | H_act=[0, 0, 0, 0] | Out_Raw=+4074 | Class=1 | Latency=97 clk [BIT-EXACT PASS]
              -> XOR(1,0) -> H_acc=[16126, -23, 11939, 18698] | H_act=[110, 0, 81, 127] | Out_Raw=+6407 | Class=1 | Latency=97 clk [BIT-EXACT PASS]
              -> XOR(1,1) -> H_acc=[-3, -8786, 1, 12094] | H_act=[0, 0, 0, 82] | Out_Raw=-6340 | Class=0 | Latency=97 clk [BIT-EXACT PASS]
[PASS] 15/15 | Board sa_board_top    | Full 8N1 UART RX/TX 16-byte telemetry frames + LED/7-Seg verified
              -> PC Sent '0' -> FPGA UART TX Returned: X:0,0|Y:0|C:098 [ACTIVE-LOW LED3=1 (OFF)]
              -> PC Sent '1' -> FPGA UART TX Returned: X:0,1|Y:1|C:098 [ACTIVE-LOW LED3=0 (ON)]
              -> PC Sent '2' -> FPGA UART TX Returned: X:1,0|Y:1|C:098 [ACTIVE-LOW LED3=0 (ON)]
              -> PC Sent '3' -> FPGA UART TX Returned: X:1,1|Y:0|C:098 [ACTIVE-LOW LED3=1 (OFF)]
```
