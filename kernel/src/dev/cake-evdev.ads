with Cake; use Cake;
with Cake.Syscall;

package Cake.Evdev is
   use Cake.Syscall;

   EV_Version : constant U32 := IOC (2, 16#45#, 16#01#, 4);
   EV_Id      : constant U32 := IOC (2, 16#45#, 16#02#, 8);
   EV_Grab    : constant U32 := IOC (1, 16#45#, 16#90#, 4);
   EV_Revoke  : constant U32 := IOC (1, 16#45#, 16#91#, 4);

   function EV_Name (L : U32) return U32 is (IOC (2, 16#45#, 16#06#, L));
   function EV_Bit (E : U32; L : U32) return U32 is (IOC (2, 16#45#, 16#20# + E, L));

   Ev_Syn : constant := 0;
   Ev_Key : constant := 1;
   Ev_Rel : constant := 2;
   Ev_Abs : constant := 3;

   Max_Devices : constant := 8;
   Queue_Depth : constant := 256;

   procedure Init;
   procedure Push (Dev : Natural; Typ, Code : U16; Value : I32);
   function  Read (Dev : Natural; Out_Buf : U64; N : Natural) return Integer;
   function  Ioctl (Dev : Natural; Cmd : U32; Arg : U64) return I64;
   function  Poll (Dev : Natural) return U32;
end Cake.Evdev;
