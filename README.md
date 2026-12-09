# Programmable Waveform Generator and Timestamp Measurement

`tt_um_wave_measure` is a Tiny Tapeout digital subsystem that combines a programmable square/PWM source, an edge-timestamp measurement engine, a UART register interface, internal/external loopback, and a four-point self-test on one 50 MHz hardware timebase.

This is **not** an analog DDS, oscilloscope, or arbitrary-waveform generator. The design has no ADC, DAC, PLL, waveform sample memory, floating-point unit, or divider. Frequency and duty cycle are calculated by the host from raw clock counts returned by the chip.

## Features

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

The main cocotb suite covers UART access, square-wave measurement, PWM accumulation, external loopback, timeout handling, and the four-point self-test. A separate directed unit test injects a period-only error at the first point and verifies that `SELF_MAX_ERR` reaches 2 instead of 0 (the original bug), checks that the largest of four points is selected even when it appears only on the high width, and checks the saturated value 3 for an out-of-tolerance point. `SELF_MAX_ERR` is a 2-bit saturating field: 0..2 are exact errors and 3 means out of tolerance, so no 32-bit comparator sits on the critical path.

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

## Repository layout

- `src/`: synthesizable Verilog and timing constraints;
- `test/`: main RTL/gate-level cocotb regression and reference model;
- `test/selftest_unit/`: directed self-test maximum-error regression;
- `backend_steps/`: detailed-routing DRV closure steps;
- `docs/`: user-facing design documentation;
- `.github/workflows/`: reproducible cloud flows.

## Scope of evidence

Passing RTL, gate-level, physical, and Tiny Tapeout checks supports module-level tapeout submission readiness. It does not mean that silicon has been fabricated, packaged, measured on a board, or compared against a calibrated frequency reference.
