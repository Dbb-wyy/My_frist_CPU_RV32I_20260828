.section .text
.globl _start

_start:
    lui  t0, 0x10000
    li   t1, 0x11223344
    sw   t1, 0(t0)
    li   t1, -128
    sb   t1, 1(t0)
    li   t1, 0x80ff
    sh   t1, 2(t0)

    lw   t2, 0(t0)
    li   t3, 0x80ff8044
    bne  t2, t3, fail
    lb   t2, 1(t0)
    li   t3, -128
    bne  t2, t3, fail
    lbu  t2, 3(t0)
    li   t3, 128
    bne  t2, t3, fail
    lh   t2, 0(t0)
    li   t3, -32700
    bne  t2, t3, fail
    lh   t2, 2(t0)
    li   t3, -32513
    bne  t2, t3, fail
    lhu  t2, 2(t0)
    li   t3, 0x80ff
    bne  t2, t3, fail
    li   x31, 0x600d
    j    done
fail:
    li   x31, 0xbad
done:
    j    done
