// 四点自动扫频自测。预期周期均为 2 的幂，25% PWM 高电平也精确。
// 误差最大值先打入一级流水寄存器，下一个周期再更新 max_error，
// 避免测量结果经过减法、取绝对值、取最大值和容差比较后在同一周期写入结果寄存器。
module selftest_sweep (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,
    input  wire        meas_valid,
    input  wire [2:0]  meas_error,
    input  wire [31:0] meas_total,
    input  wire [31:0] meas_high,
    output reg         active,
    output reg         busy,
    output reg         pass,
    output reg         fail,
    output reg         done,
    output reg  [3:0]  test_index,
    output reg  [3:0]  fail_reason,
    output reg  [31:0] max_error,
    output reg  [31:0] last_total,
    output reg  [31:0] ftw,
    output reg         phase_clear,
    output reg         meas_start
);
    localparam [2:0] S_IDLE   = 3'd0,
                     S_SETUP  = 3'd1,
                     S_START  = 3'd2,
                     S_WAIT   = 3'd3,
                     S_CLEAR  = 3'd4,
                     S_EVAL   = 3'd5;

    reg [2:0] state;
    reg [31:0] expected_total;

    reg [31:0] latched_point;
    reg        latched_period_ok;
    reg        latched_high_ok;

    always @* begin
        case (test_index)
            4'd0: begin ftw = 32'h01000000; expected_total = 32'd256; end
            4'd1: begin ftw = 32'h00100000; expected_total = 32'd4096; end
            4'd2: begin ftw = 32'h00010000; expected_total = 32'd65536; end
            default: begin ftw = 32'h00004000; expected_total = 32'd262144; end
        endcase
    end

    wire [31:0] expected_high = expected_total >> 2;
    wire [31:0] period_error = (meas_total > expected_total) ?
                               (meas_total - expected_total) :
                               (expected_total - meas_total);
    wire [31:0] high_error = (meas_high > expected_high) ?
                             (meas_high - expected_high) :
                             (expected_high - meas_high);
    wire [31:0] point_error = (period_error > high_error) ? period_error : high_error;
    wire        period_ok = period_error <= 32'd2;
    wire        high_ok = high_error <= 32'd2;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE;
            active <= 1'b0;
            busy <= 1'b0;
            pass <= 1'b0;
            fail <= 1'b0;
            done <= 1'b0;
            test_index <= 4'd0;
            fail_reason <= 4'd0;
            max_error <= 32'd0;
            last_total <= 32'd0;
            phase_clear <= 1'b0;
            meas_start <= 1'b0;

            latched_point <= 32'd0;
            latched_period_ok <= 1'b1;
            latched_high_ok <= 1'b1;
        end else begin
            phase_clear <= 1'b0;
            meas_start <= 1'b0;

            case (state)
                S_IDLE: begin
                    active <= 1'b0;
                    busy <= 1'b0;
                    if (start) begin
                        active <= 1'b1;
                        busy <= 1'b1;
                        pass <= 1'b0;
                        fail <= 1'b0;
                        done <= 1'b0;
                        test_index <= 4'd0;
                        fail_reason <= 4'd0;
                        max_error <= 32'd0;
                        state <= S_SETUP;
                    end
                end

                S_SETUP: begin
                    phase_clear <= 1'b1;
                    state <= S_START;
                end

                S_START: begin
                    meas_start <= 1'b1;
                    state <= S_CLEAR;
                end

                // 给测量模块一个时钟清除上一点 valid，避免消费陈旧结果。
                S_CLEAR: begin
                    state <= S_WAIT;
                end

                S_WAIT: begin
                    if (meas_error != 3'd0) begin
                        fail <= 1'b1;
                        done <= 1'b1;
                        fail_reason <= 4'd1;
                        busy <= 1'b0;
                        active <= 1'b0;
                        state <= S_IDLE;
                    end else if (meas_valid) begin
                        last_total <= meas_total;
                        latched_point <= point_error;
                        latched_period_ok <= period_ok;
                        latched_high_ok <= high_ok;
                        state <= S_EVAL;
                    end
                end

                S_EVAL: begin
                    if (latched_point > max_error)
                        max_error <= latched_point;

                    if (!latched_period_ok) begin
                        fail <= 1'b1;
                        done <= 1'b1;
                        fail_reason <= 4'd2;
                        busy <= 1'b0;
                        active <= 1'b0;
                        state <= S_IDLE;
                    end else if (!latched_high_ok) begin
                        fail <= 1'b1;
                        done <= 1'b1;
                        fail_reason <= 4'd3;
                        busy <= 1'b0;
                        active <= 1'b0;
                        state <= S_IDLE;
                    end else if (test_index == 4'd3) begin
                        pass <= 1'b1;
                        done <= 1'b1;
                        busy <= 1'b0;
                        active <= 1'b0;
                        state <= S_IDLE;
                    end else begin
                        test_index <= test_index + 4'd1;
                        state <= S_SETUP;
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
