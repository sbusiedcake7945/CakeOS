with Ada.Text_IO; use Ada.Text_IO;

procedure Genld is
   F : File_Type;
   VMA : constant String := "0xFFFFFFFF80000000";
begin
   Create (F, Out_File, "cake.ld");
   Put_Line (F, "ENTRY(cake_entry)");
   Put_Line (F, "KERNEL_VMA = " & VMA & ";");
   Put_Line (F, "SECTIONS {");
   Put_Line (F, "  . = 0x100000;");
   Put_Line (F, "  .boot ALIGN(4K) : { KEEP(*(.mb2)) *(.boot) *(.boot.*) }");
   Put_Line (F, "  . += KERNEL_VMA;");
   Put_Line (F, "  .text ALIGN(4K) : AT(ADDR(.text) - KERNEL_VMA) { *(.text .text.*) }");
   Put_Line (F, "  .rodata ALIGN(4K) : AT(ADDR(.rodata) - KERNEL_VMA) { *(.rodata .rodata.*) }");
   Put_Line (F, "  .data ALIGN(4K) : AT(ADDR(.data) - KERNEL_VMA) { *(.data .data.*) }");
   Put_Line (F, "  .bss ALIGN(4K) : AT(ADDR(.bss) - KERNEL_VMA) {");
   Put_Line (F, "    cake_bss_start = .; *(.bss .bss.*) *(COMMON) cake_bss_end = .; }");
   Put_Line (F, "  cake_kernel_end = .;");
   Put_Line (F, "  /DISCARD/ : { *(.comment) *(.eh_frame*) *(.note*) }");
   Put_Line (F, "}");
   Close (F);
end Genld;
