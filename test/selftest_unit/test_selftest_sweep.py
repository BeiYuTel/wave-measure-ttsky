import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, RisingEdge

# 四个自测点的期望值：(total, high)。high = total/4。
POINTS = [(256, 64), (4096, 1024), (65536, 16384), (262144, 65536)]

# 喂数节拍：状态机从 S_WAIT 消费一次 meas_valid 后，到下一个 S_WAIT 需 5 个时钟。
POINT_SPACING = 10


async def reset_dut(dut):
    dut.meas_valid.value = 0
    dut.meas_error.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 4)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 2)


async def run_points(dut, results):
    """启动自测，按 (total, high) 列表依次喂入各测试点，等待完成。"""
    dut.start.value = 1
    await RisingEdge(dut.clk)
    dut.start.value = 0
    await ClockCycles(dut.clk, POINT_SPACING)

    for total, high in results:
        dut.meas_total.value = total
        dut.meas_high.value = high
        dut.meas_valid.value = 1
        await RisingEdge(dut.clk)
        dut.meas_valid.value = 0
        await ClockCycles(dut.clk, POINT_SPACING)

    for _ in range(40):
        await RisingEdge(dut.clk)
        if int(dut.done.value):
            return
    raise AssertionError("自测未进入完成状态")


@cocotb.test()
async def test_period_error_alone_reaches_max_error(dut):
    """周期误差单独出现也必须进入 SELF_MAX_ERR（旧逻辑只记高电平误差，会返回 0）。"""
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset_dut(dut)

    # 第一点周期误差 2、高电平误差 0；其余点精确。
    await run_points(
        dut,
        [
            (POINTS[0][0] + 2, POINTS[0][1]),
            POINTS[1],
            POINTS[2],
            POINTS[3],
        ],
    )

    assert int(getattr(dut, "pass").value) == 1, "容差内应判定通过"
    assert int(dut.fail.value) == 0
    assert int(dut.max_error.value) == 2, (
        f"周期误差 2 应进入 SELF_MAX_ERR，实际为 {int(dut.max_error.value)}"
    )


@cocotb.test()
async def test_max_error_tracks_largest_of_four_points(dut):
    """SELF_MAX_ERR 取四个测试点中的最大值，周期与高电平都要参与。"""
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset_dut(dut)

    # 误差依次为 (0,0)、(1,1)、(0,2)、(0,0)。
    await run_points(
        dut,
        [
            POINTS[0],
            (POINTS[1][0] + 1, POINTS[1][1] + 1),
            (POINTS[2][0], POINTS[2][1] + 2),
            POINTS[3],
        ],
    )

    assert int(getattr(dut, "pass").value) == 1
    assert int(dut.max_error.value) == 2, (
        f"最大误差应为 2，实际为 {int(dut.max_error.value)}"
    )


@cocotb.test()
async def test_period_loss_reports_saturated_error(dut):
    """周期超差必须报失败原因 2，并把饱和最大值置为 3。"""
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    await reset_dut(dut)

    # 第一点周期误差 7、高电平误差 3，均在容差外。
    await run_points(dut, [(POINTS[0][0] + 7, POINTS[0][1] + 3)])

    assert int(dut.fail.value) == 1
    assert int(getattr(dut, "pass").value) == 0
    assert int(dut.fail_reason.value) == 2, "周期超差应报失败原因 2"
    assert int(dut.last_total.value) == POINTS[0][0] + 7
    assert int(dut.max_error.value) == 3, (
        f"超差时 SELF_MAX_ERR 应饱和为 3，实际为 {int(dut.max_error.value)}"
    )
