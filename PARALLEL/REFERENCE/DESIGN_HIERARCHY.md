# Design Hierarchy: Parallel 2D Convolution Accelerator

## Top-Level Hierarchy

```text
Conv                                                        # conv.sv
│
├── memory : input_mems                                     # input_mems.sv
│   │
│   ├── w_mem_0 : memory                                    # memory.sv
│   ├── w_mem_1 : memory                                    # memory.sv
│   ├── w_mem_2 : memory                                    # memory.sv
│   ├── w_mem_3 : memory                                    # memory.sv
│   │
│   ├── x_mem_0 : memory                                    # memory.sv
│   ├── x_mem_1 : memory                                    # memory.sv
│   ├── x_mem_2 : memory                                    # memory.sv
│   └── x_mem_3 : memory                                    # memory.sv
│
├── mac_array[0].mac : mac_pipe                             # mac_pipe.sv
│   └── mult_inst : DW02_mult_4_stage                       # DesignWare multiplier
│
├── mac_array[1].mac : mac_pipe                             # mac_pipe.sv
│   └── mult_inst : DW02_mult_4_stage                       # DesignWare multiplier
│
├── mac_array[2].mac : mac_pipe                             # mac_pipe.sv
│   └── mult_inst : DW02_mult_4_stage                       # DesignWare multiplier
│
├── mac_array[3].mac : mac_pipe                             # mac_pipe.sv
│   └── mult_inst : DW02_mult_4_stage                       # DesignWare multiplier
│
└── fifo : fifo_out                                         # fifo_out.sv
    └── mem : memory_dual_port                              # memory_dual_port.sv
```

## File-to-Module Mapping

| File | Module | Purpose |
|---|---|---|
| `conv.sv` | `Conv` | Top-level controller and datapath integration. Generates convolution read addresses, controls four MACs, and writes results to the output FIFO. |
| `input_mems.sv` | `input_mems` | Loads kernel weights, bias, and input matrix. Provides four parallel X read ports and four parallel W read ports. |
| `mac_pipe.sv` | `mac_pipe` | Pipelined signed multiply-accumulate unit. One instance computes one output pixel accumulator. |
| `fifo_out.sv` | `fifo_out` | Output FIFO with valid/ready handshaking. Buffers completed convolution results. |
| `memory.sv` | `memory` | Single-port synchronous memory used for replicated X and W memories. |
| `memory_dual_port.sv` | `memory_dual_port` | Dual-port synchronous memory used inside the output FIFO. |
| `runsynth.tcl` | Script | Synopsys Design Compiler synthesis script. |
| `setupdc.tcl` | Script | Design Compiler library setup script. |

## Parallel Datapath Explanation

The design uses `NUM_MACS = 4`. Each MAC processes one adjacent output column:

```text
MAC0 computes output[r][c + 0]
MAC1 computes output[r][c + 1]
MAC2 computes output[r][c + 2]
MAC3 computes output[r][c + 3]
```

For each kernel location `(i, j)`, all four MACs use the same weight address:

```text
W_read_addr[n] = i * K + j
```

Each MAC uses a different input address because it corresponds to a different output column:

```text
X_read_addr[0] = (r + i) * C + (c + 0 + j)
X_read_addr[1] = (r + i) * C + (c + 1 + j)
X_read_addr[2] = (r + i) * C + (c + 2 + j)
X_read_addr[3] = (r + i) * C + (c + 3 + j)
```

The replicated memories provide enough read bandwidth for the four MAC engines.

## Control Flow

```text
1. input_mems loads W, B, and X from the input stream.
2. input_mems asserts inputs_loaded.
3. Conv starts the convolution loop.
4. Conv reads four X values and four W values per kernel cycle.
5. The four MACs accumulate four output pixels in parallel.
6. Conv waits for the MAC pipeline to finish.
7. Conv writes active MAC results one by one into fifo_out.
8. fifo_out streams the results through OUTPUT_TDATA/OUTPUT_TVALID.
9. Conv moves to the next group of four output columns.
10. At the end of all rows and columns, Conv asserts compute_finished.
```

## FSMs

### `Conv` FSM

```text
IDLE
  waits for inputs_loaded

READ
  walks through K x K convolution window
  sends valid operands to active MACs

WRITE
  waits for MAC pipeline latency
  writes completed MAC outputs to FIFO

DONE
  asserts compute_finished and returns to IDLE
```

### `input_mems` FSM

```text
IDLE
  waits for stream input

LOAD_W
  loads K x K kernel weights into all replicated W memories

LOAD_B
  loads the bias register

LOAD_X
  loads R x C input matrix into all replicated X memories

DONE
  holds inputs_loaded until compute_finished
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

## Synthesis Source List

The synthesis script uses this source list:

```tcl
set SRC_FILE [list "conv.sv" "input_mems.sv" "fifo_out.sv" "mac_pipe.sv" "memory.sv" "memory_dual_port.sv"]
```

