import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, RisingEdge

# 四个自测点的期望值：(total, high)，high = total/4。
POINTS = [(256, 64), (4096, 1024), (65536, 16384), (262144, 65536)]


async def reset_dut(dut):
    dut.meas_valid.value = 0
    dut.meas_error.value = 0
    dut.meas_total.value = 0
    dut.meas_high.value = 0
    dut.start.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 4)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 2)


async def wait_meas_start(dut):
    # 每点等待模块主动发出的启动脉冲，不使用固定的喂数间隔。
    for _ in range(200):
        await RisingEdge(dut.clk)
        if int(dut.meas_start.value):
            return
    raise AssertionError("未观察到自测测量启动脉冲")


async def run_points(dut, results):
    """启动自测，经模块输入端口依次注入各点测量结果并等待完成。"""
    dut.start.value = 1
    await RisingEdge(dut.clk)
    dut.start.value = 0

    for total, high in results:
        await wait_meas_start(dut)
        # meas_start 后依次经过 S_CLEAR、S_WAIT，再送入一拍有效结果。
        await ClockCycles(dut.clk, 2)
        dut.meas_total.value = total
        dut.meas_high.value = high
        dut.meas_valid.value = 1
        await RisingEdge(dut.clk)
        dut.meas_valid.value = 0

    for _ in range(100):
        await RisingEdge(dut.clk)
        if int(dut.done.value):
            return
    raise AssertionError("自测未进入完成状态")


@cocotb.test()
async def test_nominal_max_error_is_zero(dut):
    """四点全部精确时必须通过，且 SELF_MAX_ERR 严格等于 0。"""
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset_dut(dut)
    await run_points(dut, POINTS)
    assert int(getattr(dut, "pass").value) == 1
    assert int(dut.fail.value) == 0
    assert int(dut.max_error.value) == 0


@cocotb.test()
async def test_period_error_alone_reaches_max_error(dut):
    """周期单独存在小误差时，最大值必须反映该误差（旧 RTL 返回 0）。"""
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset_dut(dut)
    await run_points(
        dut,
        [(POINTS[0][0] + 2, POINTS[0][1]), POINTS[1], POINTS[2], POINTS[3]],
    )
    assert int(getattr(dut, "pass").value) == 1
    assert int(dut.fail.value) == 0
    assert int(dut.max_error.value) == 2


@cocotb.test()
async def test_high_error_alone_reaches_max_error(dut):
    """高电平单独存在小误差时，最大值必须反映该误差。"""
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset_dut(dut)
    await run_points(
        dut,
        [(POINTS[0][0], POINTS[0][1] + 2), POINTS[1], POINTS[2], POINTS[3]],
    )
    assert int(getattr(dut, "pass").value) == 1
    assert int(dut.fail.value) == 0
    assert int(dut.max_error.value) == 2


@cocotb.test()
async def test_max_error_tracks_largest_of_four_points(dut):
    """最大值跨四点累计，不受误差出现在哪个测试点影响。"""
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset_dut(dut)
    await run_points(
        dut,
        [
            POINTS[0],
            (POINTS[1][0] + 1, POINTS[1][1]),
            (POINTS[2][0], POINTS[2][1] + 2),
            POINTS[3],
        ],
    )
    assert int(getattr(dut, "pass").value) == 1
    assert int(dut.max_error.value) == 2


@cocotb.test()
async def test_period_failure_reason_and_exact_max(dut):
    """周期超差时失败原因为 2，最大误差保留精确值 7。"""
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset_dut(dut)
    await run_points(dut, [(POINTS[0][0] + 7, POINTS[0][1])])
    assert int(dut.fail.value) == 1
    assert int(getattr(dut, "pass").value) == 0
    assert int(dut.fail_reason.value) == 2
    assert int(dut.last_total.value) == POINTS[0][0] + 7
    assert int(dut.max_error.value) == 7


@cocotb.test()
async def test_high_failure_reason_and_exact_max(dut):
    """高电平超差时失败原因为 3，最大误差保留精确值 5。"""
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset_dut(dut)
    await run_points(dut, [(POINTS[0][0], POINTS[0][1] + 5)])
    assert int(dut.fail.value) == 1
    assert int(getattr(dut, "pass").value) == 0
    assert int(dut.fail_reason.value) == 3
    assert int(dut.max_error.value) == 5


@cocotb.test()
async def test_large_period_error_is_not_saturated(dut):
    """超差值不得饱和：32 位误差 65536 必须原样进入 SELF_MAX_ERR。"""
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset_dut(dut)
    large_error = 0x00010000
    await run_points(dut, [(POINTS[0][0] + large_error, POINTS[0][1])])
    assert int(dut.fail.value) == 1
    assert int(dut.fail_reason.value) == 2
    assert int(dut.max_error.value) == large_error
