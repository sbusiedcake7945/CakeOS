package Cake.Drivers.Vfb is
   pragma Preelaborate;
   procedure Init (Addr, Pitch, Width, Height : Cake.U64; Bpp : Cake.U8);
   function Active return Boolean;
   procedure Put (C : Character);
   procedure Plot (X, Y : Cake.U64; C : Cake.U32);
   type RGB is record
      R : Cake.U8;
      G : Cake.U8;
      B : Cake.U8;
   end record;
   function Pack (C : RGB) return Cake.U32;
   procedure Plot_RGB (X, Y : Cake.U64; C : RGB);
   procedure Clear;
   procedure Blink_Tick;
end Cake.Drivers.Vfb;
