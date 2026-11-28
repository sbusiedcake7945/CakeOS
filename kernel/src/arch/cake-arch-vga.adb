with System;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;
with Cake.Arch.CPU;

package body Cake.Arch.VGA is
   package CPU renames Cake.Arch.CPU;

   type U16_A is access all Cake.U16;
   for U16_A'Storage_Size use 0;
   function As_U16 is new Ada.Unchecked_Conversion (System.Address, U16_A);
   function To_Addr is new Ada.Unchecked_Conversion (Cake.U64, System.Address);

   Cols : constant Natural := 80;
   Rows : constant Natural := 25;

   Col  : Natural := 0;
   Row  : Natural := 0;
   Attr : Cake.U16 := 7;

   function Vid (Idx : Natural) return Cake.U64 is
   begin
      return Cake.U64 (Unsigned_64 (Cake.Direct_Map) + 16#B8000# + Unsigned_64 (Idx) * 2);
   end Vid;

   procedure Cell (Idx : Natural; Ch : Character; Att : Cake.U16) is
   begin
      As_U16 (To_Addr (Vid (Idx))).all :=
        Cake.U16 (Natural (Character'Pos (Ch)) + Natural (Att) * 256);
   end Cell;
   
   procedure Set_Cursor (Pos : Natural) is
   begin
      CPU.Outb (16#3D4#, 14);
      CPU.Outb (16#3D5#, Cake.U8 (Pos / 256));
      CPU.Outb (16#3D4#, 15);
      CPU.Outb (16#3D5#, Cake.U8 (Pos mod 256));
   end Set_Cursor;

   procedure Scroll is
   begin
      for I in 0 .. (Rows - 1) * Cols - 1 loop
         As_U16 (To_Addr (Vid (I))).all := As_U16 (To_Addr (Vid (I + Cols))).all;
      end loop;
      for I in (Rows - 1) * Cols .. Rows * Cols - 1 loop
         Cell (I, ' ', Attr);
      end loop;
   end Scroll;

   procedure Clear is
   begin
      for I in 0 .. Rows * Cols - 1 loop
         Cell (I, ' ', Attr);
      end loop;
      Col := 0;
      Row := 0;
      Set_Cursor (0);
   end Clear;

   procedure Put (Ch : Character) is
   begin
      if Ch = ASCII.LF then
         Col := 0;
         Row := Row + 1;
      elsif Ch = ASCII.CR then
         Col := 0;
      elsif Ch = ASCII.BS then
         if Col > 0 then
            Col := Col - 1;
            Cell (Row * Cols + Col, ' ', Attr);
         end if;
      elsif Ch = ASCII.HT then
         Col := (Col / 8 + 1) * 8;
         if Col >= Cols then
            Col := 0;
            Row := Row + 1;
         end if;
      else
         Cell (Row * Cols + Col, Ch, Attr);
         Col := Col + 1;
         if Col >= Cols then
            Col := 0;
            Row := Row + 1;
         end if;
      end if;
      while Row >= Rows loop
         Scroll;
         Row := Row - 1;
      end loop;
      Set_Cursor (Row * Cols + Col);
   end Put;

   procedure Write (S : String) is
   begin
      for I in S'Range loop
         Put (S (I));
      end loop;
   end Write;

   procedure Init is
   begin
      Clear;
   end Init;

end Cake.Arch.VGA;
