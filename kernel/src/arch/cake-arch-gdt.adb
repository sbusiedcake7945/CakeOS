with System;
with System.Machine_Code; use System.Machine_Code;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;

package body Cake.Arch.GDT is

   function To_U64 is new Ada.Unchecked_Conversion (System.Address, U64);

   type Tss_Type is record
      Reserved0 : U32;
      Rsp0      : U64;
      Rsp1      : U64;
      Rsp2      : U64;
      Reserved1 : U64;
      Ist1, Ist2, Ist3, Ist4 : U64;
      Ist5, Ist6, Ist7 : U64;
      Reserved2 : U64;
      Reserved3 : U16;
      Iomap     : U16;
   end record with Pack, Size => 832;

   type Gdt_Array is array (0 .. 6) of U64;

   Gdt : Gdt_Array := (others => 0)
     with Export => True, Convention => Assembler,
          External_Name => "cake_gdt64", Alignment => 16;

   Tss : aliased Tss_Type
     with Export => True, Convention => Assembler,
          External_Name => "cake_tss", Alignment => 16;

   type Desc is record
      Limit : U16;
      Base  : U64;
   end record with Pack, Size => 80;

   procedure Init (Kernel_Stack_Top : U64) is
      D    : aliased Desc;
      Base : U64;
      Lim  : constant U64 := 103;
   begin
      Tss.Reserved0 := 0;
      Tss.Rsp0 := Kernel_Stack_Top;
      Tss.Rsp1 := 0;
      Tss.Rsp2 := 0;
      Tss.Reserved1 := 0;
      Tss.Ist1 := 0;
      Tss.Ist2 := 0;
      Tss.Ist3 := 0;
      Tss.Ist4 := 0;
      Tss.Ist5 := 0;
      Tss.Ist6 := 0;
      Tss.Ist7 := 0;
      Tss.Reserved2 := 0;
      Tss.Reserved3 := 0;
      Tss.Iomap := 104;

      Base := To_U64 (Tss'Address) - 16#FFFF_FFFF_8000_0000#;

      Gdt (0) := 0;
      Gdt (1) := 16#0020_9A00_0000_0000#;
      Gdt (2) := 16#0000_9200_0000_0000#;
      Gdt (3) := 16#0020_FA00_0000_0000#;
      Gdt (4) := 16#0000_F200_0000_0000#;

      Gdt (5) := (Lim and 16#FFFF#)
        or Shift_Left (Base and 16#FF_FFFF#, 16)
        or Shift_Left (U64 (16#89#), 40)
        or Shift_Left (Base and 16#FF00_0000#, 32);
      Gdt (6) := Shift_Right (Base, 32);

      D.Limit := U16 (Gdt'Size / 8 - 1);
      D.Base := To_U64 (Gdt'Address);

      Asm ("lgdt (%0)",
           Inputs => System.Address'Asm_Input ("r", D'Address),
           Volatile => True, Clobber => "memory");

      Asm ("pushq $0x08" & ASCII.LF &
           "leaq 1f(%%rip), %%rax" & ASCII.LF &
           "pushq %%rax" & ASCII.LF &
           "lretq" & ASCII.LF &
           "1:" & ASCII.LF &
           "movw $0x10, %%ax" & ASCII.LF &
           "movw %%ax, %%ds" & ASCII.LF &
           "movw %%ax, %%es" & ASCII.LF &
           "movw %%ax, %%ss" & ASCII.LF,
           Volatile => True, Clobber => "rax,memory");

      Asm ("movw $0x28, %%ax" & ASCII.LF & "ltr %%ax",
           Volatile => True, Clobber => "rax");
   end Init;
   procedure Set_Kernel_Stack (Top : U64) is
   begin
      Tss.Rsp0 := Top;
   end Set_Kernel_Stack;
end Cake.Arch.GDT;
