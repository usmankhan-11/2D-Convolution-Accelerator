# Parameterized 2D Convolution Accelerator in SystemVerilog

## Overview

This project implements a parameterized 2D convolution accelerator in SystemVerilog. The design loads a convolution kernel, bias value, and input matrix through an AXI-Stream-style input interface, performs sliding-window multiply-accumulate operations, and streams the convolution results out through an output FIFO.

The project focuses on RTL datapath control, synchronous memory use, pipelined multiply-accumulate design, FSM-based sequencing, and valid/ready stream handshaking.

## Main Features

- Parameterized input width, matrix dimensions, and maximum kernel size
- Supports kernel sizes up to `MAXK x MAXK`
- AXI-Stream-style input and output valid/ready interfaces
- Internal storage for input matrix, kernel weights, and bias
- Sliding-window convolution address generation
- Pipelined multiply-accumulate datapath
- Output buffering through a ready/valid FIFO
- Ability to reuse previously loaded weights and bias for a new input matrix

## Top-Level Module

The top-level module is:

```systemverilog
Conv
```

Default parameters from `conv.sv`:

```systemverilog
parameter INW  = 24;
parameter R    = 16;
parameter C    = 17;
parameter MAXK = 9;
```

Where:

- `INW` is the input data width
- `R` is the number of input matrix rows
- `C` is the number of input matrix columns
- `MAXK` is the maximum supported kernel dimension

For a selected kernel size `K`, the output feature-map size is:

```text
Rout = R - K + 1
Cout = C - K + 1
```

Each output value is computed as:

```text
output[r][c] = bias + sum X[r+i][c+j] * W[i][j]
```

for all kernel positions `i,j` inside the `K x K` window.

## Interface Summary

### Input Stream

```systemverilog
input  [INW-1:0]  INPUT_TDATA;
input             INPUT_TVALID;
input  [K_BITS:0] INPUT_TUSER;
output            INPUT_TREADY;
```

The input stream is used to load:

1. Kernel weights
2. Bias value
3. Input matrix values

`INPUT_TUSER` contains the kernel-size control field and the `new_W` control bit. If `new_W` is set, the module loads new weights and bias. If `new_W` is not set, the module reuses the previous weights and bias and only loads a new input matrix.

### Output Stream

```systemverilog
output [OUTW-1:0] OUTPUT_TDATA;
output            OUTPUT_TVALID;
input             OUTPUT_TREADY;
```

The output stream returns completed convolution results using a valid/ready handshake.

## Design Architecture

```text
Input AXI-Stream
       |
       v
+----------------+
|   input_mems   |
| X memory       |
| W memory       |
| bias register  |
+-------+--------+
        |
        v
+----------------+
|      Conv      |
| FSM + address  |
| generation     |
+-------+--------+
        |
        v
+----------------+
|    mac_pipe    |
| multiply + acc |
+-------+--------+
        |
        v
+----------------+
|    fifo_out    |
| output buffer  |
+-------+--------+
        |
        v
Output AXI-Stream
```

## Module Descriptions

### `conv.sv`

Contains the top-level `Conv` module.

Responsibilities:

- Instantiates `input_mems`, `mac_pipe`, and `fifo_out`
- Controls the main convolution FSM
- Computes output dimensions `Rout` and `Cout`
- Generates read addresses for input matrix memory and kernel memory
- Walks through the nested convolution loops over output row, output column, kernel row, and kernel column
- Handles memory-read delay and MAC pipeline delay
- Writes completed convolution results into the output FIFO

### `input_mems.sv`

Contains the `input_mems` module.

Responsibilities:

- Decodes input stream control information from `AXIS_TUSER`
- Loads kernel weights into weight memory
- Loads the bias value into a register
- Loads the input matrix into input memory
- Supports reusing old weights and bias
- Provides read data to the top-level convolution controller

Main FSM states:

```text
IDLE -> LOAD_W -> LOAD_B -> LOAD_X -> DONE
```

### `mac_pipe.sv`

Contains the `mac_pipe` module.

Responsibilities:

- Multiplies input matrix data by kernel weight data
- Registers the multiplier output
- Accumulates products into a wider output register
- Initializes the accumulator with the bias value at the start of each output pixel
- Delays the valid signal to match the multiplier pipeline register

### `fifo_out.sv`

Contains the `fifo_out` module.

Responsibilities:

- Buffers completed convolution results
- Provides AXI-Stream-style output valid/ready behavior
- Tracks FIFO occupancy
- Handles circular read and write pointers
- Supports reading and writing in the same cycle
- Handles the first write into an empty FIFO without dropping the first word

### `memory.sv`

Contains the `memory` module.

Responsibilities:

- Single-port synchronous memory
- Used for kernel weight memory and input matrix memory

### `memory_dual_port.sv`

Contains the `memory_dual_port` module.

Responsibilities:

- Dual-port synchronous memory
- Used inside the output FIFO
- Supports separate read and write addresses
- Includes read-during-write forwarding when reading and writing the same address

## Dataflow

1. The host sends input data through `INPUT_TDATA`, `INPUT_TVALID`, and `INPUT_TUSER`.
2. `input_mems` loads kernel weights, bias, and input matrix values.
3. When loading is complete, `input_mems` asserts `inputs_loaded`.
4. The `Conv` FSM starts the convolution loop.
5. `Conv` generates `X_read_addr` and `W_read_addr` for the current sliding-window position.
6. `input_mems` returns `X_data` and `W_data` from memory.
7. `mac_pipe` multiplies `X_data * W_data` and accumulates the result.
8. At the first product of each output pixel, the accumulator is initialized with the bias value.
9. After the full `K x K` window is processed, the result is written into `fifo_out`.
10. `fifo_out` streams the result through `OUTPUT_TDATA`, `OUTPUT_TVALID`, and `OUTPUT_TREADY`.

## File Structure

```text
.
├── conv.sv              # Top-level convolution accelerator
├── input_mems.sv        # Input/kernel/bias loading and memory interface
├── mac_pipe.sv          # Pipelined multiply-accumulate datapath
├── fifo_out.sv          # Output FIFO with valid/ready interface
├── memory.sv            # Single-port synchronous memory
└── memory_dual_port.sv  # Dual-port synchronous memory for FIFO
```

## Compile Order

Compile the design files in this order:

```tcl
vlog memory.sv
vlog memory_dual_port.sv
vlog input_mems.sv
vlog mac_pipe.sv
vlog fifo_out.sv
vlog conv.sv
```

If a testbench is available, compile it after the RTL files:

```tcl
vlog tb_conv.sv
vsim tb_conv
run -all
```

## Verification Approach

The intended verification method is:

1. Drive kernel, bias, and input matrix values through the input stream.
2. Wait for the accelerator to produce output values.
3. Compare the RTL output against a software or hand-computed 2D convolution result.
4. Repeat across multiple kernel sizes and input matrices.
5. Apply output backpressure by toggling `OUTPUT_TREADY`.
6. Check that valid/ready behavior does not drop or duplicate output values.

Recommended tests:

- `1 x 1` kernel sanity test
- Small `3 x 3` kernel test
- Signed input values
- Weight reuse with a new input matrix
- Output FIFO backpressure
- Reset during idle state
- Reset before a new input load

## Notes for Public GitHub

The files `memory.sv` and `memory_dual_port.sv` include course-provided comments saying that the code may not be redistributed. Do not place those exact files in a public repository unless redistribution is allowed. Either keep the repository private or replace those modules with your own clean memory implementations before publishing publicly.
