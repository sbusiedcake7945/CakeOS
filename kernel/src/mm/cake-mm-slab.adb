with System;
with System.Storage_Elements;
use System.Storage_Elements;
with Cake.MM.Physical;
with Cake.Arch.CPU;
with System.Storage_Elements;
use System.Storage_Elements;

package body Cake.MM.Slab is

   Classes : constant array (0 .. 9) of Natural :=
     (16, 32, 64, 96, 128, 192, 256, 512, 1024, 2048);

   Header_Size : constant := 64;
   Big_Class   : constant := 255;

   type Slab_Header is record
      Class      : U8;
      Pad        : U8;
      Free_Count : U16;
      Next_Free  : U16;
      Capacity   : U16;
      Next_Slab  : U32;
      Prev_Slab  : U32;
      Frame      : U32;
   end record with Pack, Size => 160;

   type Header_Access is access all Slab_Header;
   for Header_Access'Storage_Size use 0;
   function As_Header is new Ada.Unchecked_Conversion (System.Address, Header_Access);

   type Slot_Array is array (U16 range <>) of U16;
   type U16_Access is access all U16;
   for U16_Access'Storage_Size use 0;
   function As_U16 is new Ada.Unchecked_Conversion (System.Address, U16_Access);

   Heads : array (0 .. 9) of U32 := (others => Physical.No_Frame);
   Used_Bytes : U64 := 0;

   function H (F : U32) return Header_Access is
     (As_Header (Physical.To_Virt (F)));

   function Slot_Addr (F : U32; C : Natural; I : U16) return System.Address is
   begin
      return System'To_Address
        (Direct_Map + Physical.To_Phys (F) + U64 (Header_Size) +
         U64 (I) * U64 (Classes (C)));
   end Slot_Addr;

   procedure Carve (C : Natural) is
      F : constant U32 := Physical.Alloc_One;
      S : Header_Access;
      Cap : U16;
   begin
      if F = Physical.No_Frame then
         return;
      end if;
      S := H (F);
      Cap := U16 ((Page_Size - Header_Size) / Classes (C));
      S.Class := U8 (C);
      S.Free_Count := Cap;
      S.Capacity := Cap;
      S.Next_Free := 0;
      S.Frame := F;
      S.Prev_Slab := Physical.No_Frame;
      S.Next_Slab := Heads (C);
      if Heads (C) /= Physical.No_Frame then
         H (Heads (C)).Prev_Slab := F;
      end if;
      Heads (C) := F;
      for I in U16 range 0 .. Cap - 1 loop
         As_U16 (Slot_Addr (F, C, I)).all := I + 1;
      end loop;
   end Carve;

   procedure Init is
   begin
      Heads := (others => Physical.No_Frame);
      Used_Bytes := 0;
   end Init;

   function Allocate (Size : Natural) return System.Address is
      C : Integer := -1;
      F : U32;
      S : Header_Access;
      I : U16;
   begin
      if Size = 0 then
         return System.Null_Address;
      end if;
      for K in Classes'Range loop
         if Size <= Classes (K) then
            C := K;
            exit;
         end if;
      end loop;
      if C < 0 then
         declare
            Need : constant Natural := (Size + Page_Size - 1) / Page_Size;
            Ord  : Natural := 0;
         begin
            while Shift_Left (U64 (1), Ord) < U64 (Need) loop
               Ord := Ord + 1;
            end loop;
            F := Physical.Alloc (Ord);
            if F = Physical.No_Frame then
               return System.Null_Address;
            end if;
            H (F).Class := Big_Class;
            H (F).Capacity := U16 (Ord);
            Used_Bytes := Used_Bytes + Shift_Left (U64 (1), Ord) * Page_Size;
            return Physical.To_Virt (F);
         end;
      end if;
      if Heads (C) = Physical.No_Frame then
         Carve (C);
         if Heads (C) = Physical.No_Frame then
            return System.Null_Address;
         end if;
      end if;
      F := Heads (C);
      S := H (F);
      I := S.Next_Free;
      S.Next_Free := As_U16 (Slot_Addr (F, C, I)).all;
      S.Free_Count := S.Free_Count - 1;
      if S.Free_Count = 0 then
         Heads (C) := S.Next_Slab;
         if Heads (C) /= Physical.No_Frame then
            H (Heads (C)).Prev_Slab := Physical.No_Frame;
         end if;
      end if;
      Used_Bytes := Used_Bytes + U64 (Classes (C));
      return Slot_Addr (F, C, I);
   end Allocate;

   function Allocate_Zeroed (Size : Natural) return System.Address is
      P : constant System.Address := Allocate (Size);
      type Buf is array (Natural range <>) of U8 with Pack;
      type Buf_A is access all Buf;
      for Buf_A'Storage_Size use 0;
      function As_Buf is new Ada.Unchecked_Conversion (System.Address, Buf_A);
   begin
      if P /= System.Null_Address then
         declare
            B : constant Buf_A := As_Buf (P);
         begin
            for I in 0 .. Size - 1 loop
               B (I) := 0;
            end loop;
         end;
      end if;
      return P;
   end Allocate_Zeroed;

   procedure Release (P : System.Address) is
      A : constant U64 := U64 (System.Storage_Elements.To_Integer (P));
      Base : constant U64 := A and not U64 (Page_Size - 1);
      F : constant U32 := Physical.Frame_Of (Base - Direct_Map);
      S : constant Header_Access := H (F);
      C : constant Natural := Natural (S.Class);
      I : U16;
   begin
      if P = System.Null_Address then
         return;
      end if;
      if C = Big_Class then
         Used_Bytes := Used_Bytes - Shift_Left (U64 (1), Natural (S.Capacity)) * Page_Size;
         Physical.Free (F, Natural (S.Capacity));
         return;
      end if;
      I := U16 ((A - Base - U64 (Header_Size)) / U64 (Classes (C)));
      As_U16 (Slot_Addr (F, C, I)).all := S.Next_Free;
      S.Next_Free := I;
      if S.Free_Count = 0 then
         S.Next_Slab := Heads (C);
         S.Prev_Slab := Physical.No_Frame;
         if Heads (C) /= Physical.No_Frame then
            H (Heads (C)).Prev_Slab := F;
         end if;
         Heads (C) := F;
      end if;
      S.Free_Count := S.Free_Count + 1;
      Used_Bytes := Used_Bytes - U64 (Classes (C));
   end Release;

   function In_Use return U64 is (Used_Bytes);
end Cake.MM.Slab;
