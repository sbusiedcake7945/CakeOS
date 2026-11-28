with System;
with System.Machine_Code; use System.Machine_Code;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;

package body Cake.Arch.IDT is

   function To_U64 is new Ada.Unchecked_Conversion (System.Address, U64);

   type Gate is record
      Off_Low  : U16;
      Selector : U16;
      Ist      : U8;
      Attr     : U8;
      Off_Mid  : U16;
      Off_High : U32;
      Zero     : U32;
   end record with Pack, Size => 128;

   type Gate_Array is array (U8 range 0 .. 255) of Gate;

   Table : Gate_Array := (others => (0, 0, 0, 0, 0, 0, 0))
     with Export => True, Convention => Assembler,
          External_Name => "cake_idt", Alignment => 16;

   type Stub_Array is array (U8 range 0 .. 47) of U64;

   Stubs : Stub_Array
     with Import => True, Convention => Assembler,
          External_Name => "cake_stub_table";

   type Desc is record
      Limit : U16;
      Base  : U64;
   end record with Pack, Size => 80;

   procedure Set_Gate (Num : U8; Handler : U64;
                       Sel : U16; Typ : U8; DPL : U8) is
      G : Gate;
   begin
      G.Off_Low  := U16 (Handler and 16#FFFF#);
      G.Selector := Sel;
      G.Ist      := 0;
      G.Attr     := Typ or U8 (DPL * 16#20#) or 16#80#;
      G.Off_Mid  := U16 (Shift_Right (Handler, 16) and 16#FFFF#);
      G.Off_High := U32 (Shift_Right (Handler, 32));
      G.Zero     := 0;
      Table (Num) := G;
   end Set_Gate;

   procedure Init is
      D : aliased Desc;
   begin
      for N in U8 range 0 .. 47 loop
         Set_Gate (N, Stubs (N), 16#08#, 16#0E#, 0);
      end loop;
      Set_Gate (3, Stubs (3), 16#08#, 16#0E#, 3);
      D.Limit := U16 (Table'Size / 8 - 1);
      D.Base  := To_U64 (Table'Address);
      Asm ("lidt (%0)",
           Inputs => System.Address'Asm_Input ("r", D'Address),
           Volatile => True, Clobber => "memory");
      Set_Gate (128, To_U64 (System'To_Address (16#FFFF_FFFF_8010_0000#)), 16#08#, 16#0F#, 3);
   end Init;
   procedure Stub_128
     with Import => True, Convention => Assembler,
          External_Name => "cake_stub_128";

   procedure Set_Syscall_Gate is
   begin
      Set_Gate (128, To_U64 (Stub_128'Address), 16#08#, 16#0F#, 3);
   end Set_Syscall_Gate;
end Cake.Arch.IDT;
