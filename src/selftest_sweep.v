// 四点自动扫频自测。预期周期均为 2 的幂，25% PWM 高电平也精确。
// 误差计算拆成多级流水线，避免测量结果寄存器经过 32 位减法、取绝对值、
// 取最大值和容差比较后在同一周期直接写入 max_error 寄存器。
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
    localparam [3:0] S_IDLE    = 4'd0,
                     S_SETUP   = 4'd1,
                     S_START   = 4'd2,
                     S_WAIT    = 4'd3,
                     S_CLEAR   = 4'd4,
                     S_CAPTURE = 4'd5,
                     S_DIFF    = 4'd6,
                     S_ABS     = 4'd7,
                     S_UPDATE  = 4'd8;

    reg [3:0] state;
    reg [31:0] expected_total;

    reg [31:0] cap_total;
    reg [31:0] cap_high;
    reg [31:0] cap_expected_total;

    reg [31:0] diff_period;
    reg [31:0] diff_high;
    reg        diff_period_ge;
    reg        diff_high_ge;

    reg [31:0] abs_period;
    reg [31:0] abs_high;
    reg [31:0] abs_point;
    reg [31:0] eval_total;

    always @* begin
        case (test_index)
            4'd0: begin ftw = 32'h01000000; expected_total = 32'd256; end
            4'd1: begin ftw = 32'h00100000; expected_total = 32'd4096; end
            4'd2: begin ftw = 32'h00010000; expected_total = 32'd65536; end
            default: begin ftw = 32'h00004000; expected_total = 32'd262144; end
        endcase
    end

    wire [31:0] cap_expected_high = cap_expected_total >> 2;
    wire        period_ge = cap_total >= cap_expected_total;
    wire        high_ge   = cap_high >= cap_expected_high;
    wire [31:0] period_sub = cap_total - cap_expected_total;
    wire [31:0] high_sub   = cap_high - cap_expected_high;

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

            cap_total <= 32'd0;
            cap_high <= 32'd0;
            cap_expected_total <= 32'd0;
            diff_period <= 32'd0;
            diff_high <= 32'd0;
            diff_period_ge <= 1'b0;
            diff_high_ge <= 1'b0;
            abs_period <= 32'd0;
            abs_high <= 32'd0;
            abs_point <= 32'd0;
            eval_total <= 32'd0;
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
                        cap_total <= meas_total;
                        cap_high <= meas_high;
                        cap_expected_total <= expected_total;
                        state <= S_CAPTURE;
                    end
                end

                S_CAPTURE: begin
                    eval_total <= cap_total;
                    diff_period <= period_sub;
                    diff_high <= high_sub;
                    diff_period_ge <= period_ge;
                    diff_high_ge <= high_ge;
                    state <= S_DIFF;
                end

                S_DIFF: begin
                    abs_period <= diff_period_ge ? diff_period :
                                   (cap_expected_total - cap_total);
                    abs_high <= diff_high_ge ? diff_high :
                                (cap_expected_high - cap_high);
                    state <= S_ABS;
                end

                S_ABS: begin
                    abs_point <= abs_period >= abs_high ? abs_period : abs_high;
                    state <= S_UPDATE;
                end

                S_UPDATE: begin
                    last_total <= eval_total;
                    if (abs_point > max_error)
                        max_error <= abs_point;

                    if (abs_period > 32'd2) begin
                        fail <= 1'b1;
                        done <= 1'b1;
                        fail_reason <= 4'd2;
                        busy <= 1'b0;
                        active <= 1'b0;
                        state <= S_IDLE;
                    end else if (abs_high > 32'd2) begin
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
