import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, RisingEdge


@cocotb.test()
async def test_max_error_includes_period_error(dut):
    """SELF_MAX_ERR 必须同时覆盖周期误差，不能只记录高电平误差。"""
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 4)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 2)

    dut.start.value = 1
    await RisingEdge(dut.clk)
    dut.start.value = 0

    # 第一测试点期望 total=256、high=64。注入 total=263、high=67，
    # 周期误差 7 大于高电平误差 3；旧逻辑会错误返回 max_error=3。
    for _ in range(20):
        await RisingEdge(dut.clk)
        if int(dut.meas_start.value):
            break
    else:
        raise AssertionError("未观察到自测测量启动脉冲")

    dut.meas_total.value = 263
    dut.meas_high.value = 67
    dut.meas_valid.value = 1
    await RisingEdge(dut.clk)
    dut.meas_valid.value = 0

    for _ in range(20):
        await RisingEdge(dut.clk)
        if int(dut.done.value):
            break
    else:
        raise AssertionError("自测未进入完成状态")

    assert int(dut.fail.value) == 1
    assert int(getattr(dut, "pass").value) == 0
    assert int(dut.fail_reason.value) == 2
    assert int(dut.last_total.value) == 263
    assert int(dut.max_error.value) == 7, (
        f"SELF_MAX_ERR 应为周期/高电平误差最大值 7，实际为 {int(dut.max_error.value)}"
    )
