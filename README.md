# Programmable Waveform Generator and Timestamp Measurement

`tt_um_wave_measure` is a Tiny Tapeout digital subsystem that combines a programmable square/PWM source, an edge-timestamp measurement engine, a UART register interface, internal/external loopback, and a four-point self-test on one 50 MHz hardware timebase.

This is **not** an analog DDS, oscilloscope, or arbitrary-waveform generator. The design has no ADC, DAC, PLL, waveform sample memory, floating-point unit, or divider. Frequency and duty cycle are calculated by the host from raw clock counts returned by the chip.

## Features

- chip ID, version, capability, scratch and boot-status registers;
- saturating UART checksum, partial-frame and unknown-command counters;
- a heartbeat output for basic clock/sequential-logic bring-up;
- 32-bit phase-accumulator square/PWM generator;
- 16-bit PWM duty control;
- rising/falling edge timestamps with raw period, high-width, low-width, and status registers;
- 1/10/100/1000-period accumulation and four timeout windows;
- internal waveform loopback or external measurement input;
- 115200 8N1 UART with fixed eight-byte binary register frames;
- four-point 25% PWM self-test with period/high-width tolerance checks and maximum absolute error reporting.

## Register and pin documentation

See [`docs/info.md`](docs/info.md) for the UART protocol, register map, self-test points, operating sequence, and external hardware notes. `info.yaml` contains the Tiny Tapeout pinout.

## Verification

The 14-test main cocotb suite covers UART access, identity/scratch registers, UART error counters, checksum rejection, interrupted-frame resynchronization, heartbeat/boot status, square-wave measurement, 1/10/100/1000-period accumulation, external loopback, timeout/restart, reset recovery, and the four-point self-test with an exact `SELF_MAX_ERR == 0` assertion for the nominal run. Seven directed unit tests drive the self-test module through its measurement input ports and verify period-only and high-only errors, largest-of-four selection, both failure reasons, and an exact 65536-count error. `SELF_MAX_ERR` remains a full 32-bit maximum: the implementation compares period error, high-width error, and the historical maximum serially from bit 31 to bit 0, avoiding a wide combinational comparator on the critical path.

```sh
cd test
make clean
make
python -m cocotb_tools.check_results results.xml

cd selftest_unit
make clean
make
python -m cocotb_tools.check_results results.xml
```

The `test` workflow runs both RTL suites. The `gds` workflow builds GDS and runs Tiny Tapeout Precheck, viewer generation, and gate-level simulation. Signoff must be evaluated from the current revision's metrics, STA/DRV, DRC, antenna, LVS, Precheck, and RTL/gate-level XML—not from the Actions badge alone.

## Host tooling and post-tapeout usability

The `host/` directory contains a Python protocol library and CLI for the UART register interface. It supports register read/write, waveform configuration, one-shot measurement and self-test against the v0.2 hardware map. The offline protocol tests do not require a chip or serial adapter:

```sh
python -m unittest discover -s host/tests -v
```

The v0.3 workstream is documented in [`docs/v0.3/README.md`](docs/v0.3/README.md). It defines a requirement-traceability matrix, risk register and physical bring-up plan. The signed-off v0.2 baseline remains frozen; host and documentation work can proceed without invalidating its evidence.

## Repository layout

- `src/`: synthesizable Verilog and timing constraints;
- `test/`: main RTL/gate-level cocotb regression and reference model;
- `test/selftest_unit/`: directed self-test maximum-error regression;
- `host/`: Python UART protocol library, CLI and offline tests;
- `docs/v0.3/`: usability requirements, traceability, risks and bring-up plan;
- `backend_steps/`: detailed-routing DRV closure steps;
- `docs/`: user-facing design documentation;
- `.github/workflows/`: reproducible cloud flows.

## Scope of evidence

Passing RTL, gate-level, physical, and Tiny Tapeout checks supports module-level tapeout submission readiness. It does not mean that silicon has been fabricated, packaged, measured on a board, or compared against a calibrated frequency reference.
