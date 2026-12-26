
`timescale 1ns / 1ps

module rom #(
    parameter int DEPTH = 2048,
    parameter string HEX_FILE = ""
) (
    // 指令读取端口
    input  logic [31:0] addr,
    output logic [31:0] instr,

    // 数据读取端口
    input  logic [31:0] data_addr,
    output logic [31:0] data_rdata
);

    localparam int AW = (DEPTH > 1) ? $clog2(DEPTH) : 1;

    logic [31:0] mem [0:DEPTH-1];

    initial begin
`ifndef SYNTHESIS
        string image;
        integer fd;
`endif
        for (int i = 0; i < DEPTH; i++)
            mem[i] = 32'h0000_0000;

`ifdef SYNTHESIS
        if (HEX_FILE != "")
            $readmemh(HEX_FILE, mem);
`else
        // 多个软件用例共用一个仿真可执行文件，综合只使用参数。
        if (!$value$plusargs("HEX=%s", image))
            image = HEX_FILE;
        if (image != "") begin
            fd = $fopen(image, "r");
            if (fd == 0) $fatal(1, "Cannot open ROM image %s", image);
            $fclose(fd);
            $display("ROM: %s", image);
            $readmemh(image, mem);
        end
`endif
    end

    // RV32I 只取对齐的 32 位指令。越界或未对齐时返回无效编码，
    // 避免截断地址导致 PC 回绕。数据端口仍允许按字节取数。
    assign instr = (addr < DEPTH * 4 && addr[1:0] == 0)
                 ? mem[addr[AW+1:2]] : 32'b0;
    assign data_rdata = (data_addr < DEPTH * 4)
                      ? mem[data_addr[AW+1:2]] : 32'b0;

endmodule
