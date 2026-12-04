// UART 接收，8N1，起始位中点确认后逐位采样。
module uart_rx #(
    parameter FREF_HZ = 50000000,
    parameter BAUD    = 115200
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       rx,
    output reg  [7:0] data,
    output reg        data_valid
);
    localparam integer CLKS_PER_BIT = (FREF_HZ + BAUD/2) / BAUD;
    localparam [31:0] BIT_LAST = CLKS_PER_BIT - 1;
    localparam [31:0] HALF_BIT_LAST = (CLKS_PER_BIT/2) - 1;
    localparam [2:0] S_IDLE = 3'd0, S_START = 3'd1, S_DATA = 3'd2, S_STOP = 3'd3;

    reg [2:0] state;
    reg [15:0] count;
    reg [2:0] bit_index;
    reg rx_meta, rx_sync;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_meta <= 1'b1;
            rx_sync <= 1'b1;
        end else begin
            rx_meta <= rx;
            rx_sync <= rx_meta;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= S_IDLE;
            count      <= 16'd0;
            bit_index  <= 3'd0;
            data       <= 8'd0;
            data_valid <= 1'b0;
        end else begin
            data_valid <= 1'b0;
            case (state)
                S_IDLE: begin
                    count <= 16'd0;
                    if (!rx_sync)
                        state <= S_START;
                end
                S_START: begin
                    if (count == HALF_BIT_LAST[15:0]) begin
                        count <= 16'd0;
                        if (!rx_sync) begin
                            bit_index <= 3'd0;
                            state <= S_DATA;
                        end else begin
                            state <= S_IDLE;
                        end
                    end else begin
                        count <= count + 16'd1;
                    end
                end
                S_DATA: begin
                    if (count == BIT_LAST[15:0]) begin
                        count <= 16'd0;
                        data[bit_index] <= rx_sync;
                        if (bit_index == 3'd7) begin
                            state <= S_STOP;
                        end else begin
                            bit_index <= bit_index + 3'd1;
                        end
                    end else begin
                        count <= count + 16'd1;
                    end
                end
                S_STOP: begin
                    if (count == BIT_LAST[15:0]) begin
                        count <= 16'd0;
                        if (rx_sync)
                            data_valid <= 1'b1;
                        state <= S_IDLE;
                    end else begin
                        count <= count + 16'd1;
                    end
                end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
