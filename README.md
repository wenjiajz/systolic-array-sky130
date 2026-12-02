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
| `add32` | combinational | sign-extends the product to 32 bits and adds it to the accumulator |
| acc reg | register | 32-bit running sum, synchronous `clear` |
| a / b reg | register | 1-cycle pass-through to neighboring PEs |

## Roadmap

| Phase | Goal | Status |
|---|---|---|
| 0 | Toolchain bring-up (LibreLane + SKY130 under Nix/WSL2) | ✅ Done |
| 1 | Processing element (MAC cell) RTL + testbench | ⏳ In progress |
| 2 | Parameterized N×N array + top-level wrapper | |
| 3 | Scaling study: 2×2 / 4×4 / 8×8 area, Fmax, power | |
| 4 | PD experiments: floorplan, density, pin placement, SDC, CTS | |
| 5 | Flat vs. hierarchical (PE as hardened macro) | |
| 6 | Tiny Tapeout submission | |

## Results

Coming with Phase 1.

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
