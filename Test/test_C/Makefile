OUT := ../../build/c
vpath %.c code
PROGRAMS := $(basename $(notdir $(wildcard code/test_*.c)))
START := $(OUT)/start.o
LDLIBS := -lgcc
include ../firmware.mk
