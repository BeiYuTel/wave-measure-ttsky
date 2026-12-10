# Post-tapeout bring-up and characterization plan

Status: draft for v0.2 hardware and v0.3 update

## 1. Objective

Determine whether a returned chip is alive, controllable, functionally correct and accurate enough for the documented use case. Internal self-test alone is not sufficient.

## 2. Required equipment

- Tiny Tapeout-compatible board or ASIC breakout;
- regulated 3.3 V supply with current measurement;
- 50 MHz clock source with known accuracy;
- reset switch or controlled reset source;
- USB-UART adapter supporting 115200 8N1 at 3.3 V logic levels;
- logic analyzer or oscilloscope with at least 100 MS/s;
- calibrated reference signal source;
- optional comparator or digital buffer for analog-like external signals;
- jumper wire for WAVE_OUT to MEAS_IN loopback.

## 3. Signal mapping

| Function | Signal |
|---|---|
| Clock | `clk` |
| Reset | `rst_n` |
| External measurement input | `ui_in[0]` |
| Measurement source select | `ui_in[1]` |
| Waveform output | `uo_out[0]` |
| Measurement valid | `uo_out[1]` |
| Self-test busy/pass/fail | `uo_out[2..4]` |
| Reserved output | `uo_out[5]`, currently 0 in v0.2 |
| Completion level | `uo_out[6]` |
| UART RX | `uio_in[0]` / `uio[0]` |
| UART TX | `uio_out[1]` / `uio[1]`, output-enabled |

Do not connect 5 V UART or signal-driver outputs directly to the chip.

## 4. Bring-up sequence

### B0: visual and power inspection

- verify board orientation and power rails;
- measure current before installing the chip if the platform permits;
- verify 3.3 V logic levels and ground continuity;
- apply reset and confirm the board's expected reset behavior.

### B1: clock and alive check

v0.2:

- if available, probe `uo_out[6]` after a known command;
- verify UART TX idles high;
- verify the clock pin at 50 MHz.

v0.3:

- measure the documented alive output without sending UART commands;
- record its expected frequency and duty.

Failure mode: no activity with correct power/clock/reset means stop and inspect pads/reset before issuing further commands.

### B2: UART communication

v0.2:

- read FTW and verify the reset value `0x01000000`;
- write a known FTW value and read it back;
- write/read duty and measurement configuration registers.

v0.3:

- read CHIP_ID and VERSION;
- use the scratch register with walking-one, walking-zero and pseudo-random patterns;
- read UART error counters.

Pass criterion: at least 10,000 register transactions without frame or checksum failure.

### B3: waveform output

- configure a low-frequency known square wave;
- measure period, frequency, high width and low width;
- repeat for 25%, 50% and 75% PWM;
- change frequency multiple times and check for glitches or short pulses;
- disable output and verify the documented safe level.

Pass criterion: values agree with the implemented counter resolution and board measurement uncertainty.

### B4: internal self-test

- start the four-point self-test;
- verify pass status, test index, failure reason, last total and maximum error;
- repeat after reset and after changing unrelated configuration.

Pass criterion: pass status and exact expected totals; maximum error within the specified digital tolerance.

### B5: internal measurement

- configure 1/10/100/1000-period modes;
- verify total, high and low counts;
- verify timeout and restart.

Pass criterion: all counts are coherent and repeated runs agree within the documented counter quantization.

### B6: external loopback

- connect WAVE_OUT to MEAS_IN;
- select the external input;
- measure low, medium and high waveform frequencies;
- check pad loading and edge quality.

Pass criterion: measured counts match the internal waveform and logic-analyzer result within the expected pad/timing uncertainty.

### B7: external reference measurement

- apply a calibrated digital reference at several frequencies;
- choose windows so that each result contains enough complete periods;
- record expected value, measured count, derived value and error;
- repeat each point at least 20 times.

Record:

- reference instrument and calibration date;
- temperature and supply voltage;
- count, derived frequency/duty;
- mean, standard deviation, min/max and ppm error.

### B8: stress and recovery

- power-cycle at least 100 times;
- reset during measurement and self-test;
- interrupt UART frames and send bad checksums;
- rapidly change measurement modes;
- leave the chip running for a long-duration soak test.

## 5. Characterization record template

| Field | Value |
|---|---|
| Board/chip ID | |
| RTL commit | |
| RTL/GDS run ID | |
| Clock source | |
| Clock frequency/accuracy | |
| Supply voltage | |
| Temperature | |
| Reference instrument | |
| Test date | |
| Measurement window | |
| Expected count/value | |
| Measured counts | |
| Derived frequency/duty | |
| Error/ppm | |
| Result | Pass/Fail |
| Notes | |

## 6. Stop conditions

Stop testing and preserve the board state if:

- current exceeds the board limit;
- reset cannot be asserted;
- UART activity causes supply droop;
- output exceeds board input limits;
- the device becomes unreachable after a mode change;
- physical damage or unexpected heating is observed.

## 7. Evidence boundary

A successful internal self-test proves the on-chip digital data path only. It does not prove pad connectivity, UART board wiring, external input bandwidth, absolute reference accuracy or package reliability.
