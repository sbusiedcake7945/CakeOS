ENTRY(_start)
SECTIONS
{
  . = 0x8000000000;
  .image : { *(.text*) *(.rodata*) *(.data*) *(.bss*) *(COMMON) }
  /DISCARD/ : { *(.comment) *(.eh_frame*) *(.note*) *(.interp) *(.dynamic) }
}
