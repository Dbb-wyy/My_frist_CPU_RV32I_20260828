# 从 test_C 或 test_S 引入。所有中间文件和镜像放在独立的输出目录。
CROSS ?= riscv64-unknown-elf-
CC := $(CROSS)gcc
OBJCOPY := $(CROSS)objcopy
TARGET_FLAGS := -march=rv32i -mabi=ilp32
CFLAGS := $(TARGET_FLAGS) -ffreestanding -fno-builtin -fno-common -O0 -Wall
LDFLAGS := $(TARGET_FLAGS) -nostdlib -nostartfiles -T linker.ld

ELFS := $(addprefix $(OUT)/,$(addsuffix .elf,$(PROGRAMS)))
.PHONY: all clean
.DELETE_ON_ERROR:
.SECONDARY:
all: $(ELFS) $(ELFS:.elf=.hex)

$(OUT):
	mkdir -p $@

# 显式生成对象文件，避免临时文件随机名进入 ELF 符号表。
$(OUT)/%.o: %.S Makefile ../firmware.mk | $(OUT)
	$(CC) $(TARGET_FLAGS) -MMD -MP -c $< -o $@

$(OUT)/%.o: %.c Makefile ../firmware.mk | $(OUT)
	$(CC) $(CFLAGS) -MMD -MP -c $< -o $@

$(OUT)/%.elf: $(OUT)/%.o $(START) linker.ld
	$(CC) $(LDFLAGS) $(START) $< $(LDLIBS) -o $@

$(OUT)/%.hex: $(OUT)/%.elf
	$(OBJCOPY) -O verilog --verilog-data-width 4 $< $@

-include $(wildcard $(OUT)/*.d)

clean:
	$(RM) $(OUT)/*.o $(OUT)/*.d $(OUT)/*.elf $(OUT)/*.hex
