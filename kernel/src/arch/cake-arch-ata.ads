with System;

package Cake.Arch.ATA is
   procedure Init;
   function Present return Boolean;
   function Identify_Sectors return Cake.U32;
   procedure Read_Sectors (LBA : Cake.U32; Count : Cake.U8; Dst : System.Address);
   procedure Write_Sectors (LBA : Cake.U32; Count : Cake.U8; Src : System.Address);
end Cake.Arch.ATA;
