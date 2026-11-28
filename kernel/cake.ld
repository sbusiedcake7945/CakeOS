ENTRY(cake_entry)
KERNEL_VMA = 0xFFFFFFFF80000000;
SECTIONS {
  . = 0x100000;
  .boot ALIGN(4K) : { KEEP(*(.mb2)) *(.boot) *(.boot.*) }
  . += KERNEL_VMA;
  .text ALIGN(4K) : AT(ADDR(.text) - KERNEL_VMA) { *(.text .text.*) }
  .rodata ALIGN(4K) : AT(ADDR(.rodata) - KERNEL_VMA) { *(.rodata .rodata.*) }
  .data ALIGN(4K) : AT(ADDR(.data) - KERNEL_VMA) { *(.data .data.*) }
  .bss ALIGN(4K) : AT(ADDR(.bss) - KERNEL_VMA) {
    cake_bss_start = .; *(.bss .bss.*) *(COMMON) cake_bss_end = .; }
  cake_kernel_end = .;
  /DISCARD/ : { *(.comment) *(.eh_frame*) *(.note*) }
}
