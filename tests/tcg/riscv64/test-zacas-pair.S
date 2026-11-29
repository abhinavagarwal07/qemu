/*
 * Check that paired Zacas operands follow address order in either byte order.
 * In particular, swapping unequal comparison halves must not turn a failed
 * comparison into a successful store.
 *
 * SPDX-License-Identifier: GPL-2.0-or-later
 */

#if __riscv_xlen == 32
#define LOAD lw
#define STORE sw
#define REGSIZE 4
#define PAIR_WIDTH 3
#define SCALAR_WIDTH 2
#define OLD0 0x01234567
#define OLD1 0x89abcdef
#define NEW0 0x11223344
#define NEW1 0xaabbccdd
#else
#define LOAD ld
#define STORE sd
#define REGSIZE 8
#define PAIR_WIDTH 4
#define SCALAR_WIDTH 3
#define OLD0 0x0123456789abcdef
#define OLD1 0xfedcba9876543210
#define NEW0 0x1111222233334444
#define NEW1 0xaaaabbbbccccdddd
#endif

    .option norelax
    .option norvc

    /* Use .insn so the test does not require Zacas assembler mnemonics. */
    .macro cas_pair rd, rs2, rs1
    .insn r 0x2f, PAIR_WIDTH, 0x14, \rd, \rs1, \rs2
    .endm

    .macro check_pair reg0, reg1
    LOAD t0, 0(s0)
    LOAD t1, REGSIZE(s0)
    bne t0, \reg0, fail
    bne t1, \reg1, fail
    .endm

    .text
    .global _start
_start:
    lla t0, trap
    csrw mtvec, t0
    lla s0, buf
    li s1, OLD0
    li s2, OLD1
    li s3, NEW0
    li s4, NEW1
    STORE s1, 0(s0)
    STORE s2, REGSIZE(s0)

    /* Verify the selected endian mode and the independently addressed byte. */
    li s5, 2
#if __riscv_xlen == 32
    csrr t0, mstatush
    srli t0, t0, 5
#else
    csrr t0, mstatus
    srli t0, t0, 37
#endif
    andi t0, t0, 1
#ifdef TEST_BIG_ENDIAN
    li t1, 1
#else
    li t1, 0
#endif
    bne t0, t1, fail
    lbu t0, 0(s0)
#ifdef TEST_BIG_ENDIAN
    li t1, 0x01
#elif __riscv_xlen == 32
    li t1, 0x67
#else
    li t1, 0xef
#endif
    bne t0, t1, fail

    /* A scalar CAS must use the ordinary scalar load/store byte order. */
    li s5, 3
    mv a0, s1
    mv a2, s3
    .insn r 0x2f, SCALAR_WIDTH, 0x14, a0, s0, a2
    bne a0, s1, fail
    check_pair s3, s2
    STORE s1, 0(s0)

    /* Reversed, unequal comparison halves must leave memory unchanged. */
    li s5, 4
    mv a0, s2
    mv a1, s1
    mv a2, s3
    mv a3, s4
    cas_pair a0, a2, s0
    check_pair s1, s2
    bne a0, s1, fail
    bne a1, s2, fail

    /* Matching halves must replace and return words in address order. */
    li s5, 5
    mv a0, s1
    mv a1, s2
    cas_pair a0, a2, s0
    check_pair s3, s4
    bne a0, s1, fail
    bne a1, s2, fail

    /* A source pair starting at x0 reads zero in both halves, not x1. */
    li s5, 6
    li ra, 0x1357
    mv a0, s3
    mv a1, s4
    cas_pair a0, zero, s0
    check_pair zero, zero
    bne a0, s3, fail
    bne a1, s4, fail

    /* A destination pair starting at x0 compares zero and preserves x1. */
    li s5, 7
    cas_pair zero, a2, s0
    check_pair s3, s4
    li t0, 0x1357
    bne ra, t0, fail

    li a0, 0
    j _exit
trap:
    li s5, 1
fail:
    mv a0, s5
_exit:
    /* The virt test finisher is little-endian in either CPU byte order. */
    li t0, 0x100000
    beqz a0, pass
#ifdef TEST_BIG_ENDIAN
    slli t1, a0, 8
    li t2, 0x33330000
#else
    slli t1, a0, 16
    li t2, 0x3333
#endif
    or t1, t1, t2
    sw t1, 0(t0)
    j .
pass:
#ifdef TEST_BIG_ENDIAN
    li t1, 0x55550000
#else
    li t1, 0x5555
#endif
    sw t1, 0(t0)
    j .

    .data
    .balign 16
buf:
    .space 16
