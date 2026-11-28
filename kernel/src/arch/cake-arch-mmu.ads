with System;
with Interfaces; use Interfaces;

package Cake.Arch.MMU is
   F_Present : constant Cake.U64 := 2 ** 0;
   F_Write   : constant Cake.U64 := 2 ** 1;
   F_User    : constant Cake.U64 := 2 ** 2;
   F_PWT     : constant Cake.U64 := 2 ** 3;
   F_PCD     : constant Cake.U64 := 2 ** 4;
   F_Huge    : constant Cake.U64 := 2 ** 7;
   F_Global  : constant Cake.U64 := 2 ** 8;
   F_NX      : constant Cake.U64 := 2 ** 63;

   Kernel_RW : constant Cake.U64 := F_Present or F_Write or F_Global or F_NX;
   Kernel_RX : constant Cake.U64 := F_Present or F_Global;
   User_RW   : constant Cake.U64 := F_Present or F_Write or F_User or F_NX;
   User_RX   : constant Cake.U64 := F_Present or F_User;
   User_RWX  : constant Cake.U64 := F_Present or F_Write or F_User;

   procedure Init (Total_Ram : Cake.U64);
   function Kernel_Root_Phys return Cake.U64;
   function  New_Space return Cake.U64;
   procedure Destroy_Space (Root : Cake.U64);
   procedure Map (Root : Cake.U64; V : Cake.U64; P : Cake.U64; Flags : Cake.U64);
   procedure Unmap (Root : Cake.U64; V : Cake.U64);
   function  Translate (Root : Cake.U64; V : Cake.U64) return Cake.U64;
   procedure Activate (Root : Cake.U64);
   function  Copy_From_User (Dst : System.Address; Src : Cake.U64; N : Natural) return Boolean;
   function  Copy_To_User (Dst : Cake.U64; Src : System.Address; N : Natural) return Boolean;
end Cake.Arch.MMU;
