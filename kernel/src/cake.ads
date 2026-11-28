with Interfaces;

package Cake with Pure is
   subtype U8  is Interfaces.Unsigned_8;
   subtype U16 is Interfaces.Unsigned_16;
   subtype U32 is Interfaces.Unsigned_32;
   subtype U64 is Interfaces.Unsigned_64;
   subtype I32 is Interfaces.Integer_32;
   subtype I64 is Interfaces.Integer_64;

   type Bytes is array (Natural range <>) of U8;

   Page_Bits : constant := 12;
   Page_Size : constant := 4096;
   Huge_Size : constant := 2 * 1024 * 1024;

   Kernel_VMA : constant U64 := 16#FFFF_FFFF_8000_0000#;
   Direct_Map : constant U64 := 16#FFFF_8000_0000_0000#;
   User_Top   : constant U64 := 16#0000_7FFF_FFFF_F000#;

   Meta_Base_Phys : constant U64 := 16#0040_0000#;
   First_Free_Frame : constant U32 := 2048;

   HZ : constant := 1000;
end Cake;
