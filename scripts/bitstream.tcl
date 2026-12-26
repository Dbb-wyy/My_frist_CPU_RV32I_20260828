# 非工程模式，只生成本地文件。工作目录为 build/vivado。
set root [file normalize [file join [file dirname [info script]] ..]]
set image [file join $root build c test_bubble_uart.hex]
if {[info exists ::env(RV32I_PROGRAM_HEX)]} {
    set image [file normalize $::env(RV32I_PROGRAM_HEX)]
}
if {![file isfile $image] || [file size $image] == 0} {
    error "Missing or empty ROM image: $image"
}

set top_module top_tx_demo
set rx_pin ""
set rx_check [expr {$argv eq "--rx-check"}]
if {$rx_check} {
    # 保留 RX 逻辑并跑实现。此模式没有板级 RX 约束，不生成位流。
    set top_module top
} elseif {[llength $argv] == 1 && [regexp {^[A-Z]+[0-9]+$} [lindex $argv 0]]} {
    set top_module top
    set rx_pin [lindex $argv 0]
} elseif {[llength $argv] != 0} {
    error "Usage: bitstream.tcl ?--rx-check|UART_RX_PACKAGE_PIN?"
}

set_param general.maxThreads 4
read_verilog -sv [file join $root rtl cpu_pkg.sv]
foreach src [lsort [glob [file join $root rtl *.sv]]] {
    if {[file tail $src] ne "cpu_pkg.sv"} { read_verilog -sv $src }
}
read_xdc [file join $root constraint top_v1.xdc]
synth_design -top $top_module -part xc7a35tfgg484-2 -generic [list PROGRAM_HEX=$image]
if {$rx_pin ne ""} {
    set_property -dict [list PACKAGE_PIN $rx_pin IOSTANDARD LVCMOS33 PULLTYPE PULLUP] [get_ports uart_rx]
}

opt_design
place_design
phys_opt_design
route_design

report_route_status -file route.rpt
report_utilization -file utilization.rpt
report_cdc -file cdc.rpt
report_timing_summary -delay_type min_max -report_unconstrained -file timing.rpt
report_drc -file drc.rpt
write_checkpoint -force routed.dcp

# 不允许缺少系统时钟或存在建立/保持时间违例的实现进入交付。
if {[llength [get_clocks sys_clk]] != 1 || [get_property PERIOD [get_clocks sys_clk]] != 20.0} {
    error "Expected the 50 MHz sys_clk constraint"
}
foreach delay {max min} {
    set path [get_timing_paths -delay_type $delay -max_paths 1]
    if {![llength $path] || [get_property SLACK $path] < 0} {
        error "Timing check failed for $delay paths, see timing.rpt"
    }
}
if {!$rx_check} {
    set output [file rootname [file tail $image]]
    if {$rx_pin ne ""} { append output "_dual" }
    write_bitstream -force ${output}.bit
}
