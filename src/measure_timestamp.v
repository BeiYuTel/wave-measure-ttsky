// 统一边沿时间戳测量：输出原始计数，主机负责换算频率。
module measure_timestamp #(
    parameter FREF_HZ = 50000000
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,
    input  wire [3:0]  cfg,
    input  wire        async_in,
    output reg         busy,
    output reg         valid,
    output reg  [2:0]  error,
    output reg  [31:0] total_ticks,
    output reg  [31:0] high_ticks,
    output reg  [31:0] low_ticks,
    output reg  [15:0] periods,
    output reg         high_valid,
    output reg         low_valid,
    output reg  [31:0] timebase
);
    localparam [31:0] WINDOW_10MS = FREF_HZ / 100;
    localparam [31:0] WINDOW_100MS = FREF_HZ / 10;
    localparam [31:0] WINDOW_1S = FREF_HZ;
    localparam [31:0] WINDOW_20S = FREF_HZ * 20;

    reg [31:0] timeout_count;
    reg [31:0] first_rise;
    reg [31:0] previous_rise;
    reg [31:0] last_fall;
    reg [15:0] rise_count;
    reg have_first, have_rise, have_fall;
    reg in_meta, in_sync, in_previous;

    wire rise_edge = in_sync & ~in_previous;
    wire fall_edge = ~in_sync & in_previous;

    reg [15:0] target_periods;
    reg [31:0] window_cycles;
    always @* begin
        case (cfg[1:0])
            2'd0: target_periods = 16'd1;
            2'd1: target_periods = 16'd10;
            2'd2: target_periods = 16'd100;
            default: target_periods = 16'd1000;
        endcase
        case (cfg[3:2])
            2'd0: window_cycles = WINDOW_10MS;
            2'd1: window_cycles = WINDOW_100MS;
            2'd2: window_cycles = WINDOW_1S;
            default: window_cycles = WINDOW_20S;
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in_meta <= 1'b0;
            in_sync <= 1'b0;
            in_previous <= 1'b0;
        end else begin
            in_meta <= async_in;
            in_sync <= in_meta;
            in_previous <= in_sync;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            busy <= 1'b0;
            valid <= 1'b0;
            error <= 3'd0;
            total_ticks <= 32'd0;
            high_ticks <= 32'd0;
            low_ticks <= 32'd0;
            periods <= 16'd0;
            high_valid <= 1'b0;
            low_valid <= 1'b0;
            timebase <= 32'd0;
            timeout_count <= 32'd0;
            first_rise <= 32'd0;
            previous_rise <= 32'd0;
            last_fall <= 32'd0;
            rise_count <= 16'd0;
            have_first <= 1'b0;
            have_rise <= 1'b0;
            have_fall <= 1'b0;
        end else begin
            timebase <= timebase + 32'd1;
            if (start) begin
                busy <= 1'b1;
                valid <= 1'b0;
                error <= 3'd0;
                total_ticks <= 32'd0;
                high_ticks <= 32'd0;
                low_ticks <= 32'd0;
                periods <= 16'd0;
                high_valid <= 1'b0;
                low_valid <= 1'b0;
                timeout_count <= 32'd0;
                rise_count <= 16'd0;
                have_first <= 1'b0;
                have_rise <= 1'b0;
                have_fall <= 1'b0;
            end else if (busy) begin
                timeout_count <= timeout_count + 32'd1;

                if (fall_edge) begin
                    last_fall <= timebase;
                    have_fall <= 1'b1;
                    if (have_rise) begin
                        high_ticks <= timebase - previous_rise;
                        high_valid <= 1'b1;
                    end
                end

                if (rise_edge) begin
                    if (have_fall) begin
                        low_ticks <= timebase - last_fall;
                        low_valid <= 1'b1;
                    end
                    if (!have_first) begin
                        have_first <= 1'b1;
                        have_rise <= 1'b1;
                        first_rise <= timebase;
                        previous_rise <= timebase;
                    end else begin
                        previous_rise <= timebase;
                        if ((rise_count + 16'd1) >= target_periods) begin
                            total_ticks <= timebase - first_rise;
                            periods <= target_periods;
                            valid <= 1'b1;
                            busy <= 1'b0;
                        end else begin
                            rise_count <= rise_count + 16'd1;
                        end
                    end
                end else if (timeout_count >= (window_cycles - 1)) begin
                    busy <= 1'b0;
                    valid <= 1'b0;
                    error <= have_first ? 3'd1 : 3'd2;
                end
            end
        end
    end
endmodule
