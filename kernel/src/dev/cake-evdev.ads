with Cake; use Cake;
with Interfaces; use Interfaces;

package Cake.Evdev is

   EV_Version : constant U32 :=
     (2 * 2**30) or (16#45# * 2**8) or 16#01# or (4 * 2**16);
   EV_Id : constant U32 :=
     (2 * 2**30) or (16#45# * 2**8) or 16#02# or (8 * 2**16);
   EV_Grab : constant U32 :=
     (1 * 2**30) or (16#45# * 2**8) or 16#90# or (4 * 2**16);
   EV_Revoke : constant U32 :=
     (1 * 2**30) or (16#45# * 2**8) or 16#91# or (4 * 2**16);

   function EV_Name (L : U32) return U32 is
     (U32 (2 * 2**30) or U32 (16#45# * 2**8) or U32 (16#06#)
      or (L * U32 (2**16)));
   function EV_Bit (E : U32; L : U32) return U32 is
     (U32 (2 * 2**30) or U32 (16#45# * 2**8) or (U32 (16#20#) + E)
      or (L * U32 (2**16)));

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
