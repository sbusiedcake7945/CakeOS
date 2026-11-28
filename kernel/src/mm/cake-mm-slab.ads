with Cake; use Cake;
with System;

package Cake.MM.Slab is
   procedure Init;
   function  Allocate (Size : Natural) return System.Address;
   function  Allocate_Zeroed (Size : Natural) return System.Address;
   procedure Release (P : System.Address);
   function  In_Use return U64;
end Cake.MM.Slab;
