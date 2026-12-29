# My_frist_CPU_RV32I

用 SystemVerilog 实现的第一代单周期 RISC-V 软核，目标器件为 Artix-7
`xc7a35tfgg484-2`。通过 8 KB 指令 ROM、8 KB 数据 RAM 和轮询式 UART，
运行 GCC 编译的裸机 C 程序。默认演示会排序九个数字，并从串口报告结果。

## 构建与仿真

使用 GNU Make、Python 3、支持 `rv32i/ilp32` 的交叉 GCC、binutils 和
`libgcc`，以及 Vivado 2025.2.1 的 `xvlog`、`xelab`、`xsim`。以下命令从仓库根目录运行。

```sh
make -C Test/test_S
make -C Test/test_C
python3 scripts/regress.py
```

汇编和 C 的 ELF、HEX 分别写入 `build/asm/` 和 `build/c/`。
可通过 `CROSS=工具链前缀` 指定交叉工具链，默认 `riscv64-unknown-elf-`。
源目录中的已有 ELF、HEX 保持原样。仿真脚本会重建程序，运行模块测试，
再用新 HEX 做整机回归，日志写入 `build/xsim/`，用例失败时返回非零状态。
XSim 需要能在本机启动仿真内核。若受容器沙箱限制，请在安装 Vivado 的本地主机终端运行。

Vivado GUI 的仿真顶层是 `top_tb`。打开仓库的 `.xpr` 并运行
**Run Behavioral Simulation** 可单独检查随仓库保存的冒泡排序 HEX。
该测试台以 50 MHz 驱动 `clk`，在下降沿释放低有效 `rst_n`，
识别 C 程序返回后的自跳转并检查 `x31`。串口测试直接按 8N1 解码
`uart_tx` 引脚电平，比较完整输出并检查发送结束状态。

```text
=== RV32I Bubble Sort Demo ===
Before: 8 3 6 2 9 1 5 4 7
After : 1 2 3 4 5 6 7 8 9
Check : PASS
```

串口实际字节流以一组 CRLF 起始，每行也以 CRLF 结束。加载冒泡排序位流后，程序从复位入口启动并输出一次，
排序自检通过时返回 `0x600D`。本次板测验证的是 JTAG 加载后的输出。

### 回归覆盖

| 类型 | 检查内容 |
| --- | --- |
| RTL 模块 | ALU、译码、控制器、立即数、PC、寄存器堆、RAM、UART TX、UART RX |
| 7 个汇编程序 | R 型和立即数运算、6 种分支、JAL/JALR、LUI/AUIPC、字和子字访存、符号扩展 |
| 8 个 C 程序 | ROM 常量、初始化数据、BSS、RAM、排序、水仙花数、Hello World 首条消息、排序串口输出、RX 软件回传 |

RX 模块测试涵盖短起始脉冲、完整帧、溢出保留旧字节、停止位错误、错误清除和复位。
整机回传用例从 RX 引脚送入 `0x96` 和 `0x21`，验证 CPU 经 MMIO 取数并从 TX 引脚
回送这两个字节。另检查只计算 `RXDATA` 地址的 ALU 指令不会取走字节。

## 存储器与软件接口

| 地址 | 区域或寄存器 | 访问规则 |
| --- | --- | --- |
| `0x0000_0000–0x0000_1FFF` | ROM | 异步取指和数据读取，禁止写入 |
| `0x1000_0000–0x1000_1FFF` | RAM | 异步读、同步写，支持字节使能 |
| `0x3000_0000` | UART TXDATA | 写低字节入队，软件先轮询 `TXE` |
| `0x3000_0004` | UART STATUS | 位 0 `TXE`，位 1 `TC`，位 2 `RXNE`，位 3 `FE`，位 4 `ORE` |
| `0x3000_0008` | UART RXDATA | 读低字节并取走当前字节。空时读到 0，使用 `RXNE` 区分空和收到 `0x00` |

推荐用自然对齐的 32 位 `volatile` MMIO 访问。UART 为 115200 baud、8N1、无流控。
`TXE` 表示发送缓冲能接收新字节，`TC` 表示线路发送完毕。
`FE` 表示停止位错误，错误帧被丢弃。
`ORE` 表示新帧到达时接收缓冲已满，旧字节保留，新字节丢弃。
这两个错误位保持到复位或软件在 STATUS 的对应位写 1。若清除和新错误同拍，新错误优先。

C 启动代码先设置栈顶 `0x1000_2000`，再从 ROM 拷贝 `.data` 到 RAM、
清零 `.bss`、调用 `main`，最后把返回码写入 `x31` 并停在自跳转。
链接脚本和启动代码在 [Test/test_C](Test/test_C/)。指令与只读数据用
`objcopy -O verilog --verilog-data-width 4` 生成 ROM 的 32 位字镜像。
综合用 `PROGRAM_HEX` 指定镜像，批量仿真用 `+HEX=` 覆盖该参数。

## Artix-7 离线实现

默认 `top_tx_demo` 使用已有三根板级引脚，内部的 RX 接空闲电平。

| 信号 | 封装引脚 | 规格 |
| --- | --- | --- |
| `clk` | V4 | LVCMOS33，50 MHz |
| `rst_n` | U7 | LVCMOS33，低有效，上拉，两级同步 |
| `uart_tx` | W21 | LVCMOS33，驱动 12 mA |
| `uart_rx` | T20 | 达芬奇 Lite 板载 USB UART 接收，LVCMOS33 |

默认生成冒泡排序 TX 演示位流，输出目录为 `build/vivado/`。

```sh
make -C Test/test_C
mkdir -p build/vivado
(cd build/vivado && vivado -mode batch -source ../../scripts/bitstream.tcl)
```

以下两种双向构建均使用 `make -C Test/test_C` 生成的
`build/c/test_uart_rx.hex`。可先用回传程序检查双向设计的离线实现。

```sh
mkdir -p build/vivado-rx
(cd build/vivado-rx && RV32I_PROGRAM_HEX=../c/test_uart_rx.hex \
  vivado -mode batch -source ../../scripts/bitstream.tcl -tclargs --rx-check)
```

`--rx-check` 保留 RX 逻辑并输出布线、时序、资源和 DRC 报告。
该模式的 RX 引脚未绑定，脚本只输出实现检查点。达芬奇 Lite 的 IO 分配表
与《达芬奇-lite 之 FPGA 开发指南》表 12.5.1 均指定 RX 为 T20、
TX 为 W21。在该板上可生成双向测试位流。

```sh
mkdir -p build/vivado-board-rx
(cd build/vivado-board-rx && RV32I_PROGRAM_HEX=../c/test_uart_rx.hex \
  vivado -mode batch -source ../../scripts/bitstream.tcl -tclargs T20)
```

产物为 `build/vivado-board-rx/test_uart_rx_dual.bit`。构建脚本会检查 50 MHz
建立和保持时序，通过后才进入位流生成。

## 范围与已知限制

| 指令类别 | 支持的指令 |
| --- | --- |
| 寄存器运算 | ADD、SUB、AND、OR、XOR、SLL、SRL、SRA、SLT、SLTU |
| 立即数运算 | ADDI、ANDI、ORI、XORI、SLLI、SRLI、SRAI、SLTI、SLTIU |
| 分支和跳转 | BEQ、BNE、BLT、BGE、BLTU、BGEU、JAL、JALR |
| 访存 | LB、LBU、LH、LHU、LW、SB、SH、SW |
| 高位立即数 | LUI、AUIPC |

- 回归使用合法的 RV32I 程序镜像。当前实现无异常、CSR、中断和特权态。
- 不对齐的数据读返回 0，写入被抑制。ROM 取指越界或未对齐时返回无效字，
  不会回绕，也没有取指异常入口。
- 寄存器堆的 `x0` 固定为零，其余寄存器由软件初始化。复位按键两级同步，
  未加消抖。数据 RAM 也没有运行时硬件清零。
- UART RX 只有一字节缓存，采用每位中心单次采样。更深 FIFO、UART 中断、
  总线和流水线属于后续扩展。
- 历史板测记录为 Artix-7 每秒发送一次 `Hello World!`。2026-12-27 通过 JTAG
  下载第一代冒泡排序位流，CH340 实测串口输出与仿真逐字节一致。
  双向位流也在板载串口通过了 `0x96`、`0x21` 回传测试。物理复位键和冷上电
  自启动尚未做板测。详见 [验收记录](docs/validation.md)。
- [开发计划](Plan/plan_dev.md) 保留原始里程碑。原有 [模块讲解](docs/By_ai/)
  按当前源码校对，构建和复现步骤集中在本页。
