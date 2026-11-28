with System;
with Cake.Arch;
with Cake.Arch.Exceptions;

package Cake.Exec is
   Base      : constant Cake.U64 := 16#0000_0080_0000_0000#;
   Stack_Top : constant Cake.U64 := 16#0000_0080_0010_0000#;

   type Image is record
      Ok          : Boolean;
      Entry_Point : Cake.U64;
      Sp          : Cake.U64;
      Root        : Cake.U64;
   end record;

   function Load (Blob : System.Address; Len : Cake.U64) return Image;
      procedure Enter (Img : Image; Argc : Cake.U64 := 0; Argv : Cake.U64 := 0);
   procedure Push_Parent (Cr3 : Cake.U64; F : Cake.Arch.Exceptions.Frame);
   function  Pop_Parent (F : out Cake.Arch.Exceptions.Frame) return Boolean;
end Cake.Exec;
