"""Serial transport for the wave-measure protocol."""

from __future__ import annotations

import time


class SerialTransport:
    """Small wrapper around pyserial with exact-length reads."""

    def __init__(
        self,
        port: str,
        *,
        baudrate: int = 115200,
        timeout: float = 1.0,
    ) -> None:
        try:
            import serial
        except ImportError as exc:
            raise RuntimeError(
                "pyserial is required for physical UART access; install with "
                "'python -m pip install pyserial'"
            ) from exc

        self.timeout = timeout
        self._serial = serial.serial_for_url(
            port,
            baudrate=baudrate,
            bytesize=serial.EIGHTBITS,
            parity=serial.PARITY_NONE,
            stopbits=serial.STOPBITS_ONE,
            timeout=timeout,
        )

    def write(self, data: bytes) -> None:
        self._serial.write(data)
        self._serial.flush()

    def read_exact(self, size: int, *, timeout: float | None = None) -> bytes:
        deadline = time.monotonic() + (self.timeout if timeout is None else timeout)
        chunks: list[bytes] = []
        remaining = size
        while remaining:
            chunk = self._serial.read(remaining)
            if chunk:
                chunks.append(chunk)
                remaining -= len(chunk)
                continue
            if time.monotonic() >= deadline:
                raise TimeoutError(f"timed out after receiving {size - remaining}/{size} bytes")
        return b"".join(chunks)

    def close(self) -> None:
        self._serial.close()

    def __enter__(self) -> "SerialTransport":
        return self

    def __exit__(self, exc_type, exc, traceback) -> None:
        self.close()
