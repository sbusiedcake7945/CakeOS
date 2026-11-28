with System;

package Cake.MM.Physical is
   Max_Order  : constant := 11;
   No_Frame   : constant Cake.U32 := 16#FFFF_FFFF#;
   Max_Frames : constant := 1024 * 1024;
   Total_Bytes : Cake.U64 := 0;

   procedure Init (Meta_Base : Cake.U64; Highest_Frame : Cake.U32);
   procedure Offer (First : Cake.U32; Count : Cake.U32);
   function  Alloc (Order : Natural) return Cake.U32;
   procedure Free  (F : Cake.U32; Order : Natural);
   function  Alloc_One return Cake.U32;
   procedure Free_One (F : Cake.U32);
   function  To_Phys (F : Cake.U32) return Cake.U64;
   function  To_Virt (F : Cake.U32) return System.Address;
   function  Frame_Of (Phys : Cake.U64) return Cake.U32;
   function  Order_Of (F : Cake.U32) return Natural;
   function  Available return Cake.U64;
end Cake.MM.Physical;
