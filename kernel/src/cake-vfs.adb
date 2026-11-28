with System;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;
with Cake.Initrd;
with Cake.Debug;

package body Cake.VFS is
   package Debug renames Cake.Debug;

   type Byte_A is access all Cake.U8;
   for Byte_A'Storage_Size use 0;
   function As_Byte is new Ada.Unchecked_Conversion (System.Address, Byte_A);

   type U64_A is access all Cake.U64;
   for U64_A'Storage_Size use 0;
   function As_U64 is new Ada.Unchecked_Conversion (System.Address, U64_A);

   function To_Addr is new Ada.Unchecked_Conversion (Cake.U64, System.Address);
   function To_U64 is new Ada.Unchecked_Conversion (System.Address, Cake.U64);

   Initialized : Boolean := False;

   procedure Init is
   begin
      if Initialized then
         return;
      end if;
      Debug.Line ("vfs: initrd yuklendi");
      Initialized := True;
   end Init;

   function Lookup (Name : String) return File_Entry is
      Data_Base : constant Cake.U64 := To_U64 (Cake.Initrd.Data'Address);
      Magic : String (1 .. 8);
      Count : Cake.U64;
      E : File_Entry;
   begin
      if not Initialized then
         return E;
      end if;

      for I in 1 .. 8 loop
         Magic (I) := Character'Val (As_Byte (To_Addr (Data_Base + Cake.U64 (I - 1))).all);
      end loop;

      if Magic /= "CAKEFS01" then
         Debug.Line ("vfs: magic hatali");
         return E;
      end if;

      Count := As_U64 (To_Addr (Data_Base + 8)).all;

      for I in Cake.U64 range 0 .. Count - 1 loop
         declare
            Entry_Off : constant Cake.U64 := 16 + I * 72;
            E_Name : String (1 .. 56);
            E_Size : Cake.U64;
            E_Off  : Cake.U64;
         begin
            for J in 1 .. 56 loop
               E_Name (J) := Character'Val (As_Byte (To_Addr (Data_Base + Entry_Off + Cake.U64 (J - 1))).all);
            end loop;

            E_Size := As_U64 (To_Addr (Data_Base + Entry_Off + 56)).all;
            E_Off  := As_U64 (To_Addr (Data_Base + Entry_Off + 64)).all;

            if E_Name (1 .. Name'Length) = Name and then
               (Name'Length = 56 or else E_Name (Name'Length + 1) = Character'Val (0))
            then
               E.Valid := True;
               E.Size := E_Size;
               E.Off := E_Off;
               E.Name := E_Name;
               return E;
            end if;
         end;
      end loop;

      return E;
   end Lookup;

   function Read (E : File_Entry; Offset : Cake.U64; Buffer : System.Address; Max : Cake.U64) return Cake.U64 is
      Data_Base : constant Cake.U64 := To_U64 (Cake.Initrd.Data'Address);
      Src_Base  : Cake.U64;
      Buf_Base  : constant Cake.U64 := To_U64 (Buffer);
      Len       : Cake.U64;
   begin
      if not E.Valid then
         return 0;
      end if;

      if Offset >= E.Size then
         return 0;
      end if;

      Len := Cake.U64'Min (Max, E.Size - Offset);
      Src_Base := Data_Base + E.Off + Offset;

      for I in Cake.U64 range 0 .. Len - 1 loop
         As_Byte (To_Addr (Buf_Base + I)).all :=
           As_Byte (To_Addr (Src_Base + I)).all;
      end loop;

      return Len;
   end Read;
end Cake.VFS;
