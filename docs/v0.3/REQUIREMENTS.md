# wave-measure v0.3 requirements

Status: draft

## 1. Scope

v0.3 extends the v0.2 programmable waveform/timestamp module so that it can be brought up, operated and characterized on a physical board. It remains a digital-only module and does not add ADC, DAC, PLL, waveform memory or floating-point arithmetic.

The 0x00-0x2C register map from v0.2 must remain backward compatible. Existing fields must not silently change meaning.

## 2. Product requirements

### PR-01 Identity and capability discovery

- The host must be able to read a stable chip ID.
- The host must be able to read an RTL/protocol version.
- The host must be able to read a capability bitmap before issuing optional commands.
- Unknown register reads must remain deterministic.

### PR-02 Communication self-check

- A scratch register must support arbitrary 32-bit write/read patterns.
- UART receive, checksum and partial-frame timeout errors must be observable.
- A register dump must be sufficient to diagnose a basic communication failure.

### PR-03 Bring-up observability

- At least one low-frequency alive output must show that the clock and sequential logic are running.
- A boot/alive state must be externally observable before the host configures the waveform.
- A functional power-on self-test may be added after basic board bring-up; it must not be represented by a fixed pass value without a real test.
- Disabled or invalid operation must have a documented safe output state.

### PR-04 Deterministic waveform configuration

- Frequency and duty updates must take effect at a documented waveform boundary or expose a pending-update flag.
- Enable, disable and phase-clear behavior must be defined without producing an unintended short pulse.
- Boundary values for FTW, duty and waveform mode must be documented and tested.

### PR-05 Measurement result consistency

- TOTAL, HIGH and LOW reported to the host must come from one coherent measurement result.
- In continuous mode, a new-data flag must distinguish fresh results from stale results.
- A host read sequence must not observe fields from different result groups.

### PR-06 Accurate multi-period duty measurement

- For 10/100/1000-period modes, high and low totals must cover the same complete-period interval as TOTAL.
- Incomplete leading or trailing pulses must not be presented as an averaged high/low result.
- The host must be able to compute average duty from returned counts without hidden assumptions.

### PR-07 Measurement range and error reporting

- The design must distinguish no-edge timeout, insufficient window, timebase overflow, excessive input rate and internal configuration error where applicable.
- The measurement status must state whether the returned counts are valid.
- Recommended input frequency and window combinations must be documented.

### PR-08 Robust external input

- The external measurement input must be synchronized before use.
- An optional deterministic digital filter may reject pulses shorter than a configured threshold.
- Filtering must not be described as analog signal conditioning.

### PR-09 Reset and startup robustness

- External reset assertion may be asynchronous.
- Reset release must be synchronized to the design clock.
- Power-on defaults must be safe and documented.

### PR-10 Host tooling

- A host library must encode/decode the binary UART protocol.
- A CLI must provide status, register dump, raw read/write, waveform configuration, measurement and self-test commands.
- The tool must report the raw counts and derived values separately.
- Protocol errors must fail explicitly instead of returning guessed data.

### PR-11 Board bring-up procedure

- The project must document required rails, clock, reset, UART and measurement wiring.
- The procedure must include power, alive, register, internal loopback, external loopback and self-test checks.
- The procedure must include a characterization record with reference source, expected and measured values.

### PR-12 Evidence discipline

- Any RTL or constraint change must regenerate all downstream evidence.
- Documentation-only and software-only changes must not alter existing signoff claims.
- Every physical result must identify the tested board, clock source, reference instrument and test date.

## 3. Constraints

- Target clock: 50 MHz unless a separate timing closure is completed.
- Current implementation is sized for a 2x2 Tiny Tapeout tile.
- Current v0.2 utilization is approximately 80%, and the worst hold slack is below 10 ps; feature additions require an explicit area/timing budget.
- UART remains 115200 8N1 unless a protocol version change is approved.
- No feature may consume the external measurement pin or the UART pins without an interface review.
- Internal self-test does not replace pad, board or external-reference validation.

## 4. Non-goals

- analog waveform generation;
- oscilloscope-grade voltage measurement;
- guaranteed absolute frequency accuracy without a calibrated reference;
- scan insertion, ATPG or production DFT;
- AXI, CPU, DMA or large sample memory;
- replacing a commercial signal generator or frequency counter.

## 5. Candidate priority

### P0: required for useful bring-up

- identity/version/capability registers;
- scratch register;
- alive indication and observable POST state;
- host CLI and bring-up document;
- UART error observability.

### P1: required for trustworthy measurements

- coherent result snapshot;
- multi-period high/low accumulation;
- continuous mode and new-data flag;
- range and overflow errors.

### P2: waveform and input quality

- shadowed waveform configuration;
- reset synchronizer;
- optional digital pulse filter;
- output polarity or single-pulse mode if a concrete use case justifies it.

No P2 feature should delay the P0/P1 release unless it is required by the target board.
