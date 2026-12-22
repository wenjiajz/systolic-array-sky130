# Systolic Array on SKY130

A parameterized int8 systolic-array matrix-multiply accelerator, taken from RTL
to GDSII with the open-source [LibreLane](https://github.com/librelane/librelane)
flow on the SkyWater SKY130 130 nm PDK. The project is mainly about
**physical design**: scaling studies, floorplanning, timing closure, and a
flat vs. hierarchical (hardened-macro) comparison.

## Architecture

### Processing element (PE)

Each PE is one cell of the array. Every clock cycle it multiplies the operands
passing through it, adds the product to a 32-bit running sum, and forwards
`a` to the right and `b` downward through registers.

![PE block diagram](docs/img/pe_block.svg)

| Block | Type | Function |
|---|---|---|
| `mult8` | combinational | signed 8×8 → 16-bit product |
| `prod_reg` | register | pipeline register between multiply and accumulate |
| `clear_d` | register | `clear` delayed one cycle to stay aligned with its product |
| `add32` | combinational | sign-extends the product to 32 bits and adds it to the accumulator |
| acc reg | register | 32-bit running sum; when `clear_d` is set it loads the product instead of adding |
| a / b reg | register | 1-cycle pass-through to neighboring PEs |

The PE is pipelined into two stages (multiply, then accumulate): a result reaches
`c_out` two cycles after its operands enter, and a new pair is accepted every cycle.

### Systolic array (2×2 shown, in progress)

![2×2 systolic array block diagram](docs/img/array_2x2.svg)

The array is N×N, with `N` as a parameter. Each PE computes one element of C = A × B.
Inputs are staggered so that matching values of A and B meet in the right PE.

## Roadmap

| Phase | Goal | Status |
|---|---|---|
| 0 | Toolchain bring-up (LibreLane + SKY130 under Nix/WSL2) | ✅ Done |
| 1 | Processing element (MAC cell) RTL + testbench | ✅ Done |
| 2 | Parameterized N×N array + top-level wrapper | |
| 3 | Scaling study: 2×2 / 4×4 / 8×8 area, Fmax, power | |
| 4 | PD experiments: floorplan, density, pin placement, SDC, CTS | |
| 5 | Flat vs. hierarchical (PE as hardened macro) | |

## Results

### Phase 1: PE signoff at 100 MHz

| Metric | Value |
|---|---|
| Clock | 10 ns (100 MHz) |
| Setup worst slack (max_ss_100C_1v60) | +0.267 ns |
| Hold worst slack | +0.118 ns |
| Max slew / max cap violations | 0 / 0 |
| DRC (Magic, KLayout) / LVS / antenna | 0 / 0 / 0 / 0 |
| Std-cell area | 8,896 µm² |
| Power (nom_tt_025C_1v80) | 2.73 mW |

![PE layout](docs/img/pe_layout.png)

### Timing closure: how the PE got there

Each run is one full pass through LibreLane, from Verilog to layout and signoff checks.
Each builds on the run before it.

`baseline` failed because the multiplier and 32-bit adder shared one 10 ns cycle. Even
with zero input delay, it would have missed setup by about 3 ns.

| Run | Change | Setup worst slack @ ss (ns) | Slew violations |
|---|---|---|---|
| baseline | LibreLane defaults, 10 ns clock | −4.96 | 42 |
| input-delay | input delay 2.0 → 0.5 ns | −3.47 | 42 |
| pipelined | register between multiplier and adder; input delay 1.0 ns | −0.40 | 180 |
| no-delay-cells | ban `clkdlybuf4s*` delay cells | −0.64 | 267 |
| global-route-repair | repair again after global routing | −0.21 | 224 |
| slew-margin | slew repair margin → 50% | −0.009 | 0 |
| **setup-margin** | setup repair margin → 0.2 ns | **+0.267** | **0** |

**Known limitation:** the input delay ignores the neighboring PE's clock latency
(about 0.7 ns), so input timing must be rechecked at the array level.

### What I learned

- Architecture matters most for timing. Pipelining the design gained about 3 ns, and all
  later changes together only gained about 0.7 ns. It cost 17 flip-flops and one extra
  cycle of latency, but the PE still takes a new input every cycle.
- Changing a constraint doesn't make the logic faster. Lowering the input delay by 1.5 ns
  improved slack by the same amount, but the path was still too slow.
- Fixes can backfire. Banning the slow delay cells made timing worse because the tool
  replaced one on the worst path with an even slower minimum-size buffer.
- Leave margin for signoff. The tool's wire estimates during the flow were optimistic, so
  I made it aim past the limits to still pass with the real wires.

### Reproduce

```bash
cd designs/systolic
nix-shell ~/librelane/shell.nix --run 'librelane --condensed config.json'
```

## Repository layout

```
designs/<name>/
  src/          RTL (Verilog)
  tb/           testbenches (Icarus Verilog)
  config.json   LibreLane configuration
docs/           images and write-ups
```

## Reproducing

Requires Nix and a clone of LibreLane at `~/librelane`. See the
[LibreLane install docs](https://librelane.readthedocs.io/).

```bash
cd designs/<name>
nix-shell ~/librelane/shell.nix --run 'librelane config.json'
nix-shell ~/librelane/shell.nix --run 'librelane --last-run --flow OpenInKLayout config.json'
```

## Tools

LibreLane · Yosys · OpenROAD · Magic · Netgen · KLayout · Verilator · Icarus Verilog
