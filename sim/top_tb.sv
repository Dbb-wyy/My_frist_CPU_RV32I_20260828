`timescale 1ns / 1ps

module top_tb #(
    parameter string PROGRAM_HEX = "Test/test_C/HEXS/test_bubble_uart.hex"
);
    // 与板上一致，50 MHz 时钟与 115200 baud 对应 434 周期/位。
    localparam time BIT_TIME = 8680ns;
    logic clk = 0;
    logic rst_n = 0;
    logic uart_tx;
    logic uart_rx = 1;
    string test_name;
    string expected_tx;
    int unsigned tx_count = 0;
    int unsigned max_cycles;

    top #(.PROGRAM_HEX(PROGRAM_HEX)) u_top (
        .clk(clk), .rst_n(rst_n), .uart_tx(uart_tx), .uart_rx(uart_rx)
    );
    always #10 clk = ~clk;

    task automatic check_reg(input int index, input logic [31:0] expected);
        logic [31:0] actual_value;
        actual_value = u_top.u_cpu.u_datapath.u_regfile.regs[index];
        if (actual_value !== expected)
            $fatal(1, "%s x%0d got %08h expected %08h at PC=%08h",
                   test_name, index, actual_value, expected, u_top.pc);
    endtask

    task automatic send_to_rx(input logic [7:0] value);
        uart_rx = 0;
        #(BIT_TIME);
        for (int i = 0; i < 8; i++) begin
            uart_rx = value[i];
            #(BIT_TIME);
        end
        uart_rx = 1;
        #(BIT_TIME);
    endtask

    // 从 TX 引脚按位解码，验证起始位、停止位、字符与顺序。
    always begin : serial_monitor
        logic [7:0] value;
        @(negedge uart_tx);
        if (rst_n) begin
            #(BIT_TIME / 2);
            if (uart_tx !== 0) $fatal(1, "UART false start");
            for (int i = 0; i < 8; i++) begin
                #(BIT_TIME);
                value[i] = uart_tx;
            end
            #(BIT_TIME);
            if (uart_tx !== 1) $fatal(1, "UART bad stop bit");
            if (tx_count >= expected_tx.len() || value !== expected_tx[tx_count])
                $fatal(1, "%s UART byte %0d got %02h expected %02h",
                       test_name, tx_count, value, expected_tx[tx_count]);
            tx_count++;
        end
    end

    initial begin : run_case
        // 构建脚本对 XSim/Verilator 使用共同的程序名，+HEX 由 ROM 读取。
        if (!$value$plusargs("CASE=%s", test_name)) test_name = "test_bubble_uart";
        case (test_name)
            // 显式写 CR/LF 的字节值，兼容各仿真器的字符串解析。
            "test_bubble_uart":
                expected_tx = string'({16'h0d0a, "=== RV32I Bubble Sort Demo ===", 16'h0d0a,
                                       "Before: 8 3 6 2 9 1 5 4 7", 16'h0d0a,
                                       "After : 1 2 3 4 5 6 7 8 9", 16'h0d0a,
                                       "Check : PASS", 16'h0d0a});
            "test_board-bringup": expected_tx = string'({"Hello World!", 16'h0d0a});
            "test_uart_rx": expected_tx = string'(16'h9621);
            default: expected_tx = "";
        endcase
        max_cycles = (expected_tx.len() == 0) ? 2_000_000 :
                     10_000 + 4500 * expected_tx.len();

        repeat (4) @(negedge clk);
        if (u_top.pc !== 0 || uart_tx !== 1) $fatal(1, "reset state");
        rst_n = 1;

        if (test_name == "test_uart_rx") begin
            repeat (100) @(negedge clk);
            send_to_rx(8'h96);
            send_to_rx(8'h21);
        end

        for (int unsigned cycle = 0; cycle < max_cycles; cycle++) begin
            @(negedge clk);
            if (((test_name == "test_board-bringup") && u_top.tc &&
                 tx_count == expected_tx.len()) ||
                ((test_name != "test_board-bringup") && u_top.instr === 32'h0000006f)) begin
                case (test_name)
                    "test_01_alu": begin
                        check_reg(3, 13); check_reg(4, 7);
                        check_reg(5, 2);  check_reg(6, 11); check_reg(7, 9);
                        check_reg(9, 40); check_reg(10, 2);
                        check_reg(12, 32'hffff_fffe); check_reg(13, 32'h3fff_fffe);
                        check_reg(16, 1); check_reg(17, 0);
                    end
                    "test_02_imm": begin
                        check_reg(1, 32'hffff_ffff); check_reg(2, 2047);
                        check_reg(3, 1); check_reg(4, 0); check_reg(5, 0); check_reg(6, 1);
                        check_reg(7, 32'hffff_fff0); check_reg(8, 85); check_reg(9, 5);
                        check_reg(11, 16); check_reg(12, 4); check_reg(14, 32'hffff_fffc);
                    end
                    "test_03_branch": check_reg(10, 0);
                    "test_04_jump": begin
                        check_reg(1, 0); check_reg(2, 100); check_reg(5, 12); check_reg(10, 6);
                    end
                    "test_05_lui_auipc": begin
                        check_reg(1, 32'h1234_5000); check_reg(2, 32'h1004);
                    end
                    "test_06_mem_word_asm": begin
                        check_reg(2, 32'h55); check_reg(3, 32'haa); check_reg(4, 32'haa);
                    end
                    "test_06_mem_word_c", "test_07_mem_lanes", "test_bubble_uart",
                    "test_uart_rx": check_reg(31, 32'h600d);
                    "test_Data_In_BSS", "test_Data_In_ROM": check_reg(31, 32'h1234_5678);
                    "test_bubble": check_reg(31, 32'h12345);
                    "test_narc_v1": check_reg(31, 32'h197);
                    "test_board-bringup": ;
                    default: $fatal(1, "Unknown CASE: %s", test_name);
                endcase
                if (tx_count != expected_tx.len() || uart_tx !== 1 || !u_top.tc)
                    $fatal(1, "%s incomplete transmission: %0d/%0d", test_name,
                           tx_count, expected_tx.len());
                $display("[SYSTEM PASS] %s (%0d UART bytes)", test_name, tx_count);
                $finish;
            end
        end
        $fatal(1, "%s timed out, PC=%08h, UART bytes=%0d", test_name, u_top.pc, tx_count);
    end
endmodule
