package Cake.Drivers.Vfb is
   pragma Preelaborate;
   procedure Init (Addr, Pitch, Width, Height : Cake.U64; Bpp : Cake.U8);
   function Active return Boolean;
   procedure Put (C : Character);
   procedure Plot (X, Y : Cake.U64; C : Cake.U32);
   procedure Clear;
end Cake.Drivers.Vfb;
