`timescale 1ns / 1ps

// 8N1，LSB first。使用单字节接收寄存器和粘滞错误标志。
module uart_rx #(
    parameter integer CLK_FREQ_HZ = 50_000_000,
    parameter integer BAUD_RATE = 115_200
) (
    input  logic clk,
    input  logic rst,
    input  logic rx,
    input  logic pop,
    input  logic clear_frame_error,
    input  logic clear_overrun,
    output logic [7:0] data,
    output logic ready,
    output logic frame_error,
    output logic overrun
);
    // 每位至少需要两个时钟。默认配置为 434 个时钟。
    localparam int CLKS_PER_BIT = (CLK_FREQ_HZ + BAUD_RATE / 2) / BAUD_RATE;
    localparam int CW = $clog2(CLKS_PER_BIT < 2 ? 2 : CLKS_PER_BIT);
    localparam logic [CW-1:0] FULL_BIT = CW'(CLKS_PER_BIT - 1);
    localparam logic [CW-1:0] HALF_BIT = CW'(CLKS_PER_BIT / 2 - 1);

    (* ASYNC_REG = "TRUE" *) logic [1:0] rx_sync;
    wire rx_level = rx_sync[1];
    always_ff @(posedge clk) begin
        if (rst) rx_sync <= 2'b11;
        else rx_sync <= {rx_sync[0], rx};
    end

    typedef enum logic [2:0] {IDLE, START, DATA, STOP, WAIT_HIGH} state_t;
    state_t state;
    logic [CW-1:0] counter;
    logic [2:0] bit_index;
    logic [7:0] shift;

    always_ff @(posedge clk) begin
        if (rst) begin
            state       <= IDLE;
            counter     <= '0;
            bit_index   <= '0;
            shift       <= '0;
            data        <= '0;
            ready       <= 1'b0;
            frame_error <= 1'b0;
            overrun     <= 1'b0;
        end else begin
            if (pop) ready <= 1'b0;
            if (clear_frame_error) frame_error <= 1'b0;
            if (clear_overrun) overrun <= 1'b0;

            case (state)
                IDLE: if (!rx_level) begin
                    counter <= HALF_BIT;
                    state <= START;
                end
                START, DATA, STOP: begin
                    if (counter != 0) begin
                        counter <= counter - 1'b1;
                    end else begin
                        counter <= FULL_BIT;
                        case (state)
                            START: begin
                                // 起始位中心必须仍为低电平，过滤短脉冲。
                                bit_index <= '0;
                                state <= rx_level ? IDLE : DATA;
                            end
                            DATA: begin
                                shift[bit_index] <= rx_level;
                                bit_index <= bit_index + 1'b1;
                                if (bit_index == 3'd7) state <= STOP;
                            end
                            STOP: begin
                                if (!rx_level) begin
                                    frame_error <= 1'b1;
                                    state <= WAIT_HIGH;
                                end else begin
                                    state <= IDLE;
                                    // 同周期取走旧字节时，新字节可以立即填入。
                                    if (!ready || pop) begin
                                        data <= shift;
                                        ready <= 1'b1;
                                    end else begin
                                        overrun <= 1'b1;
                                    end
                                end
                            end
                            default: state <= IDLE;
                        endcase
                    end
                end
                // 停止位错误后先等待线路恢复空闲，避免持续低电平反复起帧。
                WAIT_HIGH: if (rx_level) state <= IDLE;
                default: state <= IDLE;
            endcase
        end
    end
endmodule
