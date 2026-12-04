// 8 字节二进制 UART 寄存器桥。
module uart_reg_bridge (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [7:0]  rx_data,
    input  wire        rx_valid,
    output reg  [7:0]  reg_addr,
    output reg         reg_req,
    output reg         reg_write,
    output reg  [31:0] reg_wdata,
    input  wire [31:0] reg_rdata,
    output reg  [7:0]  tx_data,
    output reg         tx_start,
    input  wire        tx_busy
);
    reg [2:0] parse_state;
    reg [7:0] command;
    reg [7:0] checksum;
    reg [31:0] request_data;

    reg response_active;
    reg [2:0] response_index;
    reg [7:0] response_command;
    reg [7:0] response_addr;
    reg [31:0] response_data;

    wire [7:0] response_checksum = response_command ^ response_addr ^
        response_data[7:0] ^ response_data[15:8] ^
        response_data[23:16] ^ response_data[31:24];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            parse_state <= 3'd0;
            command <= 8'd0;
            checksum <= 8'd0;
            request_data <= 32'd0;
            reg_addr <= 8'd0;
            reg_req <= 1'b0;
            reg_write <= 1'b0;
            reg_wdata <= 32'd0;
            response_active <= 1'b0;
            response_index <= 3'd0;
            response_command <= 8'd0;
            response_addr <= 8'd0;
            response_data <= 32'd0;
            tx_data <= 8'd0;
            tx_start <= 1'b0;
        end else begin
            reg_req <= 1'b0;
            tx_start <= 1'b0;

            if (rx_valid) begin
                case (parse_state)
                    3'd0: begin
                        if (rx_data == 8'hA5)
                            parse_state <= 3'd1;
                    end
                    3'd1: begin
                        command <= rx_data;
                        checksum <= rx_data;
                        parse_state <= 3'd2;
                    end
                    3'd2: begin
                        reg_addr <= rx_data;
                        checksum <= checksum ^ rx_data;
                        parse_state <= 3'd3;
                    end
                    3'd3: begin
                        request_data[7:0] <= rx_data;
                        checksum <= checksum ^ rx_data;
                        parse_state <= 3'd4;
                    end
                    3'd4: begin
                        request_data[15:8] <= rx_data;
                        checksum <= checksum ^ rx_data;
                        parse_state <= 3'd5;
                    end
                    3'd5: begin
                        request_data[23:16] <= rx_data;
                        checksum <= checksum ^ rx_data;
                        parse_state <= 3'd6;
                    end
                    3'd6: begin
                        request_data[31:24] <= rx_data;
                        checksum <= checksum ^ rx_data;
                        parse_state <= 3'd7;
                    end
                    3'd7: begin
                        if ((rx_data == checksum) &&
                            ((command == 8'h00) || (command == 8'h01))) begin
                            reg_req <= 1'b1;
                            reg_write <= (command == 8'h01);
                            reg_wdata <= request_data;
                            response_active <= 1'b1;
                            response_index <= 3'd0;
                            response_command <= command;
                            response_addr <= reg_addr;
                            response_data <= (command == 8'h00) ? reg_rdata : request_data;
                        end
                        parse_state <= 3'd0;
                    end
                    default: parse_state <= 3'd0;
                endcase
            end

            if (response_active && !tx_busy && !tx_start) begin
                tx_start <= 1'b1;
                case (response_index)
                    3'd0: tx_data <= 8'h5A;
                    3'd1: tx_data <= response_command;
                    3'd2: tx_data <= response_addr;
                    3'd3: tx_data <= response_data[7:0];
                    3'd4: tx_data <= response_data[15:8];
                    3'd5: tx_data <= response_data[23:16];
                    3'd6: tx_data <= response_data[31:24];
                    default: tx_data <= response_checksum;
                endcase
                if (response_index == 3'd7)
                    response_active <= 1'b0;
                else
                    response_index <= response_index + 3'd1;
            end
        end
    end
endmodule
