# v0.3 requirement traceability

Status: planning matrix

This matrix tracks the intended evidence path. A row is not considered complete until the linked test and generated result exist for the same revision.

| Requirement | Planned implementation | Required verification | Evidence location | Status |
|---|---|---|---|---|
| PR-01 identity | ID/version/capability registers | reset defaults, readback, protocol-version test | RTL XML, register test log | Planned |
| PR-02 scratch and UART errors | scratch register and error counters | walking-1/0, random patterns, bad checksum, partial-frame timeout | RTL XML, directed XML | Planned |
| PR-03 bring-up observability | alive output and POST status | reset, POST pass/fail, disabled output test | RTL XML, gate-level XML | Planned |
| PR-04 deterministic waveform | shadowed FTW/duty configuration | update-at-boundary and boundary-value tests | RTL XML, logic analyzer record | Planned |
| PR-05 coherent result | double buffer or atomic result latch | host read while repeated capture | directed RTL test, randomized test | Planned |
| PR-06 averaged duty | accumulated high/low for N complete periods | 1/10/100/1000-period duty checks | RTL XML, post-silicon table | Planned |
| PR-07 range/error status | timeout, overflow, too-fast and invalid-config flags | one test per error class plus recovery | RTL XML, post-silicon table | Planned |
| PR-08 external input | synchronizer and optional filter | pulses above/below filter threshold | directed RTL test, silicon test | Planned |
| PR-09 reset/startup | asynchronous assert, synchronous release | reset during configuration/measurement/self-test | RTL XML, gate-level XML | Planned |
| PR-10 host tooling | Python protocol/device/CLI | protocol unit tests and recorded transport tests | `host/tests`, host CI job | Complete for v0.2 offline tests; physical UART pending |
| PR-11 bring-up | post-tapeout procedure | checklist and characterization record | board report | Planned |
| PR-12 evidence discipline | change-propagation checklist | bundle/commit/artifact consistency verifier | evidence verifier output | Existing plus v0.3 extension |

## Current v0.2 compatibility checks

The host tool is initially tested against the v0.2 register map:

| Capability | v0.2 evidence |
|---|---|
| UART request/response framing | `test/test.py` |
| Waveform configuration | `test/test.py`, `selftest_sweep.v` |
| Multi-period measurement | `test/test.py` |
| External loopback | `test/test.py` |
| Timeout/restart | `test/test.py` |
| Self-test maximum error | `test/selftest_unit/test_selftest_sweep.py` |
| Post-PnR netlist regression | Cloud gate-level XML |

## Rules

1. Add a new requirement before implementing an unplanned feature.
2. Link each requirement to at least one test that fails when the implementation is intentionally broken.
3. Do not mark a row complete from a console summary; link the machine-readable result.
4. Any change to an accepted RTL requirement invalidates the previous hardware evidence.
