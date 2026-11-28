.text
.globl _start
_start:
  xorq %rbp, %rbp
  call main
  movl %eax, %edi
  movl $60, %eax
  int $0x80
1: jmp 1b
