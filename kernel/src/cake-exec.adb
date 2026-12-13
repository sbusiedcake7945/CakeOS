with System;
with System.Machine_Code; use System.Machine_Code;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;
with Cake.MM.Physical;
with Cake.Arch.MMU;
with Cake.Debug;

package body Cake.Exec is
   package Physical renames Cake.MM.Physical;
   package MMU renames Cake.Arch.MMU;

   LF : constant Character := ASCII.LF;

   type Hdr is record
      Magic      : Cake.U64;
      Entry_Off  : Cake.U64;
      Image_Size : Cake.U64;
      Bss_Size   : Cake.U64;
      Stack_Size : Cake.U64;
      Flags      : Cake.U64;
      Image_Off  : Cake.U64;
      Reserved   : Cake.U64;
   end record with Pack, Size => 512;

   Parent_Valid : Boolean := False;
   Parent_Cr3   : Cake.U64;
   Parent_Frame : Cake.Arch.Exceptions.Frame;

   procedure Push_Parent (Cr3 : Cake.U64; F : Cake.Arch.Exceptions.Frame) is
   begin
      Parent_Cr3 := Cr3;
      Parent_Frame := F;
      Parent_Valid := True;
   end Push_Parent;

   function Pop_Parent (F : out Cake.Arch.Exceptions.Frame) return Boolean is
   begin
      if not Parent_Valid then
         return False;
      end if;
      F := Parent_Frame;
      MMU.Activate (Parent_Cr3);
      Parent_Valid := False;
      return True;
   end Pop_Parent;

   type Hdr_A is access all Hdr;
   for Hdr_A'Storage_Size use 0;
   function As_Hdr is new Ada.Unchecked_Conversion (System.Address, Hdr_A);

   type Buf is array (Cake.U64 range 0 .. Cake.U64'Last) of Cake.U8 with Pack;
   type Buf_A is access all Buf;
   for Buf_A'Storage_Size use 0;
   function As_Buf is new Ada.Unchecked_Conversion (System.Address, Buf_A);

   function Map_Run (Root, Va, Bytes : Cake.U64) return Boolean is
      Pages : constant Cake.U64 := (Bytes + Cake.Page_Size - 1) / Cake.Page_Size;
      F     : Cake.U32;
   begin
      for I in Cake.U64 range 0 .. Pages - 1 loop
         F := Physical.Alloc_One;
         if F = Physical.No_Frame then
            return False;
         end if;
         MMU.Map (Root, Va + I * Cake.Page_Size,
                  Physical.To_Phys (F), MMU.User_RWX);
      end loop;
      return True;
   end Map_Run;

   function Load (Blob : System.Address; Len : Cake.U64) return Image is
      H     : constant Hdr_A := As_Hdr (Blob);
      Src   : constant Buf_A := As_Buf (Blob);
      Total : Cake.U64;
      Arena : Cake.U64;
      Root  : Cake.U64;
      Bad   : constant Image := (Ok => False, Entry_Point => 0, Sp => 0, Root => 0);
      Bss_Area : constant Cake.U64 := 16 * Cake.Page_Size;
   begin
      if Len < 64 or else H.Magic /= 16#3130_4558_454B_4143# then
         Debug.Line ("exec: magic error");
         return Bad;
      end if;
      if H.Image_Off + H.Image_Size > Len then
         Debug.Line ("exec: image overflow");
         return Bad;
      end if;

      Root := MMU.New_Space;
      Total := H.Image_Size + H.Bss_Size;
      Arena := (Total + Cake.Page_Size - 1) and not (Cake.Page_Size - 1);

      if not Map_Run (Root, Base, Total) then
         return Bad;
      end if;

      for I in Cake.U64 range 0 .. H.Image_Size - 1 loop
         declare
            P : constant Cake.U64 := MMU.Translate (Root, Base + I);
            D : constant Buf_A := As_Buf (System'To_Address (Cake.Direct_Map + P));
         begin
            D (0) := Src (H.Image_Off + I);
         end;
      end loop;

      for I in Cake.U64 range H.Image_Size .. Arena - 1 loop
         declare
            P : constant Cake.U64 := MMU.Translate (Root, Base + I);
            D : constant Buf_A := As_Buf (System'To_Address (Cake.Direct_Map + P));
         begin
            D (0) := 0;
         end;
      end loop;

      if not Map_Run (Root, Base + Arena, Bss_Area) then
         return Bad;
      end if;

      for I in Cake.U64 range 0 .. Bss_Area - 1 loop
         declare
            P : constant Cake.U64 := MMU.Translate (Root, Base + Arena + I);
            D : constant Buf_A := As_Buf (System'To_Address (Cake.Direct_Map + P));
         begin
            D (0) := 0;
         end;
      end loop;

      if not Map_Run (Root, Stack_Top - H.Stack_Size, H.Stack_Size) then
         return Bad;
      end if;

      return (Ok => True, Entry_Point => Base + H.Entry_Off, Sp => Stack_Top, Root => Root);
   end Load;

   procedure Enter (Img : Image; Argc : Cake.U64 := 0; Argv : Cake.U64 := 0) is
   begin
      Asm ("movq %0, %%cr3" & LF &
           "movl $0x23, %%eax" & LF &
           "movw %%ax, %%ds" & LF &
           "movw %%ax, %%es" & LF &
           "xorw %%ax, %%ax" & LF &
           "movw %%ax, %%fs" & LF &
           "movw %%ax, %%gs" & LF &
           "movq %3, %%rdi" & LF &
           "movq %4, %%rsi" & LF &
           "pushq $0x23" & LF &
           "pushq %1" & LF &
           "pushq $0x202" & LF &
           "pushq $0x1B" & LF &
           "pushq %2" & LF &
           "iretq",
           Inputs => (Cake.U64'Asm_Input ("r", Img.Root),
                      Cake.U64'Asm_Input ("r", Img.Sp),
                      Cake.U64'Asm_Input ("r", Img.Entry_Point),
                      Cake.U64'Asm_Input ("r", Argc),
                      Cake.U64'Asm_Input ("r", Argv)),
           Volatile => True, Clobber => "rax,rdi,rsi,memory");
   end Enter;
end Cake.Exec;
