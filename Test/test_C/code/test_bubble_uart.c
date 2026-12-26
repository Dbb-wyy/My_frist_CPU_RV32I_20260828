#include <stdint.h>

#define UART_TXDATA_ADDR  ((uintptr_t)0x30000000u)
#define UART_STATUS_ADDR  ((uintptr_t)0x30000004u)

#define UART_STATUS_TXE   (1u << 0)
#define UART_STATUS_TC    (1u << 1)

#define MMIO32(addr) \
    (*(volatile uint32_t *)(uintptr_t)(addr))

#define N 9u

/* 发送一个字符 */
static void uart_putc(char ch)
{
    while ((MMIO32(UART_STATUS_ADDR) &
            UART_STATUS_TXE) == 0u) {
    }

    MMIO32(UART_TXDATA_ADDR) = (uint32_t)(uint8_t)ch;
}

/* 发送字符串 */
static void uart_puts(const char *s)
{
    while (*s != '\0') {
        uart_putc(*s);
        ++s;
    }
}

/* 输出数组。
 * 数据刻意限制在 0~9，避免引入十进制转换。
 */
static void print_array(const volatile uint8_t *a)
{
    uint32_t i;

    for (i = 0; i < N; ++i) {
        uart_putc((char)('0' + a[i]));

        if (i + 1u < N) {
            uart_putc(' ');
        }
    }

    uart_puts("\r\n");
}

/* 等待最后一个字符发送完成 */
static void uart_wait_complete(void)
{
    while ((MMIO32(UART_STATUS_ADDR) &
            UART_STATUS_TC) == 0u) {
    }
}

int main(void)
{
    /* volatile 让数组访问保留实际的内存读写 */
    volatile uint8_t a[N] = {
        8, 3, 6, 2, 9, 1, 5, 4, 7
    };

    uint32_t i, j;
    uint32_t sorted = 1u;

    uart_puts("\r\n=== RV32I Bubble Sort Demo ===\r\n");
    uart_puts("Before: ");
    print_array(a);

    /* 标准冒泡排序：比较相邻元素 */
    for (i = 0; i < N - 1u; ++i) {
        for (j = 0; j < N - 1u - i; ++j) {
            if (a[j] > a[j + 1u]) {
                uint8_t temp = a[j];

                a[j] = a[j + 1u];
                a[j + 1u] = temp;
            }
        }
    }

    uart_puts("After : ");
    print_array(a);

    /* 检查排序结果 */
    for (i = 0; i < N - 1u; ++i) {
        if (a[i] > a[i + 1u]) {
            sorted = 0u;
        }
    }

    if (sorted != 0u) {
        uart_puts("Check : PASS\r\n");
    } else {
        uart_puts("Check : FAIL\r\n");
    }

    uart_wait_complete();

    /* start.S 会将返回值保存到 x31，便于仿真检查 */
    return sorted ? 0x600D : 0x0BAD;
}