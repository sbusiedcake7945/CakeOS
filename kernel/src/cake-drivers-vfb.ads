with System;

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
   function Width return Cake.U64;
   function Height return Cake.U64;
   function Pitch return Cake.U64;
   function Bpp return Cake.U8;
   function Row_Count return Cake.U64;
   function Col_Count return Cake.U64;
   function Phys_Base return Cake.U64;
   function Size return Cake.U64;
   function Read_Raw (Offset : Cake.U64; Buffer : System.Address;
                      Max : Cake.U64) return Cake.U64;
   function Write_Raw (Offset : Cake.U64; Buffer : System.Address;
                       Len : Cake.U64) return Cake.U64;
end Cake.Drivers.Vfb;
