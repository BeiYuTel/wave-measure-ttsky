// UART 发送，8N1。
module uart_tx #(
    parameter FREF_HZ = 50000000,
    parameter BAUD    = 115200
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire [7:0] data,
    input  wire       start,
    output reg        tx,
    output reg        busy
);
    localparam integer CLKS_PER_BIT = (FREF_HZ + BAUD/2) / BAUD;
    localparam [31:0] BIT_LAST = CLKS_PER_BIT - 1;

    reg [7:0] data_reg;
    reg [15:0] count;
    reg [3:0] bit_index;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx        <= 1'b1;
            busy      <= 1'b0;
            data_reg  <= 8'd0;
            count     <= 16'd0;
            bit_index <= 4'd0;
        end else begin
            if (start && !busy) begin
                tx        <= 1'b0;
                busy      <= 1'b1;
                data_reg  <= data;
                count     <= 16'd0;
                bit_index <= 4'd0;
            end else if (busy) begin
                if (count == BIT_LAST[15:0]) begin
                    count <= 16'd0;
                    if (bit_index < 4'd8) begin
                        tx <= data_reg[bit_index[2:0]];
                        bit_index <= bit_index + 4'd1;
                    end else if (bit_index == 4'd8) begin
                        tx <= 1'b1;
                        bit_index <= 4'd9;
                    end else begin
                        tx <= 1'b1;
                        busy <= 1'b0;
                    end
                end else begin
                    count <= count + 16'd1;
                end
            end
        end
    end
endmodule
