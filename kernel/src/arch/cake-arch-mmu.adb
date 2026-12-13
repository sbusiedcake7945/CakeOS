with System;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;
with Cake.MM.Physical;
with Cake.Arch.CPU;

package body Cake.Arch.MMU is
   package Physical renames Cake.MM.Physical;
   package CPU renames Cake.Arch.CPU;

   function To_Addr is new Ada.Unchecked_Conversion (Cake.U64, System.Address);

   type Table is array (Cake.U64 range 0 .. 511) of Cake.U64;
   type Table_A is access all Table;
   for Table_A'Storage_Size use 0;
   function As_Table is new Ada.Unchecked_Conversion (System.Address, Table_A);

   Kernel_Root : Cake.U64 := 0;

   function T (Phys : Cake.U64) return Table_A is
     (As_Table (To_Addr (Cake.Direct_Map + (Phys and 16#0000_FFFF_FFFF_F000#))));

   function Idx (V : Cake.U64; Level : Natural) return Cake.U64 is
     (Shift_Right (V, 12 + 9 * Level) and 511);

   function Descend (Root : Cake.U64; V : Cake.U64; Level : Natural; Create : Boolean) return Cake.U64 is
      P : Cake.U64 := Root;
      E : Cake.U64;
      F : Cake.U32;
   begin
      for L in reverse 1 .. Level loop
         E := T (P) (Idx (V, L));
         if (E and F_Present) = 0 then
            if not Create then
               return 0;
            end if;
            F := Physical.Alloc_One;
            if F = Physical.No_Frame then
               return 0;
            end if;
            declare
               NT : constant Table_A := T (Physical.To_Phys (F));
            begin
               for I in Cake.U64 range 0 .. 511 loop
                  NT (I) := 0;
               end loop;
            end;
            T (P) (Idx (V, L)) := Physical.To_Phys (F) or F_Present or F_Write or F_User;
            E := T (P) (Idx (V, L));
         end if;
         P := E and 16#0000_FFFF_FFFF_F000#;
      end loop;
      return P;
   end Descend;

   procedure Map (Root : Cake.U64; V : Cake.U64; P : Cake.U64; Flags : Cake.U64) is
      PT : constant Cake.U64 := Descend (Root, V, 3, True);
   begin
      if PT = 0 then
         CPU.Panic ("mmu: page table not found");
      end if;
      T (PT) (Idx (V, 0)) := (P and 16#0000_FFFF_FFFF_F000#) or Flags;
      CPU.Invlpg (V);
   end Map;

   procedure Unmap (Root : Cake.U64; V : Cake.U64) is
      PT : constant Cake.U64 := Descend (Root, V, 3, False);
   begin
      if PT /= 0 then
         T (PT) (Idx (V, 0)) := 0;
         CPU.Invlpg (V);
      end if;
   end Unmap;

   function Translate (Root : Cake.U64; V : Cake.U64) return Cake.U64 is
      PT : constant Cake.U64 := Descend (Root, V, 3, False);
   begin
      if PT = 0 then
         return 0;
      end if;
      declare
         E : constant Cake.U64 := T (PT) (Idx (V, 0));
      begin
         if (E and F_Present) = 0 then
            return 0;
         end if;
         return (E and 16#0000_FFFF_FFFF_F000#) or (V and 4095);
      end;
   end Translate;

   function New_Space return Cake.U64 is
      F : constant Cake.U32 := Physical.Alloc_One;
      R : Table_A;
   begin
      if F = Physical.No_Frame then
         return 0;
      end if;
      R := T (Physical.To_Phys (F));
      for I in Cake.U64 range 0 .. 511 loop
         R (I) := 0;
      end loop;
      R (0)   := T (Kernel_Root) (0);
      R (256) := T (Kernel_Root) (256);
      R (511) := T (Kernel_Root) (511);
      return Physical.To_Phys (F);
   end New_Space;

   procedure Activate (Root : Cake.U64) is
   begin
      CPU.Set_Cr3 (Root);
   end Activate;

   function User_Range_Ok (Base : Cake.U64; N : Natural) return Boolean is
   begin
      return Base <= Cake.User_Top and then Cake.U64 (N) <= Cake.User_Top - Base;
   end User_Range_Ok;

   function Copy_From_User (Dst : System.Address; Src : Cake.U64; N : Natural) return Boolean is
      type Buf is array (Natural range 0 .. Natural'Last) of Cake.U8 with Pack;
      type Buf_A is access all Buf;
      for Buf_A'Storage_Size use 0;
      function As_Buf is new Ada.Unchecked_Conversion (System.Address, Buf_A);
      D : constant Buf_A := As_Buf (Dst);
      Off : Natural := 0;
      P : Cake.U64;
   begin
      if not User_Range_Ok (Src, N) then
         return False;
      end if;
      CPU.Lfence;
      while Off < N loop
         P := Translate (CPU.Get_Cr3, Src + Cake.U64 (Off));
         if P = 0 then
            return False;
         end if;
         declare
            S : constant Buf_A := As_Buf (To_Addr (Cake.Direct_Map + P));
            Chunk : constant Natural :=
              Natural'Min (N - Off, Cake.Page_Size - Natural (P and 4095));
         begin
            for I in 0 .. Chunk - 1 loop
               D (Off + I) := S (I);
            end loop;
            Off := Off + Chunk;
         end;
      end loop;
      return True;
   end Copy_From_User;

   function Copy_To_User (Dst : Cake.U64; Src : System.Address; N : Natural) return Boolean is
      type Buf is array (Natural range 0 .. Natural'Last) of Cake.U8 with Pack;
      type Buf_A is access all Buf;
      for Buf_A'Storage_Size use 0;
      function As_Buf is new Ada.Unchecked_Conversion (System.Address, Buf_A);
      S : constant Buf_A := As_Buf (Src);
      Off : Natural := 0;
      P : Cake.U64;
   begin
      if not User_Range_Ok (Dst, N) then
         return False;
      end if;
      CPU.Lfence;
      while Off < N loop
         P := Translate (CPU.Get_Cr3, Dst + Cake.U64 (Off));
         if P = 0 then
            return False;
         end if;
         declare
            D : constant Buf_A := As_Buf (To_Addr (Cake.Direct_Map + P));
            Chunk : constant Natural :=
              Natural'Min (N - Off, Cake.Page_Size - Natural (P and 4095));
         begin
            for I in 0 .. Chunk - 1 loop
               D (I) := S (Off + I);
            end loop;
            Off := Off + Chunk;
         end;
      end loop;
      return True;
   end Copy_To_User;

   procedure Init (Total_Ram : Cake.U64) is
      FR, FA, FB, FD : Cake.U32;
      N : Cake.U64;
      Root, PA, PB, PD : Table_A;
   begin
      FR := Physical.Alloc_One;
      FA := Physical.Alloc_One;
      FB := Physical.Alloc_One;
      FD := Physical.Alloc_One;
      if FR = Physical.No_Frame or FA = Physical.No_Frame
        or FB = Physical.No_Frame or FD = Physical.No_Frame
      then
         CPU.Panic ("mmu: root table not found");
      end if;

      Root := T (Physical.To_Phys (FR));
      PA   := T (Physical.To_Phys (FA));
      PB   := T (Physical.To_Phys (FB));
      PD   := T (Physical.To_Phys (FD));

      for I in Cake.U64 range 0 .. 511 loop
         Root (I) := 0;
         PA (I) := 0;
         PB (I) := 0;
         PD (I) := 0;
      end loop;

      N := (Total_Ram + Cake.Huge_Size - 1) / Cake.Huge_Size;
      if N = 0 then
         CPU.Panic ("mmu: ram not found");
      end if;
      if N > 512 then
         N := 512;
      end if;
      for I in Cake.U64 range 0 .. N - 1 loop
         PD (I) := (I * Cake.Huge_Size) or F_Present or F_Write or F_Huge or F_Global;
      end loop;

      PA (0)   := Physical.To_Phys (FD) or F_Present or F_Write or F_User;
      PB (510) := Physical.To_Phys (FD) or F_Present or F_Write;

      Root (0)   := Physical.To_Phys (FA) or F_Present or F_Write or F_User;
      Root (256) := Physical.To_Phys (FA) or F_Present or F_Write;
      Root (511) := Physical.To_Phys (FB) or F_Present or F_Write;

      Kernel_Root := Physical.To_Phys (FR);
      Activate (Kernel_Root);
   end Init;

   procedure Destroy_Space (Root : Cake.U64) is
   begin
      Physical.Free_One (Physical.Frame_Of (Root));
   end Destroy_Space;
   function Kernel_Root_Phys return Cake.U64 is (Kernel_Root);
end Cake.Arch.MMU;
