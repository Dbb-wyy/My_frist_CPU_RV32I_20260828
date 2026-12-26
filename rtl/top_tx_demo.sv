`timescale 1ns / 1ps

// 使用已知的三根板卡引脚运行演示。RX 固定为空闲电平。
module top_tx_demo #(
    parameter string PROGRAM_HEX = "Test/test_C/HEXS/test_bubble_uart.hex"
) (
    input logic clk,
    input logic rst_n,
    output logic uart_tx
);
    top #(.PROGRAM_HEX(PROGRAM_HEX)) u_top (
        .clk(clk), .rst_n(rst_n), .uart_tx(uart_tx), .uart_rx(1'b1)
    );
endmodule
