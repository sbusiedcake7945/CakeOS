with Cake; use Cake;

package Cake.IPC.Shm is
   Max_Segments : constant := 64;
   type Sid is range 0 .. Max_Segments - 1;

   function Get (Key : U32; Size : Natural; Flags : U32) return Integer;
   function At (Id : Integer; Addr : U64; Flags : U32) return U64;
   function Dt (Addr : U64) return Integer;
   function Ctl (Id : Integer; Cmd : U32; Arg : U64) return Integer;
   procedure Init;
end Cake.IPC.Shm;
