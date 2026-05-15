# Synthesis Summary

This project includes Synopsys Design Compiler synthesis runs for several parameter and clock-period combinations.

## Tool Setup

The synthesis flow uses:

- Top module: `Conv`
- Clock signal: `clk`
- Reset signal: `reset`
- Source files: `conv.sv`, `input_mems.sv`, `fifo_out.sv`, `mac_pipe.sv`, `memory.sv`, `memory_dual_port.sv`
- Library setup: `setupdc.tcl`
- Synthesis script: `runsynth.tcl`
- Optimization command: `compile_ultra`

## Result Summary

| Report File | Clock Period | Approx. Frequency | Parameters | Timing Result | Cell Area | Dynamic Power | Leakage Power |
|---|---:|---:|---|---|---:|---:|---:|
| `1.1_P_12.9.8.5.txt` | 1.1 ns | 909 MHz | INW=12, R=9, C=8, MAXK=5 | Met, 0.00 ns slack | 42,351.99 | 30.6850 mW | 918.6762 uW |
| `1.1ns_P_18.9.8.5.txt` | 1.1 ns | 909 MHz | INW=18, R=9, C=8, MAXK=5 | Borderline/violated, 0.00 ns slack | 69,497.82 | 48.1454 mW | 1.3227 mW |
| `1.2ns_P_18.9.8.5.txt` | 1.2 ns | 833 MHz | INW=18, R=9, C=8, MAXK=5 | Met, 0.00 ns slack | 68,384.34 | 43.2988 mW | 1.2928 mW |
| `1.5_P_24.16.17.9.txt` | 1.5 ns | 667 MHz | INW=24, R=16, C=17, MAXK=9 | Met, 0.00 ns slack | 269,939.99 | 165.3610 mW | 5.7279 mW |

## Notes

- The `1.1ns_P_18.9.8.5.txt` report is borderline and reports a timing violation with `0.00` slack due to significant-digit reporting.
- The `1.2ns_P_18.9.8.5.txt` run is the safer timing point for the INW=18, R=9, C=8, MAXK=5 configuration.
- The larger INW=24, R=16, C=17, MAXK=9 configuration has much higher area and power because the datapath width, memories, and multiplier sizes increase.
- The design uses four parallel MAC instances, so the area is expected to be higher than the single-MAC version.

## How to Re-run Synthesis

1. Rename the source files to match the names expected by `runsynth.tcl`:

```text
conv.sv
input_mems.sv
fifo_out.sv
mac_pipe.sv
memory.sv
memory_dual_port.sv
```

2. Edit the top parameters in `conv.sv` if needed.
3. Edit the clock period in `runsynth.tcl`:

```tcl
set CLK_PERIOD 1.2;
```

4. Run Design Compiler:

```bash
dc_shell -f runsynth.tcl
```

5. Check:

```text
report_area
report_power
report_timing
```

