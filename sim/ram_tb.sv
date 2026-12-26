`timescale 1ns / 1ps

module ram_tb;
    localparam logic [31:0] BASE = 32'h1000_0004;
    logic clk = 0;
    logic [31:0] addr = BASE;
    logic [31:0] wdata = 0, rdata;
    logic we = 0;
    logic [3:0] be = 0;

    ram #(.DEPTH(3), .RAM_BASE(BASE)) dut (.*);
    always #5 clk = ~clk;

    task automatic check(input logic [31:0] address, input logic [31:0] expected);
        addr = address;
        #1;
        if (rdata !== expected)
            $fatal(1, "RAM[%08h] got %08h, expected %08h", address, rdata, expected);
    endtask

    task automatic store(input logic [31:0] address, value, input logic [3:0] mask);
        @(negedge clk);
        addr = address;
        wdata = value;
        we = 1;
        be = mask;
        @(negedge clk);
        we = 0;
    endtask

    initial begin
        check(BASE, 0);
        store(BASE, 32'h1122_3344, 4'b1111);
        store(BASE + 1, 32'h00cc_00aa, 4'b0101);
        check(BASE, 32'h11cc_33aa);
        store(BASE + 8, 32'hfeed_beef, 4'b1111);
        store(BASE + 12, 32'hffff_ffff, 4'b1111);
        store(BASE - 4, 32'hffff_ffff, 4'b1111);
        check(BASE + 8, 32'hfeed_beef);
        check(BASE + 12, 0);
        check(BASE - 4, 0);
        check(BASE, 32'h11cc_33aa);
        $display("[UNIT PASS] ram_tb");
        $finish;
    end
endmodule
