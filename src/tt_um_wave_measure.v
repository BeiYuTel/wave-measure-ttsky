// 基于统一硬件时基的可编程数字波形发生与时序测量芯片。
module tt_um_wave_measure #(
    parameter FREF_HZ = 50000000
) (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);
    localparam [31:0] CHIP_ID_VALUE = 32'h574D0001;
    localparam [31:0] VERSION_VALUE = 32'h00030000;
    localparam [31:0] CAPABILITIES_VALUE = 32'h0000001B;

    // UART 与寄存器桥
    wire [7:0] rx_data;
    wire rx_valid;
    wire [7:0] reg_addr;
    wire reg_req, reg_write;
    wire [31:0] reg_wdata;
    reg  [31:0] reg_rdata;
    reg  [31:0] reg_rdata_next;
    wire [7:0] tx_data;
    wire tx_start, tx_busy, uart_tx_pin;

    uart_rx #(.FREF_HZ(FREF_HZ), .BAUD(115200)) u_uart_rx (
        .clk(clk), .rst_n(rst_n), .rx(uio_in[0]),
        .data(rx_data), .data_valid(rx_valid)
    );

    uart_tx #(.FREF_HZ(FREF_HZ), .BAUD(115200)) u_uart_tx (
        .clk(clk), .rst_n(rst_n), .data(tx_data), .start(tx_start),
        .tx(uart_tx_pin), .busy(tx_busy)
    );

    uart_reg_bridge u_bridge (
        .clk(clk), .rst_n(rst_n), .rx_data(rx_data), .rx_valid(rx_valid),
        .reg_addr(reg_addr), .reg_req(reg_req), .reg_write(reg_write),
        .reg_wdata(reg_wdata), .reg_rdata(reg_rdata),
        .tx_data(tx_data), .tx_start(tx_start), .tx_busy(tx_busy)
    );

    // 用户寄存器
    reg wave_enable;
    reg wave_mode_pwm;
    reg [31:0] ftw_reg;
    reg [15:0] duty_reg;
    reg [3:0] meas_cfg_reg;
    reg [31:0] scratch_reg;
    reg user_meas_start, user_self_start, user_phase_clear;
    reg [5:0] boot_delay;
    reg [15:0] alive_counter;

    // 测量结果
    wire meas_busy, meas_valid;
    wire [2:0] meas_error;
    wire [31:0] meas_total, meas_high, meas_low;
    wire [15:0] meas_periods;
    wire meas_high_valid, meas_low_valid;
    wire [31:0] timebase;

    // 自测
    wire self_active, self_busy, self_pass, self_fail, self_done;
    wire [3:0] self_index, self_reason;
    wire [31:0] self_max_error, self_last_total;
    wire [31:0] self_ftw;
    wire self_phase_clear, self_meas_start;

    selftest_sweep u_selftest (
        .clk(clk), .rst_n(rst_n), .start(user_self_start),
        .meas_valid(meas_valid), .meas_error(meas_error),
        .meas_total(meas_total), .meas_high(meas_high),
        .active(self_active), .busy(self_busy), .pass(self_pass),
        .fail(self_fail), .done(self_done), .test_index(self_index),
        .fail_reason(self_reason), .max_error(self_max_error),
        .last_total(self_last_total), .ftw(self_ftw),
        .phase_clear(self_phase_clear), .meas_start(self_meas_start)
    );

    wire [31:0] effective_ftw = self_active ? self_ftw : ftw_reg;
    wire [15:0] effective_duty = self_active ? 16'h4000 : duty_reg;
    wire effective_mode = self_active ? 1'b1 : wave_mode_pwm;
    wire effective_enable = self_active | wave_enable;
    wire [3:0] effective_meas_cfg = self_active ? 4'b1000 : meas_cfg_reg;

    wire wave;
    wave_nco u_nco (
        .clk(clk), .rst_n(rst_n), .enable(effective_enable),
        .phase_clear(user_phase_clear | self_phase_clear),
        .ftw(effective_ftw), .duty(effective_duty),
        .mode_pwm(effective_mode), .wave(wave)
    );

    wire measure_input = self_active ? wave : (ui_in[1] ? ui_in[0] : wave);
    measure_timestamp #(.FREF_HZ(FREF_HZ)) u_measure (
        .clk(clk), .rst_n(rst_n), .start(user_meas_start | self_meas_start),
        .cfg(effective_meas_cfg), .async_in(measure_input),
        .busy(meas_busy), .valid(meas_valid), .error(meas_error),
        .total_ticks(meas_total), .high_ticks(meas_high), .low_ticks(meas_low),
        .periods(meas_periods), .high_valid(meas_high_valid),
        .low_valid(meas_low_valid), .timebase(timebase)
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wave_enable <= 1'b0;
            wave_mode_pwm <= 1'b0;
            ftw_reg <= 32'h01000000;
            duty_reg <= 16'h8000;
            meas_cfg_reg <= 4'b0100;
            scratch_reg <= 32'd0;
            user_meas_start <= 1'b0;
            user_self_start <= 1'b0;
            user_phase_clear <= 1'b0;
        end else begin
            user_meas_start <= 1'b0;
            user_self_start <= 1'b0;
            user_phase_clear <= 1'b0;
            if (reg_req && reg_write) begin
                case (reg_addr)
                    8'h00: begin
                        wave_enable <= reg_wdata[0];
                        if (reg_wdata[1] && !self_busy)
                            user_meas_start <= 1'b1;
                        if (reg_wdata[2] && !self_busy && !meas_busy)
                            user_self_start <= 1'b1;
                        if (reg_wdata[3])
                            user_phase_clear <= 1'b1;
                    end
                    8'h08: ftw_reg <= reg_wdata;
                    8'h0C: begin
                        duty_reg <= reg_wdata[15:0];
                        wave_mode_pwm <= reg_wdata[16];
                    end
                    8'h10: meas_cfg_reg <= reg_wdata[3:0];
                    8'h3C: scratch_reg <= reg_wdata;
                    default: begin end
                endcase
            end
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            boot_delay <= 6'd0;
            alive_counter <= 16'd0;
        end else begin
            alive_counter <= alive_counter + 16'd1;
            if (!(&boot_delay))
                boot_delay <= boot_delay + 6'd1;
        end
    end

    wire boot_done = &boot_delay;

    always @* begin
        case (reg_addr)
            8'h00: reg_rdata_next = {31'd0, wave_enable};
            8'h04: reg_rdata_next = {21'd0, self_fail, self_pass, self_busy,
                                     1'b0, meas_error, 1'b0, meas_valid,
                                     meas_busy, wave_enable};
            8'h08: reg_rdata_next = ftw_reg;
            8'h0C: reg_rdata_next = {15'd0, wave_mode_pwm, duty_reg};
            8'h10: reg_rdata_next = {28'd0, meas_cfg_reg};
            8'h14: reg_rdata_next = meas_total;
            8'h18: reg_rdata_next = meas_high;
            8'h1C: reg_rdata_next = meas_low;
            8'h20: reg_rdata_next = {14'd0, meas_low_valid,
                                     meas_high_valid, meas_periods};
            8'h24: reg_rdata_next = {23'd0, self_done,
                                     self_reason, self_index};
            8'h28: reg_rdata_next = self_max_error;
            8'h2C: reg_rdata_next = self_last_total;
            8'h30: reg_rdata_next = CHIP_ID_VALUE;
            8'h34: reg_rdata_next = VERSION_VALUE;
            8'h38: reg_rdata_next = CAPABILITIES_VALUE;
            8'h3C: reg_rdata_next = scratch_reg;
            8'h40: reg_rdata_next = 32'd0;
            8'h44: reg_rdata_next = {alive_counter, 14'd0,
                                     boot_done, alive_counter[15]};
            default: reg_rdata_next = 32'd0;
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            reg_rdata <= 32'd0;
        else
            reg_rdata <= reg_rdata_next;
    end

    assign uo_out[0] = wave;
    assign uo_out[1] = meas_valid;
    assign uo_out[2] = self_busy;
    assign uo_out[3] = self_pass;
    assign uo_out[4] = self_fail;
    assign uo_out[5] = alive_counter[15];
    assign uo_out[6] = meas_valid | self_done;
    assign uo_out[7] = 1'b0;

    assign uio_out = {6'd0, uart_tx_pin, 1'b0};
    assign uio_oe  = 8'b00000010;

    wire unused_ok = &{1'b0, ena, ui_in[7:2], uio_in[7:1], timebase[31:0]};
endmodule
