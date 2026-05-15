# Design Hierarchy

This document shows the file hierarchy and module hierarchy for the parameterized 2D convolution accelerator.

## Top-Level Module

```text
Top module: Conv
Source file: conv.sv
```

## Module Hierarchy

```text
Conv                                             # conv.sv
│
├── memory : input_mems                          # input_mems.sv
│   │
│   ├── w_mem : memory                           # memory.sv
│   │       └── Stores kernel weights W
│   │
│   └── x_mem : memory                           # memory.sv
│           └── Stores input matrix X
│
├── mac : mac_pipe                               # mac_pipe.sv
│       └── Pipelined multiply-accumulate datapath
│
└── fifo : fifo_out                              # fifo_out.sv
    │
    └── mem : memory_dual_port                   # memory_dual_port.sv
            └── Stores completed output results
```

## File-to-Module Mapping

| File | Module | Instance Name | Purpose |
|---|---|---|---|
| `conv.sv` | `Conv` | top-level | Top-level convolution accelerator and main FSM |
| `input_mems.sv` | `input_mems` | `memory` | Loads kernel, bias, and input matrix |
| `mac_pipe.sv` | `mac_pipe` | `mac` | Performs pipelined multiply-accumulate operations |
| `fifo_out.sv` | `fifo_out` | `fifo` | Buffers completed convolution outputs |
| `memory.sv` | `memory` | `w_mem` | Kernel weight memory |
| `memory.sv` | `memory` | `x_mem` | Input matrix memory |
| `memory_dual_port.sv` | `memory_dual_port` | `mem` | FIFO storage memory |

## Source File Dependency Tree

```text
conv.sv
├── input_mems.sv
│   └── memory.sv
├── mac_pipe.sv
└── fifo_out.sv
    └── memory_dual_port.sv
```

## Compile Order

```tcl
vlog memory.sv
vlog memory_dual_port.sv
vlog input_mems.sv
vlog mac_pipe.sv
vlog fifo_out.sv
vlog conv.sv
```

If a testbench exists:

```tcl
vlog tb_conv.sv
vsim tb_conv
run -all
```

## Top-Level Block Diagram

```text
                    +-----------------------------+
INPUT_TDATA  -----> |                             |
INPUT_TVALID -----> |         input_mems          |
INPUT_TUSER  -----> |                             |
INPUT_TREADY <----- | X memory + W memory + bias  |
                    +--------------+--------------+
                                   |
                                   | X_data, W_data, B, K
                                   v
                    +-----------------------------+
                    |            Conv             |
                    | FSM + nested-loop controller|
                    | X/W address generation      |
                    +--------------+--------------+
                                   |
                                   | X_data, W_data, bias
                                   v
                    +-----------------------------+
                    |          mac_pipe           |
                    |   multiply + accumulation   |
                    +--------------+--------------+
                                   |
                                   | completed output value
                                   v
                    +-----------------------------+
OUTPUT_TDATA <----- |          fifo_out           |
OUTPUT_TVALID <---- |       output buffering      |
OUTPUT_TREADY ----> |                             |
                    +-----------------------------+
```

## Main FSMs

### `Conv` FSM

```text
IDLE  -> waits for inputs_loaded
READ  -> reads X and W values and feeds the MAC pipeline
WRITE -> writes one completed convolution result into the FIFO
DONE  -> asserts compute_finished and returns to IDLE
```

### `input_mems` FSM

```text
IDLE   -> waits for first stream word and control info
LOAD_W -> loads kernel weights into W memory
LOAD_B -> stores the bias value
LOAD_X -> loads the input matrix into X memory
DONE   -> asserts inputs_loaded until computation finishes
```

## Dataflow Summary

```text
Input stream
    -> input_mems
        -> W memory / X memory / bias register
            -> Conv FSM address generator
                -> mac_pipe
                    -> fifo_out
                        -> output stream
```

## Important Design Signals

| Signal | Producer | Consumer | Purpose |
|---|---|---|---|
| `inputs_loaded` | `input_mems` | `Conv` | Tells the top-level FSM that input loading is complete |
| `compute_finished` | `Conv` | `input_mems` | Allows `input_mems` to return to idle and accept a new input set |
| `X_read_addr` | `Conv` | `input_mems` | Read address for input matrix memory |
| `W_read_addr` | `Conv` | `input_mems` | Read address for kernel weight memory |
| `X_data` | `input_mems` | `mac_pipe` through `Conv` | Input matrix value |
| `W_data` | `input_mems` | `mac_pipe` through `Conv` | Kernel weight value |
| `B` | `input_mems` | `mac_pipe` through `Conv` | Bias value used to initialize accumulator |
| `mac_init_acc` | `Conv` | `mac_pipe` | Loads bias into accumulator at start of output computation |
| `mac_input_valid` | `Conv` | `mac_pipe` | Indicates valid MAC input after memory-read delay |
| `fifo_in_valid` | `Conv` | `fifo_out` | Writes completed convolution result into FIFO |
| `fifo_in_ready` | `fifo_out` | `Conv` | Indicates FIFO can accept a new output value |
