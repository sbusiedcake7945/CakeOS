.text
.code64
.globl cake_stub_0
cake_stub_0:
  pushq $0
  pushq $0
  jmp cake_stub_common
.globl cake_stub_1
cake_stub_1:
  pushq $0
  pushq $1
  jmp cake_stub_common
.globl cake_stub_2
cake_stub_2:
  pushq $0
  pushq $2
  jmp cake_stub_common
.globl cake_stub_3
cake_stub_3:
  pushq $0
  pushq $3
  jmp cake_stub_common
.globl cake_stub_4
cake_stub_4:
  pushq $0
  pushq $4
  jmp cake_stub_common
.globl cake_stub_5
cake_stub_5:
  pushq $0
  pushq $5
  jmp cake_stub_common
.globl cake_stub_6
cake_stub_6:
  pushq $0
  pushq $6
  jmp cake_stub_common
.globl cake_stub_7
cake_stub_7:
  pushq $0
  pushq $7
  jmp cake_stub_common
.globl cake_stub_8
cake_stub_8:
  pushq $8
  jmp cake_stub_common
.globl cake_stub_9
cake_stub_9:
  pushq $0
  pushq $9
  jmp cake_stub_common
.globl cake_stub_10
cake_stub_10:
  pushq $10
  jmp cake_stub_common
.globl cake_stub_11
cake_stub_11:
  pushq $11
  jmp cake_stub_common
.globl cake_stub_12
cake_stub_12:
  pushq $12
  jmp cake_stub_common
.globl cake_stub_13
cake_stub_13:
  pushq $13
  jmp cake_stub_common
.globl cake_stub_14
cake_stub_14:
  pushq $14
  jmp cake_stub_common
.globl cake_stub_15
cake_stub_15:
  pushq $0
  pushq $15
  jmp cake_stub_common
.globl cake_stub_16
cake_stub_16:
  pushq $0
  pushq $16
  jmp cake_stub_common
.globl cake_stub_17
cake_stub_17:
  pushq $17
  jmp cake_stub_common
.globl cake_stub_18
cake_stub_18:
  pushq $0
  pushq $18
  jmp cake_stub_common
.globl cake_stub_19
cake_stub_19:
  pushq $0
  pushq $19
  jmp cake_stub_common
.globl cake_stub_20
cake_stub_20:
  pushq $0
  pushq $20
  jmp cake_stub_common
.globl cake_stub_21
cake_stub_21:
  pushq $21
  jmp cake_stub_common
.globl cake_stub_22
cake_stub_22:
  pushq $0
  pushq $22
  jmp cake_stub_common
.globl cake_stub_23
cake_stub_23:
  pushq $0
  pushq $23
  jmp cake_stub_common
.globl cake_stub_24
cake_stub_24:
  pushq $0
  pushq $24
  jmp cake_stub_common
.globl cake_stub_25
cake_stub_25:
  pushq $0
  pushq $25
  jmp cake_stub_common
.globl cake_stub_26
cake_stub_26:
  pushq $0
  pushq $26
  jmp cake_stub_common
.globl cake_stub_27
cake_stub_27:
  pushq $0
  pushq $27
  jmp cake_stub_common
.globl cake_stub_28
cake_stub_28:
  pushq $0
  pushq $28
  jmp cake_stub_common
.globl cake_stub_29
cake_stub_29:
  pushq $29
  jmp cake_stub_common
.globl cake_stub_30
cake_stub_30:
  pushq $30
  jmp cake_stub_common
.globl cake_stub_31
cake_stub_31:
  pushq $0
  pushq $31
  jmp cake_stub_common
.globl cake_stub_32
cake_stub_32:
  pushq $0
  pushq $32
  jmp cake_stub_common
.globl cake_stub_33
cake_stub_33:
  pushq $0
  pushq $33
  jmp cake_stub_common
.globl cake_stub_34
cake_stub_34:
  pushq $0
  pushq $34
  jmp cake_stub_common
.globl cake_stub_35
cake_stub_35:
  pushq $0
  pushq $35
  jmp cake_stub_common
.globl cake_stub_36
cake_stub_36:
  pushq $0
  pushq $36
  jmp cake_stub_common
.globl cake_stub_37
cake_stub_37:
  pushq $0
  pushq $37
  jmp cake_stub_common
.globl cake_stub_38
cake_stub_38:
  pushq $0
  pushq $38
  jmp cake_stub_common
.globl cake_stub_39
cake_stub_39:
  pushq $0
  pushq $39
  jmp cake_stub_common
.globl cake_stub_40
cake_stub_40:
  pushq $0
  pushq $40
  jmp cake_stub_common
.globl cake_stub_41
cake_stub_41:
  pushq $0
  pushq $41
  jmp cake_stub_common
.globl cake_stub_42
cake_stub_42:
  pushq $0
  pushq $42
  jmp cake_stub_common
.globl cake_stub_43
cake_stub_43:
  pushq $0
  pushq $43
  jmp cake_stub_common
.globl cake_stub_44
cake_stub_44:
  pushq $0
  pushq $44
  jmp cake_stub_common
.globl cake_stub_45
cake_stub_45:
  pushq $0
  pushq $45
  jmp cake_stub_common
.globl cake_stub_46
cake_stub_46:
  pushq $0
  pushq $46
  jmp cake_stub_common
.globl cake_stub_47
cake_stub_47:
  pushq $0
  pushq $47
  jmp cake_stub_common
.globl cake_stub_128
cake_stub_128:
  pushq $0
  pushq $128
  jmp cake_stub_common
cake_stub_common:
  cld
  pushq %r15
  pushq %r14
  pushq %r13
  pushq %r12
  pushq %r11
  pushq %r10
  pushq %r9
  pushq %r8
  pushq %rdi
  pushq %rsi
  pushq %rbp
  pushq %rbx
  pushq %rdx
  pushq %rcx
  pushq %rax
  movq %rsp, %rdi
  call cake_interrupt_dispatch
  movq %rax, %rsp
  popq %rax
  popq %rcx
  popq %rdx
  popq %rbx
  popq %rbp
  popq %rsi
  popq %rdi
  popq %r8
  popq %r9
  popq %r10
  popq %r11
  popq %r12
  popq %r13
  popq %r14
  popq %r15
  addq $16, %rsp
  iretq
.section .rodata
.align 8
.globl cake_stub_table
cake_stub_table:
  .quad cake_stub_0
  .quad cake_stub_1
  .quad cake_stub_2
  .quad cake_stub_3
  .quad cake_stub_4
  .quad cake_stub_5
  .quad cake_stub_6
  .quad cake_stub_7
  .quad cake_stub_8
  .quad cake_stub_9
  .quad cake_stub_10
  .quad cake_stub_11
  .quad cake_stub_12
  .quad cake_stub_13
  .quad cake_stub_14
  .quad cake_stub_15
  .quad cake_stub_16
  .quad cake_stub_17
  .quad cake_stub_18
  .quad cake_stub_19
  .quad cake_stub_20
  .quad cake_stub_21
  .quad cake_stub_22
  .quad cake_stub_23
  .quad cake_stub_24
  .quad cake_stub_25
  .quad cake_stub_26
  .quad cake_stub_27
  .quad cake_stub_28
  .quad cake_stub_29
  .quad cake_stub_30
  .quad cake_stub_31
  .quad cake_stub_32
  .quad cake_stub_33
  .quad cake_stub_34
  .quad cake_stub_35
  .quad cake_stub_36
  .quad cake_stub_37
  .quad cake_stub_38
  .quad cake_stub_39
  .quad cake_stub_40
  .quad cake_stub_41
  .quad cake_stub_42
  .quad cake_stub_43
  .quad cake_stub_44
  .quad cake_stub_45
  .quad cake_stub_46
  .quad cake_stub_47
