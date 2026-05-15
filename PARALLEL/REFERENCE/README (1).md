# Parallel Parameterized 2D Convolution Accelerator in SystemVerilog

## Overview

This project implements a parallel 2D convolution accelerator in SystemVerilog. It is an expanded version of the single-MAC convolution design, using four parallel MAC datapaths to compute multiple adjacent output columns in the same convolution pass.

The design accepts input data through an AXI-Stream-style input interface, stores the input matrix, kernel weights, and bias in internal memories, performs signed multiply-accumulate operations over a sliding convolution window, and streams the final output values through an output FIFO.

This version is designed to improve throughput by processing up to four output pixels in parallel using `NUM_MACS = 4`.

## Key Features

- Parameterized input width, matrix size, and maximum kernel size
- Four parallel MAC datapaths
- Four replicated input memories and four replicated weight memories to support parallel reads
- AXI-Stream-style input and output handshaking
- Supports reusing previously loaded kernel weights and bias
- FSM-based input loading, convolution control, and output writeback
- Pipelined signed multiply-accumulate datapath using a 4-stage DesignWare multiplier
- Output FIFO with valid/ready behavior
- Synthesis scripts and synthesis report files included

## Top-Level Module

The top-level module is:

```systemverilog
Conv
```

Main parameters:

```systemverilog
parameter INW      = 18;
parameter R        = 9;
parameter C        = 8;
parameter MAXK     = 5;
parameter NUM_MACS = 4;
```

Where:

- `INW` is the signed input data width.
- `R` is the number of input matrix rows.
- `C` is the number of input matrix columns.
- `MAXK` is the maximum supported kernel size.
- `NUM_MACS` is the number of parallel MAC engines. In this version it is set to 4.

For a selected runtime kernel size `K`, the output dimensions are:

```text
Rout = R - K + 1
Cout = C - K + 1
```

## Design Idea

The serial version computes one output pixel at a time. This parallel version computes up to four output pixels from the same output row at the same time.

For a given output row `r` and starting column `c`, the four MAC engines compute:

```text
MAC0 -> output[r][c + 0]
MAC1 -> output[r][c + 1]
MAC2 -> output[r][c + 2]
MAC3 -> output[r][c + 3]
```

The controller increments the output column by `NUM_MACS` after each group of parallel outputs. If fewer than four columns remain at the end of a row, the `macs_active` signals disable the unused MAC outputs.

## Architecture

```text
Input AXI-Stream
       |
       v
+-----------------------------+
|        input_mems           |
|                             |
|  4 replicated W memories    |
|  4 replicated X memories    |
|  bias and K registers       |
+-------------+---------------+
              |
              | X_data[0:3], W_data[0:3], B, K
              v
+-----------------------------+
|            Conv             |
|  FSM and sliding-window     |
|  address generation         |
|  r/c/i/j loop control       |
+-------------+---------------+
              |
              | 4 parallel input pairs
              v
+-----------------------------+
|       mac_array[0:3]        |
|  4 x mac_pipe instances     |
|  signed multiply-accumulate |
+-------------+---------------+
              |
              | selected MAC result
              v
+-----------------------------+
|          fifo_out           |
|  output buffering and       |
|  valid/ready stream output  |
+-------------+---------------+
              |
              v
Output AXI-Stream
```

## Module Descriptions

### `conv.sv`

Top-level parallel convolution accelerator.

Responsibilities:

- Instantiates `input_mems`, four `mac_pipe` instances, and `fifo_out`
- Tracks the output row `r`, output column `c`, kernel row `i`, and kernel column `j`
- Generates four input-memory read addresses per cycle
- Generates four weight-memory read addresses per cycle
- Enables only the active MACs when fewer than four output columns remain
- Initializes each MAC accumulator with the bias value at the start of an output-pixel computation
- Waits for memory latency and MAC pipeline latency
- Serializes the four MAC results into the output FIFO

The main computation is:

```text
output[r][c+n] = bias + sum X[r+i][c+n+j] * W[i][j]
```

where `n` is the MAC index from 0 to 3.

### `input_mems.sv`

Input loading and memory subsystem.

Responsibilities:

- Receives input stream data through `AXIS_TDATA`, `AXIS_TVALID`, `AXIS_TUSER`, and `AXIS_TREADY`
- Loads kernel weights into four replicated weight memories
- Loads the bias register
- Loads the input matrix into four replicated input memories
- Supports reusing old weights and bias when `new_W` is not asserted
- Provides four parallel read ports for input data and four parallel read ports for weight data

The replicated memories allow each MAC engine to read its own `X` and `W` operands in the same cycle.

### `mac_pipe.sv`

Pipelined signed multiply-accumulate block.

Responsibilities:

- Registers signed input operands
- Multiplies them using a 4-stage DesignWare multiplier
- Delays the valid signal to match the multiplier pipeline
- Accumulates products into a wider output register
- Initializes the accumulator with the bias value when `init_acc` is asserted

Each MAC computes one output pixel accumulator.

### `fifo_out.sv`

Output FIFO.

Responsibilities:

- Buffers completed convolution outputs
- Provides `IN_AXIS_TREADY` to the convolution controller
- Provides `OUT_AXIS_TVALID` to the downstream consumer
- Supports circular read/write addressing
- Preserves the first word written into an empty FIFO

### `memory.sv`

Single-port synchronous memory used for the replicated input and weight memories.

Note: This file contains a course redistribution notice. Keep the repository private or replace this module with your own equivalent memory module before publishing publicly.

### `memory_dual_port.sv`

Dual-port synchronous memory used by the output FIFO.

Note: This file contains a course redistribution notice. Keep the repository private or replace this module with your own equivalent memory module before publishing publicly.

## Interface Summary

### Input Stream

```systemverilog
input  [INW-1:0]  INPUT_TDATA;
input             INPUT_TVALID;
input  [K_BITS:0] INPUT_TUSER;
output            INPUT_TREADY;
```

`INPUT_TUSER` carries the selected kernel size and the control bit that determines whether new weights are loaded or previous weights are reused.

### Output Stream

```systemverilog
output [OUTW-1:0] OUTPUT_TDATA;
output            OUTPUT_TVALID;
input             OUTPUT_TREADY;
```

The output side uses a standard valid/ready style handshake.

## FSM Summary

### `Conv` FSM

```text
IDLE  -> wait for input loading to finish
READ  -> read X/W operands and feed active MACs
WRITE -> wait for MAC pipeline, then write MAC outputs to FIFO
DONE  -> signal completion and return to IDLE
```

### `input_mems` FSM

```text
IDLE   -> wait for first stream word
LOAD_W -> load K x K kernel weights
LOAD_B -> load bias value
LOAD_X -> load R x C input matrix
DONE   -> assert inputs_loaded until compute_finished
```

## File Structure

```text
.
├── conv.sv                 # Top-level parallel convolution accelerator
├── input_mems.sv           # Input/kernel/bias loading and replicated memories
├── mac_pipe.sv             # Pipelined signed MAC block
├── fifo_out.sv             # Output FIFO
├── memory.sv               # Single-port synchronous memory
├── memory_dual_port.sv     # Dual-port FIFO memory
├── runsynth.tcl            # Synopsys Design Compiler synthesis script
├── setupdc.tcl             # Design Compiler library setup
├── Status.txt              # Short project status note
├── 1.1_P_12.9.8.5.txt      # Synthesis report, 1.1 ns, INW=12, R=9, C=8, MAXK=5
├── 1.1ns_P_18.9.8.5.txt    # Synthesis report, 1.1 ns, INW=18, R=9, C=8, MAXK=5
├── 1.2ns_P_18.9.8.5.txt    # Synthesis report, 1.2 ns, INW=18, R=9, C=8, MAXK=5
└── 1.5_P_24.16.17.9.txt    # Synthesis report, 1.5 ns, INW=24, R=16, C=17, MAXK=9
```

If the uploaded files have names such as `conv(1).sv`, rename them to the standard names above before running the synthesis scripts.

## Compile Order

Use this order for simulation:

```tcl
vlog memory.sv
vlog memory_dual_port.sv
vlog input_mems.sv
vlog mac_pipe.sv
vlog fifo_out.sv
vlog conv.sv
```

Then compile the testbench, if available:

```tcl
vlog tb_conv.sv
vsim tb_conv
run -all
```

## Synthesis

The included synthesis flow uses Synopsys Design Compiler with the Nangate Open Cell Library setup in `setupdc.tcl`.

Typical command:

```bash
dc_shell -f runsynth.tcl
```

The synthesis script:

1. Sets the clock name and clock period.
2. Reads the SystemVerilog source files.
3. Elaborates `Conv` as the top-level design.
4. Creates the clock and I/O delay constraints.
5. Runs `compile_ultra`.
6. Generates area, power, and timing reports.

## Synthesis Report Summary

| Report File | Clock | Parameters | Timing Result | Area | Dynamic Power | Leakage Power |
|---|---:|---|---|---:|---:|---:|
| `1.1_P_12.9.8.5.txt` | 1.1 ns | INW=12, R=9, C=8, MAXK=5 | Met, 0.00 ns slack | 42,351.99 | 30.6850 mW | 918.6762 uW |
| `1.1ns_P_18.9.8.5.txt` | 1.1 ns | INW=18, R=9, C=8, MAXK=5 | Borderline/violated, 0.00 ns slack | 69,497.82 | 48.1454 mW | 1.3227 mW |
| `1.2ns_P_18.9.8.5.txt` | 1.2 ns | INW=18, R=9, C=8, MAXK=5 | Met, 0.00 ns slack | 68,384.34 | 43.2988 mW | 1.2928 mW |
| `1.5_P_24.16.17.9.txt` | 1.5 ns | INW=24, R=16, C=17, MAXK=9 | Met, 0.00 ns slack | 269,939.99 | 165.3610 mW | 5.7279 mW |

## Verification Status

The project status file states that Part 5 is complete and working, was simulated for three different parameter sets, and had no errors.

Recommended verification coverage:

- Different kernel sizes
- Different input widths
- Different matrix dimensions
- Signed positive and negative values
- Backpressure on `OUTPUT_TREADY`
- Kernel/bias reuse using `new_W = 0`
- Partial final output group where fewer than four MACs are active
- Reset during idle and after computation

## Notes

This project is a parallel RTL convolution accelerator. It is not a complete CNN accelerator. The focus is on parameterized RTL design, memory replication for parallel read bandwidth, pipelined MAC datapaths, valid/ready handshaking, FSM control, synthesis, and timing evaluation.
