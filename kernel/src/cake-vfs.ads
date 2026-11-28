with System;

package Cake.VFS is
   type File_Entry is record
      Valid : Boolean := False;
      Size  : Cake.U64 := 0;
      Off   : Cake.U64 := 0;
      Name  : String (1 .. 56) := (others => Character'Val (0));
   end record;

   procedure Init;
   function Lookup (Name : String) return File_Entry;
   function Read (E : File_Entry; Offset : Cake.U64; Buffer : System.Address; Max : Cake.U64) return Cake.U64;
end Cake.VFS;
