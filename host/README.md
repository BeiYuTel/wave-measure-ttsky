# wave-measure host tool

Python host library and CLI for the v0.2 UART register map. The hardware protocol is:

```text
request:  A5 CMD ADDR D0 D1 D2 D3 XOR
response: 5A CMD ADDR D0 D1 D2 D3 XOR
```

`CMD=0x00` reads and `CMD=0x01` writes. Serial configuration is 115200 8N1.

## Install

```sh
python -m venv .venv-host
. .venv-host/bin/activate
python -m pip install -e host
```

Windows activation:

```powershell
python -m venv .venv-host
.\.venv-host\Scripts\Activate.ps1
python -m pip install -e host
```

The protocol and device tests use only the Python standard library. `pyserial` is required only when opening a physical serial port.

## Commands

```sh
wave-measure --port /dev/ttyUSB0 info
wave-measure --port /dev/ttyUSB0 status
wave-measure --port /dev/ttyUSB0 dump
wave-measure --port /dev/ttyUSB0 read --address 0x08
wave-measure --port /dev/ttyUSB0 write --address 0x08 --value 0x01000000
wave-measure --port /dev/ttyUSB0 wave --frequency 10000 --duty 0x4000 --pwm --enable
wave-measure --port /dev/ttyUSB0 measure --periods 10 --window 100ms
wave-measure --port /dev/ttyUSB0 selftest
```

`info` reads CHIP_ID, VERSION, CAPABILITIES and BOOT_STATUS added in the v0.3 Stage A branch. It reports UART error counters only when capability bit 2 is set; the first Stage A silicon candidate defers that feature. Against a v0.2 chip the new addresses return zero; use `status` and the original 0x00-0x2C registers for older hardware.

`--fref` defaults to 50,000,000 Hz and must match the clock used by the chip.

## Python API

```python
from wave_measure import SerialTransport, WaveMeasureDevice

with SerialTransport("COM5") as transport:
    device = WaveMeasureDevice(transport, fref_hz=50_000_000)
    device.set_frequency(10_000)
    device.set_wave_config(duty=0x4000, pwm=True)
    device.enable_wave(True)

    result = device.measure_once(periods=10, window="100ms")
    print(result.total, result.high, result.low, result.error)
```

The external/internal measurement source is selected by physical `ui_in[1]`; it is not a host-writeable register in v0.2.

## Tests

From the repository root:

```sh
python -m unittest discover -s host/tests -v
```

The tests use an in-memory register model and do not require a chip or serial adapter.
