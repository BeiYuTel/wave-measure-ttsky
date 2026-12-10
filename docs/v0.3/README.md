# wave-measure v0.3 usability workstream

Status: draft planning baseline

## Frozen hardware baseline

- Baseline commit: `89489c8fcb2c1ae1cf9fbf249278dcb1d3971ffc`
- Baseline tag: `course-v0.2-89489c8`
- Working branch: `feature/v0.3-usability`
- Frozen target: Tiny Tapeout, SKY130A, 2x2 tile, 50 MHz

The v0.2 RTL, constraints, GDS and signoff evidence remain immutable. Any future RTL change must use the repository change-propagation matrix and produce a complete new evidence set.

## Goal

Turn the signed-off digital module into a system that can be connected, operated, diagnosed and characterized after tapeout.

The project is not trying to become a larger SoC. The next release should preserve the small, understandable module while improving:

- board bring-up visibility;
- host-side usability;
- measurement consistency;
- recoverability and error reporting;
- post-silicon verification and reproducibility.

## Workstreams

### W1: Software and board usability

- Python host protocol library and command-line interface;
- board wiring and bring-up guide;
- known-good register vectors;
- post-silicon measurement and calibration record template.

This workstream does not change the signed-off hardware.

### W2: RTL candidate v0.3

Candidate features, subject to area and timing closure:

- chip ID, version and capability registers;
- scratch register and UART error counters;
- heartbeat or alive indication;
- continuous measurement and atomic result snapshot;
- accumulated high/low counts over the configured number of periods;
- explicit overflow and measurement-range status;
- shadowed FTW/duty updates at waveform boundaries;
- reset synchronization and optional input filtering.

### W3: Verification upgrade

- requirement-to-test traceability;
- SystemVerilog assertions for protocol and state transitions;
- randomized UART and external-input tests;
- formal or equivalence checks for critical counters/comparators;
- functional coverage report;
- full RTL, gate-level and post-layout signoff for each accepted RTL release.

### W4: Post-tapeout bring-up and characterization

- power, clock and reset checks;
- UART communication and register access;
- internal self-test;
- internal and external loopback;
- waveform frequency, duty, jitter and edge-quality measurement;
- measurement accuracy and repeatability characterization;
- documented pass/fail criteria and raw data retention.

## Release gates

### Documentation/software-only release

- host tests pass using the repository test command;
- host tool performs read/write/measure/self-test flows against a simulator or recorded transport;
- bring-up guide maps every required board signal;
- no RTL or constraint file changes.

### Hardware v0.3 release

- requirements and traceability matrix approved;
- every requirement has a test and evidence location;
- RTL and directed regressions pass;
- synthesis area remains within the selected tile budget;
- full backend, STA/DRV, DRC/LVS/antenna, Precheck and gate-level regression pass;
- the evidence commit exactly matches the delivered artifacts.

## Current status

- [x] Freeze v0.2 baseline and create an isolated branch.
- [x] Define v0.3 requirements and traceability draft.
- [x] Select a staged, resource-aware v0.3 scope.
- [x] Define risk register and post-tapeout bring-up plan.
- [x] Provide a host-side Python library/CLI compatible with the v0.2 register map.
- [ ] Validate the host tool against physical hardware.
- [x] Select the minimum RTL feature set that fits area and hold margin.
- [x] Validate Stage A RTL and directed unit tests.
- [ ] Close Stage A GDS, precheck and gate-level signoff.
- [ ] Execute the complete v0.3 signoff flow.

The current scope proposal is in [`SCOPE_DECISION.md`](SCOPE_DECISION.md). Stage A focuses on identity, scratch, UART error observability and alive/POST; Stage B adds coherent continuous measurement only if the resource budget remains acceptable.

The proposed backward-compatible register extensions are in [`REGISTER_MAP_PROPOSAL.md`](REGISTER_MAP_PROPOSAL.md). They are planning material only and have not changed the signed-off RTL.
