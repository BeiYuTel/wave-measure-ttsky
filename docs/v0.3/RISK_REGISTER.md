# v0.3 risk register

Status: living draft

Severity measures impact on a usable tapeout release. Likelihood is assessed against the current implementation and team workflow.

| ID | Risk | Severity | Likelihood | Mitigation | Trigger |
|---|---|---|---|---|---|
| R-01 | Added logic exceeds area or hold margin | High | High | freeze a small P0/P1 feature set; estimate area before RTL; re-run full signoff | utilization or hold slack worsens materially |
| R-02 | UART parser timeout is fixed at 20,000 clocks | Medium | Medium | retain 50 MHz target; document limitation; parameterize in next redesign | FREF_HZ changes or timeout is reused elsewhere |
| R-03 | HIGH/LOW do not represent the same averaging interval as TOTAL | High | High | accumulate complete-period high/low counts | multi-period duty is required |
| R-04 | Separate register reads can mix result groups | High | Medium | atomic snapshot or double buffer | continuous measurement is enabled |
| R-05 | No chip ID or scratch register makes board diagnosis ambiguous | Medium | High | add ID/version/capability/scratch in v0.3 | first silicon bring-up |
| R-06 | No alive indication when UART is unavailable | Medium | High | use a reserved output for heartbeat/POST | board has no usable UART response |
| R-07 | External input bandwidth and Nyquist limits are implicit | High | Medium | define recommended range and error flags; add external comparator guidance | user measures high-frequency or analog signals |
| R-08 | Clock/reference error is mistaken for design error | High | Medium | require calibrated reference and calibration record | reporting absolute frequency accuracy |
| R-09 | Reset release near a clock edge is not synchronized | Medium | Low | add asynchronous-assert/synchronous-release logic | intermittent startup behavior |
| R-10 | Digital input noise creates false edges | Medium | Medium | optional deterministic digital filter; board-level conditioning | short pulses or slow edges |
| R-11 | Backend cloud environment is the only full-flow environment | High | High | archive artifacts immediately; lock PDK/tool versions; use full signoff after any RTL change | CI or artifact expiration |
| R-12 | Internal self-test is mistaken for complete silicon validation | High | Medium | keep explicit evidence boundary and require board tests | acceptance or public documentation |
| R-13 | Host tool drifts from RTL register definitions | Medium | Medium | centralize register constants; add protocol regression and future ID/capability check | register map changes |
| R-14 | XOR frame check accepts some corrupted frames | Low | Low | retain for v0.2; consider CRC with protocol version increment | noisy board connection or safety-critical use |

## Review points

- Re-score after the first board test.
- Update likelihood and mitigation evidence after every silicon experiment.
- Do not close an RTL risk until the same revision's RTL, gate-level and backend evidence are present.
