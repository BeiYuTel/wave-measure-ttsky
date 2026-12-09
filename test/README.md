# wave-measure-ttsky regression

This directory contains the integrated RTL/gate-level cocotb regression for `tt_um_wave_measure`.

## Integrated suite

The 12 tests cover:

1. UART register writes/reads and frame handling;
2. internal square-wave measurement;
3. ten-period PWM measurement;
4. external-loopback measurement;
5. no-edge timeout;
6. nominal four-point self-test with `SELF_MAX_ERR == 0`;
7. no response to a bad UART checksum;
8. resynchronization after an interrupted UART frame;
9. 1/10/100/1000-period selection;
10. measurement restart after timeout;
11. reset during measurement;
12. reset during self-test.

Run the RTL suite:

```sh
make clean
make
python -m cocotb_tools.check_results results.xml
```

For gate-level simulation, place the post-PnR netlist at `test/gate_level_netlist.v`, provide the SKY130A simulation models through `PDK_ROOT`, then run:

```sh
make clean
make GATES=yes
python -m cocotb_tools.check_results results.xml
```

## Directed self-test suite

`selftest_unit/` drives `selftest_sweep` directly through its measurement input ports. Its seven tests check exact nominal zero, period-only and high-only errors, largest-of-four selection, both failure reasons, and an exact 65536-count error.

```sh
cd selftest_unit
make clean
make
python -m cocotb_tools.check_results results.xml
```

The directed suite is RTL-only because the isolated self-test module is not the top-level post-PnR netlist. The integrated nominal self-test is also run at gate level by the cloud `gds` workflow.

## Waveforms

Icarus writes `tb.fst`. Open it with GTKWave or Surfer:

```sh
gtkwave tb.fst tb.gtkw
# or
surfer tb.fst
```
