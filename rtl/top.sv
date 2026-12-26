`timescale 1ns / 1ps

module top #(
    parameter string PROGRAM_HEX = "Test/test_C/HEXS/test_bubble_uart.hex"
) (
    input  logic clk,
    input  logic rst_n,
    output logic uart_tx,
    input  logic uart_rx
);
    localparam int MEM_WORDS = 2048;
    localparam logic [31:0] MEM_BYTES = MEM_WORDS * 4;
    localparam logic [31:0] RAM_BASE = 32'h1000_0000;
    localparam logic [31:0] UART_TXDATA_ADDR = 32'h3000_0000;
    localparam logic [31:0] UART_STATUS_ADDR = 32'h3000_0004;
    localparam logic [31:0] UART_RXDATA_ADDR = 32'h3000_0008;
    localparam int UART_CLK_FREQ_HZ = 50_000_000;
    localparam int UART_BAUD_RATE   = 115_200;

    // 外部按键相对于 clk 异步。同步后统一复位 CPU 和 UART。
    (* ASYNC_REG = "TRUE" *) logic [1:0] rst_sync = 2'b11;
    always_ff @(posedge clk)
        rst_sync <= {rst_sync[0], ~rst_n};
    wire rst = rst_sync[1];

    logic [31:0] pc, instr;
    logic [31:0] dmem_addr, dmem_wdata, dmem_rdata;
    logic dmem_re, dmem_we;
    logic [3:0] dmem_be;
    logic [31:0] rom_rdata, ram_rdata;
    logic txe, tc, rx_ready, rx_frame_error, rx_overrun;
    logic [7:0] rx_data;

    wire status_sel = dmem_addr == UART_STATUS_ADDR;
    wire rxdata_sel = dmem_addr == UART_RXDATA_ADDR;
    wire status_we = dmem_we && dmem_be[0] && status_sel;
    wire txdata_we = dmem_we && dmem_be[0] &&
                     dmem_addr == UART_TXDATA_ADDR;

    // RAM 自行检查范围，未命中时回读 0。读取 RXDATA 才会取走字节。
    assign dmem_rdata = (dmem_addr < MEM_BYTES) ? rom_rdata :
                        status_sel ? {27'b0, rx_overrun, rx_frame_error, rx_ready, tc, txe} :
                        rxdata_sel ? (rx_ready ? {24'b0, rx_data} : 32'b0) :
                        ram_rdata;

    cpu u_cpu (
        .clk(clk), .rst(rst), .pc(pc), .instr(instr),
        .dmem_addr(dmem_addr), .dmem_wdata(dmem_wdata), .dmem_rdata(dmem_rdata),
        .dmem_re(dmem_re), .dmem_we(dmem_we), .dmem_be(dmem_be)
    );

    rom #(.DEPTH(MEM_WORDS), .HEX_FILE(PROGRAM_HEX)) u_rom (
        .addr(pc), .instr(instr), .data_addr(dmem_addr), .data_rdata(rom_rdata)
    );

    ram #(.DEPTH(MEM_WORDS), .RAM_BASE(RAM_BASE)) u_ram (
        .clk(clk), .addr(dmem_addr), .wdata(dmem_wdata), .rdata(ram_rdata),
        .we(dmem_we), .be(dmem_be)
    );

    uart_tx #(.CLK_FREQ_HZ(UART_CLK_FREQ_HZ), .BAUD_RATE(UART_BAUD_RATE)) u_uart_tx (
        .clk(clk), .rst(rst), .txdata_we(txdata_we), .txdata(dmem_wdata[7:0]),
        .txe(txe), .tc(tc), .tx(uart_tx)
    );

    uart_rx #(.CLK_FREQ_HZ(UART_CLK_FREQ_HZ), .BAUD_RATE(UART_BAUD_RATE)) u_uart_rx (
        .clk(clk), .rst(rst), .rx(uart_rx),
        .pop(dmem_re && rxdata_sel),
        .clear_frame_error(status_we && dmem_wdata[3]),
        .clear_overrun(status_we && dmem_wdata[4]),
        .data(rx_data), .ready(rx_ready), .frame_error(rx_frame_error), .overrun(rx_overrun)
    );
endmodule
