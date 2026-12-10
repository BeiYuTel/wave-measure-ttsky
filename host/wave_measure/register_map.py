"""Register addresses and status-field decoding for the v0.2 hardware."""

from __future__ import annotations

from dataclasses import dataclass
from enum import IntFlag

CTRL = 0x00
STATUS = 0x04
FTW = 0x08
DUTY = 0x0C
MEAS_CFG = 0x10
MEAS_TOTAL = 0x14
MEAS_HIGH = 0x18
MEAS_LOW = 0x1C
MEAS_META = 0x20
SELF_META = 0x24
SELF_MAX_ERR = 0x28
SELF_LAST = 0x2C
CHIP_ID = 0x30
VERSION = 0x34
CAPABILITIES = 0x38
SCRATCH = 0x3C
UART_ERRORS = 0x40
BOOT_STATUS = 0x44

REGISTER_NAMES = {
    CTRL: "CTRL",
    STATUS: "STATUS",
    FTW: "FTW",
    DUTY: "DUTY",
    MEAS_CFG: "MEAS_CFG",
    MEAS_TOTAL: "MEAS_TOTAL",
    MEAS_HIGH: "MEAS_HIGH",
    MEAS_LOW: "MEAS_LOW",
    MEAS_META: "MEAS_META",
    SELF_META: "SELF_META",
    SELF_MAX_ERR: "SELF_MAX_ERR",
    SELF_LAST: "SELF_LAST",
    CHIP_ID: "CHIP_ID",
    VERSION: "VERSION",
    CAPABILITIES: "CAPABILITIES",
    SCRATCH: "SCRATCH",
    UART_ERRORS: "UART_ERRORS",
    BOOT_STATUS: "BOOT_STATUS",
}


class ControlBits(IntFlag):
    WAVE_ENABLE = 1 << 0
    START_MEASUREMENT = 1 << 1
    START_SELF_TEST = 1 << 2
    PHASE_CLEAR = 1 << 3


@dataclass(frozen=True)
class Status:
    wave_enable: bool
    measurement_busy: bool
    measurement_valid: bool
    measurement_error: int
    self_busy: bool
    self_pass: bool
    self_fail: bool

    @classmethod
    def from_word(cls, word: int) -> "Status":
        return cls(
            wave_enable=bool(word & (1 << 0)),
            measurement_busy=bool(word & (1 << 1)),
            measurement_valid=bool(word & (1 << 2)),
            measurement_error=(word >> 4) & 0x7,
            self_busy=bool(word & (1 << 8)),
            self_pass=bool(word & (1 << 9)),
            self_fail=bool(word & (1 << 10)),
        )


@dataclass(frozen=True)
class MeasurementMeta:
    periods: int
    high_valid: bool
    low_valid: bool

    @classmethod
    def from_word(cls, word: int) -> "MeasurementMeta":
        return cls(
            periods=word & 0xFFFF,
            high_valid=bool(word & (1 << 16)),
            low_valid=bool(word & (1 << 17)),
        )


@dataclass(frozen=True)
class SelfMeta:
    test_index: int
    fail_reason: int
    done: bool

    @classmethod
    def from_word(cls, word: int) -> "SelfMeta":
        return cls(
            test_index=word & 0xF,
            fail_reason=(word >> 4) & 0xF,
            done=bool(word & (1 << 8)),
        )


PERIOD_SELECTION = {1: 0, 10: 1, 100: 2, 1000: 3}
WINDOW_SELECTION = {
    "10ms": 0,
    "100ms": 1,
    "1s": 2,
    "20s": 3,
}


@dataclass(frozen=True)
class UartErrors:
    checksum: int
    timeout: int
    unknown_command: int
    reserved: int

    @classmethod
    def from_word(cls, word: int) -> "UartErrors":
        return cls(
            checksum=word & 0xFF,
            timeout=(word >> 8) & 0xFF,
            unknown_command=(word >> 16) & 0xFF,
            reserved=(word >> 24) & 0xFF,
        )
