package Cake.Drivers.Igpu.Ijl is

   procedure Init (Addr, Pitch, Width, Height : Cake.U64; Bpp : Cake.U8);
   function Active return Boolean;

end Cake.Drivers.Igpu.Ijl;
