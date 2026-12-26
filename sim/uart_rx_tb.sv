`timescale 1ns / 1ps

module uart_rx_tb;
    localparam int BIT_CYCLES = 16;
    logic clk = 0;
    logic rst = 1;
    logic rx = 1;
    logic pop = 0;
    logic clear_frame_error = 0, clear_overrun = 0;
    logic [7:0] data;
    logic ready, frame_error, overrun;

    uart_rx #(.CLK_FREQ_HZ(16_000_000), .BAUD_RATE(1_000_000)) dut (.*);
    always #31.25 clk = ~clk;

    task automatic frame(input logic [7:0] value, input logic stop);
        rx = 0;
        repeat (BIT_CYCLES) @(negedge clk);
        for (int i = 0; i < 8; i++) begin
            rx = value[i];
            repeat (BIT_CYCLES) @(negedge clk);
        end
        rx = stop;
        repeat (BIT_CYCLES) @(negedge clk);
    endtask

    task automatic check(input logic [2:0] flags, input logic [7:0] value);
        if ({overrun, frame_error, ready} !== flags ||
            (flags[0] && data !== value))
            $fatal(1, "RX got flags=%b data=%02h, expected flags=%b data=%02h",
                   {overrun, frame_error, ready}, data, flags, value);
    endtask

    initial begin
        repeat (4) @(negedge clk);
        check(3'b000, 0);
        rst = 0;

        rx = 0;
        repeat (3) @(negedge clk);
        rx = 1;
        repeat (10 * BIT_CYCLES) @(negedge clk);
        check(3'b000, 0);

        frame(8'ha6, 1);
        check(3'b001, 8'ha6);
        frame(8'h3c, 1);
        check(3'b101, 8'ha6);

        pop = 1;
        @(negedge clk);
        pop = 0;
        check(3'b100, 0);

        frame(8'h12, 0);
        repeat (12 * BIT_CYCLES) @(negedge clk);
        check(3'b110, 0);
        rx = 1;
        repeat (BIT_CYCLES) @(negedge clk);

        clear_frame_error = 1;
        @(negedge clk);
        clear_frame_error = 0;
        check(3'b100, 0);
        clear_overrun = 1;
        @(negedge clk);
        clear_overrun = 0;
        check(3'b000, 0);

        frame(8'hfe, 1);
        check(3'b001, 8'hfe);
        rst = 1;
        @(negedge clk);
        check(3'b000, 0);
        $display("[UNIT PASS] uart_rx_tb");
        $finish;
    end
endmodule
