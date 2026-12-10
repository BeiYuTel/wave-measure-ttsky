"""Binary protocol used by the wave-measure UART register bridge."""

from __future__ import annotations

from dataclasses import dataclass

REQUEST_HEADER = 0xA5
RESPONSE_HEADER = 0x5A
FRAME_SIZE = 8
READ_COMMAND = 0x00
WRITE_COMMAND = 0x01


class ProtocolError(ValueError):
    """Raised when a command or response frame is malformed."""


@dataclass(frozen=True)
class Response:
    command: int
    address: int
    data: int


def _checksum(body: bytes) -> int:
    value = 0
    for byte in body:
        value ^= byte
    return value


def encode_request(command: int, address: int, data: int = 0) -> bytes:
    """Encode an eight-byte read/write request."""
    if command not in (READ_COMMAND, WRITE_COMMAND):
        raise ProtocolError(f"unsupported command: {command:#04x}")
    if not 0 <= address <= 0xFF:
        raise ProtocolError(f"address out of range: {address:#x}")
    if not 0 <= data <= 0xFFFFFFFF:
        raise ProtocolError(f"data out of range: {data:#x}")

    payload = bytes(
        [
            command,
            address,
            data & 0xFF,
            (data >> 8) & 0xFF,
            (data >> 16) & 0xFF,
            (data >> 24) & 0xFF,
        ]
    )
    return bytes([REQUEST_HEADER]) + payload + bytes([_checksum(payload)])


def decode_response(
    frame: bytes,
    *,
    expected_command: int | None = None,
    expected_address: int | None = None,
) -> Response:
    """Decode and validate one response frame."""
    if len(frame) != FRAME_SIZE:
        raise ProtocolError(f"response length is {len(frame)}, expected {FRAME_SIZE}")
    if frame[0] != RESPONSE_HEADER:
        raise ProtocolError(f"unexpected response header: {frame[0]:#04x}")

    body = bytes(frame[1:7])
    if _checksum(body) != frame[7]:
        raise ProtocolError("response checksum mismatch")

    command = frame[1]
    address = frame[2]
    if expected_command is not None and command != expected_command:
        raise ProtocolError(
            f"response command {command:#04x}, expected {expected_command:#04x}"
        )
    if expected_address is not None and address != expected_address:
        raise ProtocolError(
            f"response address {address:#04x}, expected {expected_address:#04x}"
        )

    data = int.from_bytes(frame[3:7], "little")
    return Response(command=command, address=address, data=data)
