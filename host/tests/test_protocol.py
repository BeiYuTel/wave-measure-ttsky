from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from wave_measure.protocol import (  # noqa: E402
    ProtocolError,
    decode_response,
    encode_request,
)


class ProtocolTests(unittest.TestCase):
    def test_encode_read_request(self) -> None:
        self.assertEqual(
            encode_request(0x00, 0x08, 0),
            bytes.fromhex("A5 00 08 00 00 00 00 08"),
        )

    def test_encode_write_request(self) -> None:
        self.assertEqual(
            encode_request(0x01, 0x08, 0x12345678),
            bytes.fromhex("A5 01 08 78 56 34 12 01"),
        )

    def test_decode_response(self) -> None:
        frame = bytes.fromhex("5A 00 08 56 34 12 00 78")
        response = decode_response(
            frame,
            expected_command=0x00,
            expected_address=0x08,
        )
        self.assertEqual(response.command, 0x00)
        self.assertEqual(response.address, 0x08)
        self.assertEqual(response.data, 0x00123456)

    def test_bad_checksum_is_rejected(self) -> None:
        frame = bytes.fromhex("5A 00 08 56 34 12 00 79")
        with self.assertRaises(ProtocolError):
            decode_response(frame)

    def test_wrong_address_is_rejected(self) -> None:
        frame = bytes.fromhex("5A 00 08 56 34 12 00 78")
        with self.assertRaises(ProtocolError):
            decode_response(frame, expected_address=0x0C)


if __name__ == "__main__":
    unittest.main()
