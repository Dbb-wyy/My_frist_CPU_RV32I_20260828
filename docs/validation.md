# 第一代验收记录

2026-12-27，Vivado/XSim 2025.2.1、Verilator 5.020、GNU RISC-V GCC 13.2.0、
GNU objcopy 2.42。目标器件为 `xc7a35tfgg484-2`，系统时钟 50 MHz。

## 软件构建与行为仿真

- 7 个汇编程序和 8 个 C 程序从源码生成 ELF 与 HEX，原有 13 份 HEX
  与对应的新构建逐字节一致。用相同工具链强制重建两次，15 组 ELF 与 HEX 的哈希一致。原有冒泡排序 C、ELF、HEX 和模块讲解保留。
- XSim 四态回归通过 9 个模块测试和 15 个整机用例。Verilator 静态检查与
  同一组 15 个整机用例也通过。冒泡排序从 TX 引脚解码
  得到 102 字节，包含排序前后数组和 `Check : PASS`，软件返回 `0x600D`。
- UART RX 回传测试从引脚送入两个 8N1 帧，CPU 从 MMIO 读取后回送
  `0x96 0x21`，软件返回 `0x600D`。
- Hello World 仿真检查首条完整消息，共 14 字节，未测一秒重复周期。
- 在独立目录中打开原 Vivado 工程副本，运行由工程生成的 XSim 脚本，
  默认相对路径成功载入已有冒泡排序 HEX，串口断言通过。

命令与测试范围见 [README](../README.md)，XSim 日志由回归脚本写入 `build/xsim/`。

## 实现产物

| 配置 | 约束 | 建立 / 保持裕量 | LUT | 产物 |
| --- | --- | ---: | ---: | --- |
| TX 冒泡排序 | V4/U7/W21，50 MHz | +1.395 / +0.121 ns | 2453 | `build/vivado/test_bubble_uart.bit`，另有布线检查点和报告 |
| RX/TX 回传检查 | 系统时钟 50 MHz，RX 未绑定封装引脚 | +1.336 / +0.159 ns | 2349 | `build/vivado-rx/routed.dcp` 和实现报告 |
| 达芬奇 Lite RX/TX 回传 | V4/U7/T20/W21，50 MHz | +2.193 / +0.112 ns | 2363 | `build/vivado-board-rx/test_uart_rx_dual.bit` |

三种配置的布线错误数均为 0。达芬奇 Lite 双向位流由同一回传网表重新绑定
RX T20 后布局布线生成。两份位流均有配置电压属性 `CFGBVS-1` 警告。
未绑定 RX 的检查版另有 `NSTD-1` / `UCIO-1`。

## 板上实测与待验证项

原 README 记录第一代 `test_board-bringup` 在 Artix-7 上每秒发送一次
`Hello World!`。这是历史板测，原周期本次未复测。

2026-12-27 使用 Digilent JTAG 将 `test_bubble_uart.bit` 下载到
`xc7a35t_0` 的易失配置。CH340 串口以 115200 baud、8N1 收到
102 个预期字节，与整机仿真逐字节一致，包含排序前后数组和
`Check : PASS`。本地证据为 `build/board/jtag.log` 和
`build/board/bubble-uart.txt`。

达芬奇 Lite 上，FPGA 通过 T20 从板载 CH340 接收，通过 W21 向 CH340 发送。板上加载
`test_uart_rx_dual.bit` 后，电脑发送 `0x96` 和 `0x21`，
FPGA 依次回传这两个字节，未收到额外字节。日志和串口采集分别在
`build/board/jtag-rx.log` 和 `build/board/uart-rx.bin`。
测试后通过 JTAG 重新加载冒泡排序位流，并再次匹配其 102 字节输出。

物理复位按键、上电自启动及 UART 错误条件仍未做板测。方向与范围见
[开发计划](../Plan/plan_dev.md)。

本轮使用合法程序镜像，非法指令的专项用例、异常处理及完整 ISA 一致性
测试未纳入本轮验收。
