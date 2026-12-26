import cpu_pkg::*;

module controller (
    input  instr_type_t  instr_type,
    input  logic [2:0]   funct3,
    input  logic [6:0]   funct7,

    output alu_op_t      alu_op,
    output alu_a_sel_t   alu_a_sel,
    output alu_b_sel_t   alu_b_sel,

    output imm_type_t    imm_type,

    output logic         reg_write,

    output logic         mem_read,
    output logic         mem_write,
    output mem_size_t    mem_size,
    output logic         mem_unsigned,

    output wb_sel_t      wb_sel,

    output logic         branch,
    output branch_type_t branch_type,
    output logic         jump
);

    // 子函数：从 funct3/funct7 译出 R 型 ALU 操作
    function automatic alu_op_t decode_r_op;
        input logic [2:0] f3;
        input logic [6:0] f7;
        case (f3)
            3'b000:  decode_r_op = f7[5] ? ALU_SUB : ALU_ADD;
            3'b001:  decode_r_op = ALU_SLL;
            3'b010:  decode_r_op = ALU_SLT;
            3'b011:  decode_r_op = ALU_SLTU;
            3'b100:  decode_r_op = ALU_XOR;
            3'b101:  decode_r_op = f7[5] ? ALU_SRA : ALU_SRL;
            3'b110:  decode_r_op = ALU_OR;
            default: decode_r_op = ALU_AND;   // 3'b111
        endcase
    endfunction

    // 子函数：从 funct3/funct7 译出 I 型(立即数) ALU 操作
    function automatic alu_op_t decode_i_op;
        input logic [2:0] f3;
        input logic [6:0] f7;
        case (f3)
            3'b000: decode_i_op = ALU_ADD;    // ADDI
            3'b010: decode_i_op = ALU_SLT;    // SLTI
            3'b011: decode_i_op = ALU_SLTU;   // SLTIU
            3'b100: decode_i_op = ALU_XOR;    // XORI
            3'b110: decode_i_op = ALU_OR;     // ORI
            3'b111: decode_i_op = ALU_AND;    // ANDI
            3'b001: decode_i_op = ALU_SLL;    // SLLI
            default:decode_i_op = f7[5] ? ALU_SRA : ALU_SRL; // SRAI / SRLI (f3=101)
        endcase
    endfunction

    always_comb begin
        // ---------- 默认值：保证任何分支下都有确定输出，杜绝锁存 ----------
        alu_op      = ALU_ADD;
        alu_a_sel   = ALU_A_RS1;
        alu_b_sel   = ALU_B_IMM;
        imm_type    = IMM_I;
        reg_write   = 1'b0;
        mem_read    = 1'b0;
        mem_write   = 1'b0;
        mem_size    = MEM_WORD;
        mem_unsigned= 1'b0;
        wb_sel      = WB_ALU;
        branch      = 1'b0;
        branch_type = BR_EQ;
        jump        = 1'b0;

        // 未实现的 opcode 和保留的子编码都不写寄存器或存储器，
        // 不发起读操作或改变控制流。此核没有异常入口，PC 顺序前进。
        case (instr_type)
            INST_R: begin
                alu_b_sel = ALU_B_RS2;
                alu_op    = decode_r_op(funct3, funct7);
                // funct7=0100000 只允许 SUB 和 SRA，排除 M 扩展等编码。
                reg_write = (funct7 == 7'b0000000) ||
                            (funct7 == 7'b0100000 &&
                             (funct3 == 3'b000 || funct3 == 3'b101));
            end

            INST_I: begin
                alu_op = decode_i_op(funct3, funct7);
                // 非移位指令的高七位属于立即数，不能按 funct7 检查。
                case (funct3)
                    3'b001: reg_write = (funct7 == 7'b0000000);
                    3'b101: reg_write = (funct7 == 7'b0000000 ||
                                         funct7 == 7'b0100000);
                    default: reg_write = 1'b1;
                endcase
            end

            INST_LOAD: begin
                wb_sel = WB_MEM;
                case (funct3)
                    3'b000, 3'b100: begin mem_read = 1; mem_size = MEM_BYTE; end
                    3'b001, 3'b101: begin mem_read = 1; mem_size = MEM_HALF; end
                    3'b010:         begin mem_read = 1; mem_size = MEM_WORD; end
                    default: ;
                endcase
                mem_unsigned = funct3[2] && mem_read;
                reg_write    = mem_read;
            end

            INST_STORE: begin
                imm_type = IMM_S;
                case (funct3)
                    3'b000: begin mem_write = 1; mem_size = MEM_BYTE; end
                    3'b001: begin mem_write = 1; mem_size = MEM_HALF; end
                    3'b010: begin mem_write = 1; mem_size = MEM_WORD; end
                    default: ;
                endcase
            end

            INST_BRANCH: begin
                alu_b_sel = ALU_B_RS2;
                imm_type  = IMM_B;
                case (funct3)
                    BR_EQ,  BR_NE:  begin branch = 1; alu_op = ALU_SUB; end
                    BR_LT,  BR_GE:  begin branch = 1; alu_op = ALU_SLT; end
                    BR_LTU, BR_GEU: begin branch = 1; alu_op = ALU_SLTU; end
                    default: ;
                endcase
                if (branch) branch_type = branch_type_t'(funct3);
            end

            INST_JAL: begin
                reg_write = 1'b1;
                wb_sel    = WB_PC4;
                jump      = 1'b1;
                alu_a_sel = ALU_A_PC;
                imm_type  = IMM_J;
            end

            INST_JALR: begin
                if (funct3 == 3'b000) begin
                    reg_write = 1'b1;
                    wb_sel    = WB_PC4;
                    jump      = 1'b1;
                end
            end

            INST_LUI: begin
                reg_write = 1'b1;
                alu_op    = ALU_COPY_B;
                imm_type  = IMM_U;
            end

            INST_AUIPC: begin
                reg_write = 1'b1;
                alu_a_sel = ALU_A_PC;
                imm_type  = IMM_U;
            end

            default: ;
        endcase
    end

endmodule
