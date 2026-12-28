# SA-NPU-1

SA-NPU-1 is a VHDL-2008 neural-processing-unit project for a quantized 2-4-1 XOR network, targeted at an Intel/Altera Cyclone IV E FPGA. The source archive (`SA-NPU-1_Source.zip`) is not attached to this repository yet; the build and simulation steps below describe the extracted archive.

The implementation is a **single-MAC sequential datapath**, time-multiplexed across the network and controlled by a registered 16-state Moore FSM. It is not a systolic array of processing elements. The implementation uses INT8 weights and activations, an INT16 product, an INT32 accumulator/bias path, fixed-point requantization, and ReLU activation.

## Architecture

The core is organized as input synchronization/interface, input buffer, weight and bias memories, result buffer, address generator, multiply-accumulate unit, activation/requantization unit, control FSM, classifier, output interface, and top-level integration. The board wrapper adds button handling, LEDs, seven-segment output, and UART telemetry. Interface contracts IC-01 through IC-12 are included in the source bundle.

## Noureldin's documented contribution

His documented work covers the input interface and buffer, weight and bias memories, result buffer, address generator, activation/requantization, and output interface, plus self-checking testbenches for these modules. The activation testbench header also credits Ahmed Ramadan with a golden-vector and latency fix.

## Simulate and check contracts

Requirements: Python 3 and GHDL with VHDL-2008 support.

From the extracted `SA-NPU-1` directory, run the regression script:

```bash
python3 08_simulation/run_full_regression.py
```

The script compiles the RTL in `08_simulation/compile_order.txt`, runs the unit, top-level, and board-wrapper testbenches, and writes logs and waveforms into `08_simulation/` and `09_waveforms/`.

For the interface-contract consistency check:

```bash
cd 03_contracts
python3 check_contracts.py
```

The testbenches cover input synchronization and buffering, weight/bias memories, result buffering, address generation, multiplier/accumulator/MAC, activation and requantization, controller, classifier, output interface, top-level XOR inference, and board UART behavior.

The checked-in regression summary reports 19/19 RTL units compiled, 15/15 self-checking testbenches passed, and 97-cycle core inference at 50 MHz. I ran the contract checker locally: 49 connections, 123 ports, 1,892 checks passed. The GHDL results are recorded in the archive and were not independently rerun here because GHDL is not installed.

## Hardware status and scope

The repository includes the board wrapper and Quartus project settings. Quartus synthesis and a physical-board run were not completed because the target board was unavailable. The reported cycle counts come from simulation, not hardware measurement. This is an educational FPGA project, not a medical product.

## Public bundle contents

The source ZIP includes RTL, testbenches, interface contracts, golden-model and quantization sources, simulation scripts with the checked-in regression summary, and board wrapper files. Waveform dumps (`.ghw`/`.vcd`) and the per-test simulation logs are not shipped because of their size; running the regression script regenerates them in `08_simulation/` and `09_waveforms/`. Team planning sheets, member-specific PDFs, reports and slides that list teammates' names or student IDs were excluded. Build caches and generated Python bytecode were also left out.
