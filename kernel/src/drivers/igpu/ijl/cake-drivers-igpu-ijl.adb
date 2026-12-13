with Cake.Drivers.Vfb;

package body Cake.Drivers.Igpu.Ijl is

   procedure Init (Addr, Pitch, Width, Height : Cake.U64; Bpp : Cake.U8) is
   begin
      Cake.Drivers.Vfb.Init (Addr, Pitch, Width, Height, Bpp);
   end Init;

   function Active return Boolean is (Cake.Drivers.Vfb.Active);

end Cake.Drivers.Igpu.Ijl;
