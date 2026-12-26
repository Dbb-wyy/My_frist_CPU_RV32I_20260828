#include <stdint.h>

#define UART_TXDATA (*(volatile uint32_t *)0x30000000u)
#define UART_STATUS (*(volatile uint32_t *)0x30000004u)
#define UART_RXDATA (*(volatile uint32_t *)0x30000008u)
#define TXE (1u << 0)
#define TC (1u << 1)
#define RXNE (1u << 2)
#define RX_ERRORS ((1u << 3) | (1u << 4))

/* 仿真从 RX 引脚送入两帧，软件从 MMIO 取出并原样回送。 */
int main(void)
{
    static const uint8_t expected[] = {0x96, 0x21};

    if (UART_RXDATA != 0 || (UART_STATUS & (RXNE | RX_ERRORS)) != 0)
        return 1;

    for (unsigned i = 0; i < sizeof expected; ++i) {
        while (!(UART_STATUS & RXNE)) {
        }

        /* ALU 产生 RXDATA 地址，但只有真实的 load 才能取走字节。 */
        uintptr_t address;
        __asm__ volatile ("addi %0, %1, 8" : "=r"(address) : "r"(0x30000000u));
        if (!(UART_STATUS & RXNE))
            return 2;

        uint32_t byte = *(volatile uint32_t *)address;
        if (byte != expected[i] || UART_RXDATA != 0 || (UART_STATUS & (RXNE | RX_ERRORS)))
            return 3;

        while (!(UART_STATUS & TXE)) {
        }
        UART_TXDATA = byte;
    }

    while (!(UART_STATUS & TC)) {
    }
    return 0x600D;
}
