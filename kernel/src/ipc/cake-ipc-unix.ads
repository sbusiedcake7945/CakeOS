with Cake; use Cake;

package Cake.IPC.Unix is
   Max_Path   : constant := 108;
   Ring_Size  : constant := 65536;
   Max_Unix   : constant := 256;
   Max_Pass   : constant := 16;

   type Uid is range 0 .. Max_Unix - 1;
   No_Uid : constant Uid := Uid'Last;

   type Kind is (Free, Stream_Listener, Stream_Conn, Dgram);

   function Create (K : Kind) return Uid;
   function Bind_Path (U : Uid; Path : String) return Integer;
   function Listen (U : Uid; Backlog : Natural) return Integer;
   function Accept (U : Uid; Nonblock : Boolean) return Uid;
   function Connect (Path : String) return Uid;
   function Send (U : Uid; D : Bytes; Fds : Bytes) return Integer;
   function Recv (U : Uid; D : in out Bytes; Fds : out Bytes;
                  Nfds : out Natural) return Integer;
   procedure Close (U : Uid);
   function Poll_Mask (U : Uid) return U32;
end Cake.IPC.Unix;
