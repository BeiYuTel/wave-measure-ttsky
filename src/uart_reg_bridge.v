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
    input  wire        tx_busy,
    output wire [31:0] error_counts
);
    reg [2:0] parse_state;
    reg [7:0] command;
    reg [7:0] checksum;
    reg [31:0] request_data;

    // 半帧中断后不能永久停留在解析状态。50 MHz 下 20000 个时钟约为
    // 4.6 个完整 UART 字节时间，正常连续帧不会触发该超时。
    localparam [14:0] PARSE_TIMEOUT = 15'd20000;
    reg [14:0] parse_timeout;

    reg response_active;
    reg [2:0] response_index;
    reg [7:0] response_command;
    reg [7:0] response_addr;
    reg [31:0] response_data;
    reg [7:0] checksum_error_count;
    reg [7:0] timeout_error_count;
    reg [7:0] command_error_count;

    wire [7:0] response_checksum = response_command ^ response_addr ^
        response_data[7:0] ^ response_data[15:8] ^
        response_data[23:16] ^ response_data[31:24];

    function [7:0] saturating_increment;
        input [7:0] value;
        begin
            saturating_increment = (value == 8'hFF) ? value : value + 8'd1;
        end
    endfunction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            parse_state <= 3'd0;
            command <= 8'd0;
            checksum <= 8'd0;
            request_data <= 32'd0;
            parse_timeout <= 15'd0;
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
            checksum_error_count <= 8'd0;
            timeout_error_count <= 8'd0;
            command_error_count <= 8'd0;
        end else begin
            reg_req <= 1'b0;
            tx_start <= 1'b0;

            if ((parse_state == 3'd0) || rx_valid) begin
                parse_timeout <= 15'd0;
            end else if (parse_timeout == PARSE_TIMEOUT) begin
                parse_state <= 3'd0;
                parse_timeout <= 15'd0;
                timeout_error_count <= saturating_increment(timeout_error_count);
            end else begin
                parse_timeout <= parse_timeout + 15'd1;
            end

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
                        if (rx_data != checksum) begin
                            checksum_error_count <=
                                saturating_increment(checksum_error_count);
                        end else if ((command != 8'h00) && (command != 8'h01)) begin
                            command_error_count <=
                                saturating_increment(command_error_count);
                        end else begin
                            reg_req <= 1'b1;
                            reg_write <= (command == 8'h01);
                            reg_wdata <= request_data;
                            response_active <= 1'b1;
                            response_index <= 3'd0;
                            response_command <= command;
                            response_addr <= reg_addr;
                            response_data <= (command == 8'h00) ?
                                             reg_rdata : request_data;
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

    assign error_counts = {8'd0, command_error_count,
                           timeout_error_count, checksum_error_count};
endmodule
