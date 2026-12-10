# v0.3 scope decision

Status: proposed for implementation

## Inputs

- Signed-off v0.2 commit: `89489c8fcb2c1ae1cf9fbf249278dcb1d3971ffc`
- Process: SKY130A
- Package target: Tiny Tapeout 2x2 tile
- Clock: 50 MHz
- Current post-PnR utilization: 0.80009
- Current worst hold slack: 0.007282064046770 ns

The implementation already has limited area and hold headroom. v0.3 therefore prioritizes usefulness and diagnosis rather than adding large datapaths.

## Selected feature set

### Stage A: low-risk bring-up features

1. Read-only CHIP_ID, VERSION and CAPABILITIES registers.
2. Read/write SCRATCH register.
3. An externally visible heartbeat and boot-complete status. A functional power-on self-test is deferred until board bring-up requirements are established.
4. No changes to existing 0x00-0x2C register meanings.

These features provide a deterministic board bring-up path without changing the waveform or measurement algorithms.

UART checksum/partial-frame/unknown-command counters are deferred after three
v0.3 routing experiments showed that adding the Stage A feature bundle exceeded
the available congestion margin. They remain planned but are not part of the
first accepted Stage A hardware revision.

### Stage B: measurement consistency

1. Coherent measurement-result snapshot.
2. Continuous measurement mode with a NEW_DATA flag.
3. Accumulated high and low counts over the same complete-period interval as TOTAL.
4. Explicit invalid-window and overflow status.

Stage B is accepted only if it fits the area/timing budget without changing the 50 MHz signoff target.

## Deferred features

The following are not part of the first v0.3 implementation unless a concrete user requirement is added:

- shadowed FTW/duty updates at cycle boundaries;
- programmable digital input filtering;
- CRC replacement for XOR;
- output polarity and single-pulse modes;
- waveform memory or additional waveform types;
- ADC, DAC, PLL, AXI, CPU or DMA.

They remain in the risk/backlog discussion but would increase signoff scope and delay the first usable release.

## Go/no-go budget

Before committing Stage B to backend signoff:

- confirm the design remains within the 2x2 tile;
- target pre-router utilization no higher than 85%;
- preserve positive setup/hold slack at all nine signoff corners;
- retain zero slew/cap/fanout violations at the unchanged signoff limits;
- add no new functional top-level pins when a reserved output can be used;
- complete directed tests for every new field and error state.

If the budget is exceeded, stop and re-scope instead of forcing a full backend run with weaker constraints.

## Acceptance sequence

1. Close Stage A functionally and run RTL/gate-level/backend evidence.
2. Use Stage A for the first available board or emulation bring-up.
3. Add Stage B only after Stage A resource use is measured.
4. Re-run the full change-propagation matrix for every accepted RTL revision.
