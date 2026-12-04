// 相位累加式数字波形发生器：只输出数字方波或 PWM，不包含 DAC。
module wave_nco (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        enable,
    input  wire        phase_clear,
    input  wire [31:0] ftw,
    input  wire [15:0] duty,
    input  wire        mode_pwm,
    output wire        wave
);
    reg [31:0] phase;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            phase <= 32'd0;
        else if (phase_clear)
            phase <= 32'd0;
        else if (enable)
            phase <= phase + ftw;
    end

    assign wave = enable ? (mode_pwm ? (phase[31:16] < duty) : phase[31]) : 1'b0;
endmodule
