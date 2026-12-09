// 四点自动扫频自测。预期周期均为 2 的幂，25% PWM 高电平也精确。
// WAIT/EVAL/COMP 分别锁存测量结果、周期误差和高电平误差。
// MAX 用 32 个时钟从最高位到最低位串行比较，避免 32 位组合比较器
// 进入关键路径；UPDATE 使用精确的 point_error 更新 SELF_MAX_ERR。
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
    localparam [3:0] S_IDLE   = 4'd0,
                     S_SETUP  = 4'd1,
                     S_START  = 4'd2,
                     S_WAIT   = 4'd3,
                     S_CLEAR  = 4'd4,
                     S_EVAL   = 4'd5,
                     S_COMP   = 4'd6,
                     S_UPDATE = 4'd7,
                     S_MAX    = 4'd8;

    localparam [1:0] REL_EQ = 2'd0,
                     REL_GT = 2'd1,
                     REL_LT = 2'd2;

    reg [3:0] state;
    reg [31:0] expected_total;
    reg [31:0] snapshot_high;
    reg [31:0] latched_period_error;
    reg [31:0] latched_high_error;

    reg        latched_period_ok;
    reg        latched_high_ok;

    // 三组无符号串行比较关系：周期/高电平、周期/历史最大、高电平/历史最大。
    reg [4:0]  bit_index;
    reg [1:0]  relation_ph;
    reg [1:0]  relation_pm;
    reg [1:0]  relation_hm;

    always @* begin
        case (test_index)
            4'd0: ftw = 32'h01000000;
            4'd1: ftw = 32'h00100000;
            4'd2: ftw = 32'h00010000;
            default: ftw = 32'h00004000;
        endcase
    end

    wire [31:0] expected_high = expected_total >> 2;
    wire [31:0] period_error = (last_total > expected_total) ?
                               (last_total - expected_total) :
                               (expected_total - last_total);
    wire [31:0] high_error = (snapshot_high > expected_high) ?
                             (snapshot_high - expected_high) :
                             (expected_high - snapshot_high);
    wire        period_ok = period_error <= 32'd2;
    wire        high_ok = high_error <= 32'd2;

    // 相等时选择周期误差即可，二者数值相同。point_error 始终是精确的
    // 32 位值；point_gt_max 来自串行比较结果，不再例化宽比较器。
    wire        period_ge_high = relation_ph != REL_LT;
    wire [31:0] point_error = period_ge_high ? latched_period_error :
                                               latched_high_error;
    wire        point_gt_max = period_ge_high ? (relation_pm == REL_GT) :
                                                (relation_hm == REL_GT);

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

            expected_total <= 32'd256;
            snapshot_high <= 32'd0;
            latched_period_error <= 32'd0;
            latched_high_error <= 32'd0;
            latched_period_ok <= 1'b1;
            latched_high_ok <= 1'b1;
            bit_index <= 5'd31;
            relation_ph <= REL_EQ;
            relation_pm <= REL_EQ;
            relation_hm <= REL_EQ;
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
                    case (test_index)
                        4'd0: expected_total <= 32'd256;
                        4'd1: expected_total <= 32'd4096;
                        4'd2: expected_total <= 32'd65536;
                        default: expected_total <= 32'd262144;
                    endcase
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
                        snapshot_high <= meas_high;
                        state <= S_EVAL;
                    end
                end

                S_EVAL: begin
                    latched_period_error <= period_error;
                    latched_period_ok <= period_ok;
                    state <= S_COMP;
                end

                S_COMP: begin
                    latched_high_error <= high_error;
                    latched_high_ok <= high_ok;
                    bit_index <= 5'd31;
                    relation_ph <= REL_EQ;
                    relation_pm <= REL_EQ;
                    relation_hm <= REL_EQ;
                    state <= S_MAX;
                end

                // 每个时钟只比较一个位。一旦较高位不同，关系就保持不变。
                S_MAX: begin
                    if (relation_ph == REL_EQ) begin
                        if (latched_period_error[bit_index] &&
                            !latched_high_error[bit_index])
                            relation_ph <= REL_GT;
                        else if (!latched_period_error[bit_index] &&
                                 latched_high_error[bit_index])
                            relation_ph <= REL_LT;
                    end
                    if (relation_pm == REL_EQ) begin
                        if (latched_period_error[bit_index] &&
                            !max_error[bit_index])
                            relation_pm <= REL_GT;
                        else if (!latched_period_error[bit_index] &&
                                 max_error[bit_index])
                            relation_pm <= REL_LT;
                    end
                    if (relation_hm == REL_EQ) begin
                        if (latched_high_error[bit_index] &&
                            !max_error[bit_index])
                            relation_hm <= REL_GT;
                        else if (!latched_high_error[bit_index] &&
                                 max_error[bit_index])
                            relation_hm <= REL_LT;
                    end

                    if (bit_index == 5'd0) begin
                        state <= S_UPDATE;
                    end else begin
                        bit_index <= bit_index - 5'd1;
                    end
                end

                S_UPDATE: begin
                    if (point_gt_max)
                        max_error <= point_error;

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
