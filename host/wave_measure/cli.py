"""Command-line interface for the wave-measure module."""

from __future__ import annotations

import argparse
import dataclasses
import json
import os
import sys

from .device import WaveMeasureDevice, WaveMeasureError
from .register_map import (
    CTRL,
    DUTY,
    FTW,
    MEAS_CFG,
    REGISTER_NAMES,
    STATUS,
)
from .transport import SerialTransport


def integer(value: str) -> int:
    return int(value, 0)


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="wave-measure")
    parser.add_argument("--port", default=os.environ.get("WAVE_MEASURE_PORT"))
    parser.add_argument("--baud", type=int, default=115200)
    parser.add_argument("--fref", type=integer, default=50_000_000)
    parser.add_argument("--timeout", type=float, default=1.0)

    subparsers = parser.add_subparsers(dest="command", required=True)

    subparsers.add_parser("info")
    subparsers.add_parser("status")
    subparsers.add_parser("dump")

    read_parser = subparsers.add_parser("read")
    read_parser.add_argument("--address", type=integer, required=True)

    write_parser = subparsers.add_parser("write")
    write_parser.add_argument("--address", type=integer, required=True)
    write_parser.add_argument("--value", type=integer, required=True)

    wave_parser = subparsers.add_parser("wave")
    frequency_group = wave_parser.add_mutually_exclusive_group()
    frequency_group.add_argument("--frequency", type=float)
    frequency_group.add_argument("--ftw", type=integer)
    wave_parser.add_argument("--duty", type=integer)
    mode_group = wave_parser.add_mutually_exclusive_group()
    mode_group.add_argument("--pwm", action="store_true")
    mode_group.add_argument("--square", action="store_true")
    enable_group = wave_parser.add_mutually_exclusive_group()
    enable_group.add_argument("--enable", action="store_true")
    enable_group.add_argument("--disable", action="store_true")
    wave_parser.add_argument("--phase-clear", action="store_true")

    measure_parser = subparsers.add_parser("measure")
    measure_parser.add_argument("--periods", type=int, choices=(1, 10, 100, 1000), default=1)
    measure_parser.add_argument(
        "--window", choices=("10ms", "100ms", "1s", "20s"), default="100ms"
    )
    measure_parser.add_argument("--timeout", dest="measure_timeout", type=float, default=25.0)
    measure_parser.add_argument("--preserve-wave-enable", action="store_true")

    selftest_parser = subparsers.add_parser("selftest")
    selftest_parser.add_argument("--timeout", dest="selftest_timeout", type=float, default=3.0)

    return parser


def output_json(value: object) -> None:
    print(json.dumps(value, ensure_ascii=False, indent=2, default=str))


def dump_registers(device: WaveMeasureDevice) -> dict[str, int]:
    return {
        name: device.read_register(address)
        for address, name in REGISTER_NAMES.items()
    }


def run_wave_config(device: WaveMeasureDevice, args: argparse.Namespace) -> None:
    if args.frequency is not None:
        device.set_frequency(args.frequency)
    elif args.ftw is not None:
        device.set_ftw(args.ftw)

    if args.duty is not None or args.pwm or args.square:
        current = device.read_register(DUTY)
        duty = args.duty if args.duty is not None else current & 0xFFFF
        pwm = args.pwm if (args.pwm or args.square) else bool(current & (1 << 16))
        device.set_wave_config(duty=duty, pwm=pwm)

    if args.phase_clear:
        device.clear_phase()
    if args.enable:
        device.enable_wave(True)
    elif args.disable:
        device.enable_wave(False)

    output_json(
        {
            "ftw": device.read_register(FTW),
            "frequency_hz": device.frequency_for_ftw(device.read_register(FTW)),
            "duty_config": device.read_register(DUTY),
            "ctrl": device.read_register(CTRL),
        }
    )


def run(args: argparse.Namespace) -> int:
    if not args.port:
        raise WaveMeasureError(
            "serial port is required; pass --port or set WAVE_MEASURE_PORT"
        )

    with SerialTransport(args.port, baudrate=args.baud, timeout=args.timeout) as transport:
        device = WaveMeasureDevice(
            transport,
            fref_hz=args.fref,
            timeout=args.timeout,
        )

        if args.command == "info":
            identity = device.read_identity()
            output_json(
                {
                    "chip_id": f"{identity.chip_id:#010x}",
                    "version": f"{identity.version:#010x}",
                    "capabilities": f"{identity.capabilities:#010x}",
                    "boot_status": f"{identity.boot_status:#010x}",
                    "boot_done": identity.boot_done,
                    "alive_level": identity.alive_level,
                    "uart_errors": dataclasses.asdict(device.read_uart_errors()),
                }
            )
        elif args.command == "status":
            output_json(dataclasses.asdict(device.read_status()))
        elif args.command == "dump":
            output_json(dump_registers(device))
        elif args.command == "read":
            output_json(
                {
                    "address": args.address,
                    "value": device.read_register(args.address),
                }
            )
        elif args.command == "write":
            output_json(
                {
                    "address": args.address,
                    "written": device.write_register(args.address, args.value),
                    "readback": device.read_register(args.address),
                }
            )
        elif args.command == "wave":
            run_wave_config(device, args)
        elif args.command == "measure":
            result = device.measure_once(
                periods=args.periods,
                window=args.window,
                timeout_s=args.measure_timeout,
                preserve_wave_enable=args.preserve_wave_enable,
            )
            payload = dataclasses.asdict(result)
            if result.valid:
                payload["frequency_hz"] = device.frequency_from_measurement(result)
                payload["duty_fraction"] = device.duty_from_measurement(result)
            output_json(payload)
            if not result.valid:
                return 3
        elif args.command == "selftest":
            result = device.run_self_test(timeout_s=args.selftest_timeout)
            output_json(dataclasses.asdict(result))
            if not result.passed or result.failed:
                return 4
        else:
            raise WaveMeasureError(f"unsupported command: {args.command}")

    return 0


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        return run(args)
    except (TimeoutError, WaveMeasureError, ValueError, RuntimeError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
