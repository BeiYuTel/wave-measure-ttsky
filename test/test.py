import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, RisingEdge

from model import request_frame, parse_response

CLKS_PER_BIT = 434  # 50 MHz / 115200，四舍五入
HALF_BIT = CLKS_PER_BIT // 2


class Uart:
    def __init__(self, dut):
        self.dut = dut

    async def send_byte(self, value):
        dut = self.dut
        dut.uio_in[0].value = 0
        await ClockCycles(dut.clk, CLKS_PER_BIT)
        for i in range(8):
            dut.uio_in[0].value = (value >> i) & 1
            await ClockCycles(dut.clk, CLKS_PER_BIT)
        dut.uio_in[0].value = 1
        await ClockCycles(dut.clk, CLKS_PER_BIT)

    async def read_byte(self):
        dut = self.dut
        # Icarus/cocotb 对向量位选的边沿触发支持不稳定，逐时钟监测 TX。
        started = (int(dut.uio_out.value) & 0x02) == 0
        for _ in range(2000):
            if started:
                break
            await RisingEdge(dut.clk)
            started = (int(dut.uio_out.value) & 0x02) == 0
        assert started, "等待 UART 响应起始位超时"
        await ClockCycles(dut.clk, HALF_BIT)
        value = 0
        for i in range(8):
            await ClockCycles(dut.clk, CLKS_PER_BIT)
            value |= int(dut.uio_out[1].value) << i
        await ClockCycles(dut.clk, CLKS_PER_BIT)
        assert int(dut.uio_out[1].value) == 1, "UART 停止位错误"
        return value

    async def transfer(self, command, address, data=0):
        for b in request_frame(command, address, data):
            await self.send_byte(b)
        response = bytes([await self.read_byte() for _ in range(8)])
        return parse_response(response)

    async def write(self, address, data):
        cmd, addr, value = await self.transfer(1, address, data)
        assert cmd == 1 and addr == address and value == (data & 0xFFFFFFFF)

    async def read(self, address):
        cmd, addr, value = await self.transfer(0, address, 0)
        assert cmd == 0 and addr == address
        return value


async def reset(dut):
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 1
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 10)


async def start_wave(uart, ftw, duty, pwm):
    await uart.write(0x08, ftw)
    await uart.write(0x0C, (int(pwm) << 16) | duty)
    await uart.write(0x00, 0x09)  # WAVE_EN + 相位清零
    await uart.write(0x00, 0x01)


async def measure(uart, average_sel=0, window_sel=1):
    await uart.write(0x10, (window_sel << 2) | average_sel)
    await uart.write(0x00, 0x03)  # 保持波形使能并启动测量
    for _ in range(20):
        status = await uart.read(0x04)
        if not ((status >> 1) & 1):
            break
    assert (status >> 2) & 1, f"测量未成功，STATUS={status:08x}"
    total = await uart.read(0x14)
    high = await uart.read(0x18)
    low = await uart.read(0x1C)
    meta = await uart.read(0x20)
    return total, high, low, meta


@cocotb.test()
async def test_uart_registers(dut):
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset(dut)
    uart = Uart(dut)
    await uart.write(0x08, 0x00123456)
    assert await uart.read(0x08) == 0x00123456
    await uart.write(0x0C, 0x00014000)
    assert await uart.read(0x0C) == 0x00014000
    await uart.write(0x10, 0x0000000B)
    assert await uart.read(0x10) == 0x0000000B
    dut._log.info("UART 写后读与帧校验通过")


@cocotb.test()
async def test_square_measurement(dut):
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset(dut)
    uart = Uart(dut)
    await start_wave(uart, 0x01000000, 0x8000, False)
    total, high, low, meta = await measure(uart)
    dut._log.info(f"方波: total={total}, high={high}, low={low}, meta={meta:08x}")
    assert total == 256
    assert high == 128 and low == 128
    assert (meta & 0xFFFF) == 1


@cocotb.test()
async def test_pwm_multi_period(dut):
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset(dut)
    uart = Uart(dut)
    await start_wave(uart, 0x01000000, 0x4000, True)
    total, high, low, meta = await measure(uart, average_sel=1)
    dut._log.info(f"PWM 10 周期: total={total}, high={high}, low={low}, meta={meta:08x}")
    assert total == 2560
    assert high == 64 and low == 192
    assert (meta & 0xFFFF) == 10
    assert ((meta >> 16) & 3) == 3


async def external_square(dut):
    dut.ui_in[0].value = 0
    while True:
        dut.ui_in[0].value = 1
        await ClockCycles(dut.clk, 40)
        dut.ui_in[0].value = 0
        await ClockCycles(dut.clk, 60)


@cocotb.test()
async def test_external_loopback(dut):
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset(dut)
    uart = Uart(dut)
    dut.ui_in[1].value = 1
    driver = cocotb.start_soon(external_square(dut))
    await uart.write(0x10, 0x04)
    await uart.write(0x00, 0x02)
    for _ in range(10):
        status = await uart.read(0x04)
        if not ((status >> 1) & 1):
            break
    driver.cancel()
    total = await uart.read(0x14)
    high = await uart.read(0x18)
    low = await uart.read(0x1C)
    dut._log.info(f"外部回环: total={total}, high={high}, low={low}")
    assert total == 100 and high == 40 and low == 60


@cocotb.test()
async def test_timeout_error(dut):
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset(dut)
    uart = Uart(dut)
    await uart.write(0x00, 0x00)
    await uart.write(0x10, 0x00)  # 10 ms 窗口
    await uart.write(0x00, 0x02)
    for _ in range(100000):
        await ClockCycles(dut.clk, 10)
        if int(dut.user_project.meas_busy.value) == 0:
            break
    status = await uart.read(0x04)
    dut._log.info(f"无输入沿超时: STATUS={status:08x}")
    assert ((status >> 4) & 7) == 2
    assert ((status >> 2) & 1) == 0


@cocotb.test()
async def test_selftest_sweep(dut):
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset(dut)
    uart = Uart(dut)
    await uart.write(0x00, 0x04)
    for _ in range(10000):
        await ClockCycles(dut.clk, 100)
        if int(dut.user_project.self_busy.value) == 0:
            break
    status = await uart.read(0x04)
    meta = await uart.read(0x24)
    max_error = await uart.read(0x28)
    last_total = await uart.read(0x2C)
    dut._log.info(f"自测: STATUS={status:08x}, META={meta:08x}, max_error={max_error}, last={last_total}")
    assert (status >> 9) & 1, "四点自测未通过"
    assert ((status >> 10) & 1) == 0
    assert max_error <= 2
    assert last_total == 262144
    assert (meta >> 8) & 1
