"""波形/测量芯片的 Python 换算工具。"""
FREF_DEFAULT = 50_000_000


def ftw_for_frequency(freq_hz, fref_hz=FREF_DEFAULT):
    return int(round(float(freq_hz) * (1 << 32) / fref_hz))


def frequency_for_ftw(ftw, fref_hz=FREF_DEFAULT):
    return ftw * fref_hz / float(1 << 32)


def frequency_from_measurement(total_ticks, periods, fref_hz=FREF_DEFAULT):
    if total_ticks == 0 or periods == 0:
        raise ValueError("total_ticks 和 periods 必须非零")
    return periods * fref_hz / float(total_ticks)


def request_frame(command, address, data=0):
    body = [command & 0xFF, address & 0xFF] + [(data >> (8*i)) & 0xFF for i in range(4)]
    checksum = 0
    for b in body:
        checksum ^= b
    return bytes([0xA5] + body + [checksum])


def parse_response(frame):
    if len(frame) != 8 or frame[0] != 0x5A:
        raise ValueError("响应帧长度或帧头错误")
    body = list(frame[1:7])
    checksum = 0
    for b in body:
        checksum ^= b
    if checksum != frame[7]:
        raise ValueError("响应校验错误")
    data = sum(frame[3+i] << (8*i) for i in range(4))
    return frame[1], frame[2], data
