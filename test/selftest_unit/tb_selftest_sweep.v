`default_nettype none
`timescale 1ns/1ps
module tb_selftest_sweep();
    reg clk = 0;
    reg rst_n = 0;
    reg start = 0;
    reg meas_valid = 0;
    reg [2:0] meas_error = 0;
    reg [31:0] meas_total = 0;
    reg [31:0] meas_high = 0;

    wire active, busy, pass, fail, done;
    wire [3:0] test_index, fail_reason;
    wire [31:0] max_error, last_total, ftw;
    wire phase_clear, meas_start;

    selftest_sweep dut (
        .clk(clk), .rst_n(rst_n), .start(start),
        .meas_valid(meas_valid), .meas_error(meas_error),
        .meas_total(meas_total), .meas_high(meas_high),
        .active(active), .busy(busy), .pass(pass), .fail(fail),
        .done(done), .test_index(test_index), .fail_reason(fail_reason),
        .max_error(max_error), .last_total(last_total), .ftw(ftw),
        .phase_clear(phase_clear), .meas_start(meas_start)
    );
endmodule
