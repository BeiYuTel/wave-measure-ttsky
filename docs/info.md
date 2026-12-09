# How it works

This design combines a programmable digital waveform source and an edge-timestamp measurement engine on one hardware timebase. It is a **digital phase-accumulator waveform generator**, not a complete analog DDS: there is no phase-to-amplitude lookup table, DAC, ADC, PLL, or analog triangle/sawtooth output.

The waveform block has a 32-bit phase accumulator and a 16-bit duty control word. It outputs either a square wave or PWM on `WAVE_OUT`. The requested frequency is

`FTW = round(fout * 2^32 / FREF_HZ)`

and the generated frequency is

`fout = FTW * FREF_HZ / 2^32`.

The measurement block synchronizes the selected input, detects rising and falling edges, and records timestamps from a free-running 32-bit counter. It reports raw tick counts for total multi-period time, the most recent high width, and the most recent low width. The host computes frequency and duty cycle; the chip contains no floating-point or divider. Average settings cover 1, 10, 100, or 1000 periods, and timeout windows cover 10 ms, 100 ms, 1 s, or 20 s.

The measurement input can come from the internal waveform or from `MEAS_IN`. Internal loopback checks the NCO, edge detector, timestamp counters, and data path. It does **not** prove the absolute frequency of the external reference oscillator and does not cover output/input pads or package connections. Board-level loopback requires connecting `WAVE_OUT` to `MEAS_IN` and selecting the external source.

A four-point self-test automatically generates 25% PWM periods of 256, 4096, 65536, and 262144 timebase ticks. It checks period and high-pulse width against exact expected counts, reports the maximum absolute count error, and records a failure point/reason. This is functional BIST, not a scan chain, ATPG, or production fault-diagnosis scheme.

# UART interface

UART is 115200 baud, 8 data bits, no parity, 1 stop bit. Requests and responses are fixed eight-byte binary frames, least-significant data byte first.

Request: `A5 CMD ADDR D0 D1 D2 D3 XOR`

Response: `5A CMD ADDR D0 D1 D2 D3 XOR`

`CMD=00` reads and `CMD=01` writes. `XOR` is the XOR of CMD, ADDR, and D0 through D3. A bad request checksum receives no response.

| Address | Register | Meaning |
|---|---|---|
| 00 | CTRL | bit0 wave enable; write bit1 measure start, bit2 self-test start, bit3 phase clear |
| 04 | STATUS | wave/measurement status, measurement error, self-test busy/pass/fail |
| 08 | FTW | 32-bit frequency tuning word |
| 0C | DUTY | bits15:0 duty; bit16: 0=square, 1=PWM |
| 10 | MEAS_CFG | bits1:0 average select; bits3:2 timeout window select |
| 14 | MEAS_TOTAL | total ticks across the selected periods |
| 18 | MEAS_HIGH | latest valid high width in ticks |
| 1C | MEAS_LOW | latest valid low width in ticks |
| 20 | MEAS_META | completed period count and high/low valid flags |
| 24 | SELF_META | self-test point, failure reason, done |
| 28 | SELF_MAX_ERR | maximum period/high-width error, 2-bit saturating: 0..2 exact, 3 = out of tolerance |
| 2C | SELF_LAST | latest self-test total-period count |

# How to test

1. Apply the reference clock and release reset.
2. Write FTW at address `08`, duty/mode at `0C`, then set CTRL bit0 and pulse CTRL bit3 to clear phase.
3. Observe `WAVE_OUT`, or start a measurement by writing CTRL with bits0 and1 set. Poll STATUS until MEAS_BUSY clears, then read addresses `14` through `20`.
4. For external loopback, connect `WAVE_OUT` to `MEAS_IN` and set `ui_in[1]=1`.
5. Start the automatic self-test by writing CTRL bit2. Poll SELF_BUSY, then read SELF_META, SELF_MAX_ERR, and SELF_LAST.

The main RTL cocotb suite verifies UART register access, square-wave measurement, ten-period PWM measurement, external loopback, no-edge timeout, and the complete four-point self-test. A separate directed unit test injects a period-only error at the first point and checks that SELF_MAX_ERR reaches 2 (the original bug reported 0), plus a four-point case where the largest error appears only on the high width, and a saturated case that must report 3. Because the tolerance is 2 counts, SELF_MAX_ERR stores a 2-bit saturating value instead of the exact 32-bit maximum, which keeps the comparator off the critical path. The Tiny Tapeout cloud flow generates post-PnR GDS and runs Precheck/Magic DRC, viewer deployment, gate-level simulation, and LVS. Signoff evidence is revision-specific: STA/DRV, DRC, antenna, LVS, Precheck, and RTL/gate-level XML must all be checked for the current commit. Silicon return, pad/package/board-level validation, and reference-instrument frequency comparison remain outside the digital flow evidence.

# External hardware

A host UART interface is required for register access. A jumper between `WAVE_OUT` and `MEAS_IN` is optional for board-level loopback. An oscilloscope or logic analyzer is useful for observing the generated waveform but is not required for the internal self-test.
