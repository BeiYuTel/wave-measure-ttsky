"""High-level host operations for the wave-measure register device."""

from __future__ import annotations

import time
from dataclasses import dataclass
from typing import Protocol

from .protocol import (
    READ_COMMAND,
    WRITE_COMMAND,
    decode_response,
    encode_request,
)
from .register_map import (
    CTRL,
    BOOT_STATUS,
    CAPABILITIES,
    CHIP_ID,
    DUTY,
    FTW,
    MEAS_CFG,
    MEAS_HIGH,
    MEAS_LOW,
    MEAS_META,
    MEAS_TOTAL,
    PERIOD_SELECTION,
    SELF_LAST,
    SELF_MAX_ERR,
    SELF_META,
    SCRATCH,
    STATUS,
    UART_ERRORS,
    VERSION,
    WINDOW_SELECTION,
    ControlBits,
    MeasurementMeta,
    SelfMeta,
    Status,
    UartErrors,
)


class Transport(Protocol):
    def write(self, data: bytes) -> None: ...

    def read_exact(self, size: int, *, timeout: float | None = None) -> bytes: ...


class WaveMeasureError(RuntimeError):
    """Raised when a requested operation cannot complete."""


@dataclass(frozen=True)
class MeasurementResult:
    total: int
    high: int
    low: int
    periods: int
    high_valid: bool
    low_valid: bool
    error: int
    status_word: int

    @property
    def valid(self) -> bool:
        return self.error == 0 and self.high_valid and self.low_valid


@dataclass(frozen=True)
class SelfTestResult:
    passed: bool
    failed: bool
    test_index: int
    fail_reason: int
    done: bool
    max_error: int
    last_total: int
    status_word: int


@dataclass(frozen=True)
class ChipIdentity:
    chip_id: int
    version: int
    capabilities: int
    boot_status: int

    @property
    def boot_done(self) -> bool:
        return bool(self.boot_status & (1 << 1))

    @property
    def alive_level(self) -> int:
        return self.boot_status & 1


class WaveMeasureDevice:
    def __init__(
        self,
        transport: Transport,
        *,
        fref_hz: int = 50_000_000,
        timeout: float = 1.0,
        poll_interval: float = 0.02,
    ) -> None:
        if fref_hz <= 0:
            raise ValueError("fref_hz must be positive")
        self.transport = transport
        self.fref_hz = fref_hz
        self.timeout = timeout
        self.poll_interval = poll_interval

    def transfer(self, command: int, address: int, data: int = 0) -> int:
        self.transport.write(encode_request(command, address, data))
        frame = self.transport.read_exact(8, timeout=self.timeout)
        response = decode_response(
            frame,
            expected_command=command,
            expected_address=address,
        )
        return response.data

    def read_register(self, address: int) -> int:
        return self.transfer(READ_COMMAND, address)

    def write_register(self, address: int, value: int) -> int:
        return self.transfer(WRITE_COMMAND, address, value)

    def read_status_word(self) -> int:
        return self.read_register(STATUS)

    def read_status(self) -> Status:
        return Status.from_word(self.read_status_word())

    def read_identity(self) -> ChipIdentity:
        return ChipIdentity(
            chip_id=self.read_register(CHIP_ID),
            version=self.read_register(VERSION),
            capabilities=self.read_register(CAPABILITIES),
            boot_status=self.read_register(BOOT_STATUS),
        )

    def scratch_test(self, value: int = 0xA5C35A3C) -> bool:
        if not 0 <= value <= 0xFFFFFFFF:
            raise ValueError("scratch value must be a 32-bit unsigned integer")
        written = self.write_register(SCRATCH, value)
        readback = self.read_register(SCRATCH)
        return written == value and readback == value

    def read_uart_errors(self) -> UartErrors:
        return UartErrors.from_word(self.read_register(UART_ERRORS))

    def ftw_for_frequency(self, frequency_hz: float) -> int:
        if not 0 < frequency_hz <= self.fref_hz / 2:
            raise ValueError(
                f"frequency must be in (0, {self.fref_hz / 2:g}] Hz for this interface"
            )
        ftw = round(frequency_hz * (1 << 32) / self.fref_hz)
        if not 1 <= ftw <= 0xFFFFFFFF:
            raise ValueError("frequency quantizes outside the usable FTW range")
        return ftw

    def frequency_for_ftw(self, ftw: int) -> float:
        return ftw * self.fref_hz / float(1 << 32)

    def set_ftw(self, ftw: int) -> None:
        if not 1 <= ftw <= 0xFFFFFFFF:
            raise ValueError("FTW must be in [1, 0xFFFFFFFF]")
        if self.write_register(FTW, ftw) != ftw:
            raise WaveMeasureError("FTW write response did not echo the requested value")

    def set_frequency(self, frequency_hz: float) -> int:
        ftw = self.ftw_for_frequency(frequency_hz)
        self.set_ftw(ftw)
        return ftw

    def set_wave_config(self, *, duty: int, pwm: bool) -> None:
        if not 0 <= duty <= 0xFFFF:
            raise ValueError("duty must be a 16-bit value")
        value = duty | ((1 if pwm else 0) << 16)
        if self.write_register(DUTY, value) != value:
            raise WaveMeasureError("DUTY write response did not echo the requested value")

    def enable_wave(self, enabled: bool) -> None:
        value = int(ControlBits.WAVE_ENABLE) if enabled else 0
        if self.write_register(CTRL, value) != value:
            raise WaveMeasureError("CTRL write response did not match")

    def clear_phase(self) -> None:
        enabled = bool(self.read_register(CTRL) & ControlBits.WAVE_ENABLE)
        value = int(ControlBits.PHASE_CLEAR)
        if enabled:
            value |= int(ControlBits.WAVE_ENABLE)
        if self.write_register(CTRL, value) != value:
            raise WaveMeasureError("phase-clear response did not match")

    def configure_measurement(self, *, periods: int, window: str) -> int:
        try:
            period_bits = PERIOD_SELECTION[periods]
        except KeyError as exc:
            raise ValueError(f"unsupported period count: {periods}") from exc
        try:
            window_bits = WINDOW_SELECTION[window]
        except KeyError as exc:
            raise ValueError(f"unsupported window: {window}") from exc

        value = period_bits | (window_bits << 2)
        if self.write_register(MEAS_CFG, value) != value:
            raise WaveMeasureError("MEAS_CFG write response did not match")
        return value

    def poll_measurement(self, *, timeout_s: float) -> Status:
        deadline = time.monotonic() + timeout_s
        while time.monotonic() < deadline:
            status = self.read_status()
            if not status.measurement_busy:
                return status
            time.sleep(self.poll_interval)
        raise TimeoutError(f"measurement did not finish within {timeout_s:g} seconds")

    def measure_once(
        self,
        *,
        periods: int = 1,
        window: str = "100ms",
        timeout_s: float = 25.0,
        preserve_wave_enable: bool = False,
    ) -> MeasurementResult:
        self.configure_measurement(periods=periods, window=window)
        ctrl = int(ControlBits.START_MEASUREMENT)
        if preserve_wave_enable and (self.read_register(CTRL) & ControlBits.WAVE_ENABLE):
            ctrl |= int(ControlBits.WAVE_ENABLE)
        if self.write_register(CTRL, ctrl) != ctrl:
            raise WaveMeasureError("measurement-start response did not match")

        final_status = self.poll_measurement(timeout_s=timeout_s)
        total = self.read_register(MEAS_TOTAL)
        high = self.read_register(MEAS_HIGH)
        low = self.read_register(MEAS_LOW)
        meta = MeasurementMeta.from_word(self.read_register(MEAS_META))
        return MeasurementResult(
            total=total,
            high=high,
            low=low,
            periods=meta.periods,
            high_valid=meta.high_valid,
            low_valid=meta.low_valid,
            error=final_status.measurement_error,
            status_word=self.read_status_word(),
        )

    def poll_self_test(self, *, timeout_s: float) -> Status:
        deadline = time.monotonic() + timeout_s
        while time.monotonic() < deadline:
            status = self.read_status()
            if not status.self_busy:
                return status
            time.sleep(self.poll_interval)
        raise TimeoutError(f"self-test did not finish within {timeout_s:g} seconds")

    def run_self_test(self, *, timeout_s: float = 3.0) -> SelfTestResult:
        value = int(ControlBits.START_SELF_TEST)
        if self.write_register(CTRL, value) != value:
            raise WaveMeasureError("self-test-start response did not match")
        status = self.poll_self_test(timeout_s=timeout_s)
        meta = SelfMeta.from_word(self.read_register(SELF_META))
        return SelfTestResult(
            passed=status.self_pass,
            failed=status.self_fail,
            test_index=meta.test_index,
            fail_reason=meta.fail_reason,
            done=meta.done,
            max_error=self.read_register(SELF_MAX_ERR),
            last_total=self.read_register(SELF_LAST),
            status_word=self.read_status_word(),
        )

    def frequency_from_measurement(self, result: MeasurementResult) -> float:
        if not result.valid or result.total == 0 or result.periods == 0:
            raise ValueError("measurement does not contain a valid total and period count")
        return result.periods * self.fref_hz / float(result.total)

    @staticmethod
    def duty_from_measurement(result: MeasurementResult) -> float:
        denominator = result.high + result.low
        if not result.valid or denominator == 0:
            raise ValueError("measurement does not contain valid high/low widths")
        return result.high / float(denominator)
