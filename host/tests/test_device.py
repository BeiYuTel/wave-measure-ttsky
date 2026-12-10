from __future__ import annotations

import sys
import unittest
from collections import deque
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from wave_measure.device import WaveMeasureDevice  # noqa: E402
from wave_measure.register_map import (  # noqa: E402
    CTRL,
    CAPABILITIES,
    BOOT_STATUS,
    CHIP_ID,
    DUTY,
    FTW,
    MEAS_HIGH,
    MEAS_LOW,
    MEAS_META,
    MEAS_TOTAL,
    SELF_LAST,
    SELF_MAX_ERR,
    SELF_META,
    SCRATCH,
    STATUS,
    VERSION,
)


def response_frame(command: int, address: int, data: int) -> bytes:
    body = bytes(
        [
            command,
            address,
            data & 0xFF,
            (data >> 8) & 0xFF,
            (data >> 16) & 0xFF,
            (data >> 24) & 0xFF,
        ]
    )
    checksum = 0
    for byte in body:
        checksum ^= byte
    return bytes([0x5A]) + body + bytes([checksum])


class RegisterTransport:
    def __init__(self, registers: dict[int, int] | None = None) -> None:
        self.registers = dict(registers or {})
        self.responses: deque[bytes] = deque()
        self.requests: list[bytes] = []

    def write(self, data: bytes) -> None:
        self.requests.append(data)
        if len(data) != 8 or data[0] != 0xA5:
            raise AssertionError("malformed request")
        command = data[1]
        address = data[2]
        request_data = int.from_bytes(data[3:7], "little")
        if command == 0x01:
            self.registers[address] = request_data
        value = request_data if command == 0x01 else self.registers.get(address, 0)
        self.responses.append(response_frame(command, address, value))

    def read_exact(self, size: int, *, timeout: float | None = None) -> bytes:
        frame = self.responses.popleft()
        if len(frame) != size:
            raise AssertionError(f"expected {size} bytes, got {len(frame)}")
        return frame


class DeviceTests(unittest.TestCase):
    def setUp(self) -> None:
        self.transport = RegisterTransport()
        self.device = WaveMeasureDevice(self.transport)

    def test_register_write_readback(self) -> None:
        value = 0x13572468
        self.assertEqual(self.device.write_register(FTW, value), value)
        self.assertEqual(self.device.read_register(FTW), value)

    def test_identity_and_scratch(self) -> None:
        self.transport.registers.update(
            {
                CHIP_ID: 0x574D0001,
                VERSION: 0x00030000,
                CAPABILITIES: 0x0000001F,
                BOOT_STATUS: 0x12340003,
            }
        )
        identity = self.device.read_identity()
        self.assertEqual(identity.chip_id, 0x574D0001)
        self.assertEqual(identity.version, 0x00030000)
        self.assertEqual(identity.capabilities, 0x0000001F)
        self.assertTrue(identity.boot_done)
        self.assertTrue(self.device.scratch_test(0xA5C35A3C))
        self.assertEqual(self.device.read_register(SCRATCH), 0xA5C35A3C)

    def test_frequency_to_ftw(self) -> None:
        ftw = self.device.set_frequency(10_000)
        self.assertEqual(ftw, 858_993)
        self.assertAlmostEqual(
            self.device.frequency_for_ftw(ftw),
            9_999.994654208422,
            places=9,
        )

    def test_wave_configuration(self) -> None:
        self.device.set_wave_config(duty=0x4000, pwm=True)
        self.assertEqual(self.device.read_register(DUTY), 0x00014000)
        self.device.enable_wave(True)
        self.assertEqual(self.device.read_register(CTRL), 0x1)

    def test_phase_clear_preserves_wave_enable(self) -> None:
        self.device.enable_wave(True)
        self.device.clear_phase()
        self.assertEqual(self.device.read_register(CTRL), 0x9)

    def test_measurement_decode(self) -> None:
        self.transport.registers.update(
            {
                STATUS: 0x04,
                MEAS_TOTAL: 500_000,
                MEAS_HIGH: 250_000,
                MEAS_LOW: 250_000,
                MEAS_META: (1 << 17) | (1 << 16) | 1,
            }
        )
        result = self.device.measure_once(periods=1, window="100ms", timeout_s=0.1)
        self.assertTrue(result.valid)
        self.assertEqual(result.total, 500_000)
        self.assertAlmostEqual(self.device.frequency_from_measurement(result), 100.0)
        self.assertAlmostEqual(self.device.duty_from_measurement(result), 0.5)

    def test_self_test_decode(self) -> None:
        self.transport.registers.update(
            {
                STATUS: 1 << 9,
                SELF_META: (1 << 8) | 3,
                SELF_MAX_ERR: 0,
                SELF_LAST: 262_144,
            }
        )
        result = self.device.run_self_test(timeout_s=0.1)
        self.assertTrue(result.passed)
        self.assertFalse(result.failed)
        self.assertTrue(result.done)
        self.assertEqual(result.max_error, 0)
        self.assertEqual(result.last_total, 262_144)


if __name__ == "__main__":
    unittest.main()
