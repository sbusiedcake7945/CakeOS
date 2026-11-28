with Cake.Sync;
with Cake.Sched;
with Cake.Arch.CPU;

package body Cake.IPC.Unix is

   type Ring is record
      Buf  : Bytes (0 .. Ring_Size - 1) := (others => 0);
      Head : Natural := 0;
      Tail : Natural := 0;
      Used : Natural := 0;
   end record;

   type Sock is record
      K       : Kind := Free;
      Path    : String (1 .. Max_Path) := (others => ASCII.NUL);
      Pathlen : Natural := 0;
      Peer    : Uid := No_Uid;
      Backlog : Natural := 0;
      Pending : Natural := 0;
      Rx      : Ring;
      Tx      : Ring;
      Ctrl    : Bytes (0 .. Max_Pass * 4 - 1) := (others => 0);
      Ctrl_N  : Natural := 0;
      Refs    : Natural := 0;
      Shut_R  : Boolean := False;
      Shut_W  : Boolean := False;
   end record;

   S : array (Uid) of Sock;
   L : Sync.Spinlock;

   function Chan (U : Uid) return U64 is (16#5500_0000# + U64 (U));

   function Ring_Put (R : in out Ring; D : Bytes) return Natural is
      N : constant Natural := Natural'Min (D'Length, Ring_Size - R.Used);
   begin
      for I in 0 .. N - 1 loop
         R.Buf (R.Tail) := D (D'First + I);
         R.Tail := (R.Tail + 1) mod Ring_Size;
      end loop;
      R.Used := R.Used + N;
      return N;
   end Ring_Put;

   function Ring_Get (R : in out Ring; D : in out Bytes) return Natural is
      N : constant Natural := Natural'Min (D'Length, R.Used);
   begin
      for I in 0 .. N - 1 loop
         D (D'First + I) := R.Buf (R.Head);
         R.Head := (R.Head + 1) mod Ring_Size;
      end loop;
      R.Used := R.Used - N;
      return N;
   end Ring_Get;

   function Create (K : Kind) return Uid is
   begin
      Sync.Acquire (L);
      for U in Uid loop
         if S (U).K = Free then
            S (U).K := K;
            S (U).Refs := 1;
            S (U).Peer := No_Uid;
            S (U).Rx := (others => <>);
            S (U).Tx := (others => <>);
            S (U).Ctrl_N := 0;
            Sync.Release (L);
            return U;
         end if;
      end loop;
      Sync.Release (L);
      return No_Uid;
   end Create;

   function Bind_Path (U : Uid; Path : String) return Integer is
   begin
      if Path'Length = 0 or Path'Length > Max_Path then
         return -22;
      end if;
      Sync.Acquire (L);
      for K in Uid loop
         if S (K).K /= Free and then S (K).Pathlen = Path'Length
           and then S (K).Path (1 .. Path'Length) = Path
         then
            Sync.Release (L);
            return -17;
         end if;
      end loop;
      S (U).Path (1 .. Path'Length) := Path;
      S (U).Pathlen := Path'Length;
      Sync.Release (L);
      return 0;
   end Bind_Path;

   function Listen (U : Uid; Backlog : Natural) return Integer is
   begin
      Sync.Acquire (L);
      S (U).K := Stream_Listener;
      S (U).Backlog := Natural'Min (Backlog, 128);
      Sync.Release (L);
      return 0;
   end Listen;

   function Connect (Path : String) return Uid is
      A, B : Uid;
   begin
      Sync.Acquire (L);
      for K in Uid loop
         if S (K).K = Stream_Listener and then S (K).Pathlen = Path'Length
           and then S (K).Path (1 .. Path'Length) = Path
           and then S (K).Pending < S (K).Backlog
         then
            Sync.Release (L);
            A := Create (Stream_Conn);
            B := Create (Stream_Conn);
            if A = No_Uid or B = No_Uid then
               return No_Uid;
            end if;
            Sync.Acquire (L);
            S (A).Peer := B;
            S (B).Peer := A;
            S (K).Pending := S (K).Pending + 1;
            S (K).Rx.Used := S (K).Rx.Used + 1;
            Sync.Release (L);
            Sched.Wakeup_On (Chan (K));
            return A;
         end if;
      end loop;
      Sync.Release (L);
      return No_Uid;
   end Connect;

   function Accept (U : Uid; Nonblock : Boolean) return Uid is
   begin
      loop
         Sync.Acquire (L);
         if S (U).K = Stream_Listener and then S (U).Rx.Used > 0 then
            S (U).Rx.Used := S (U).Rx.Used - 1;
            S (U).Pending := S (U).Pending - 1;
            Sync.Release (L);
            for K in Uid loop
               if S (K).K = Stream_Conn and then S (K).Peer /= No_Uid
                 and then S (S (K).Peer).Peer = K and then S (K).Refs = 1
               then
                  return S (K).Peer;
               end if;
            end loop;
            return No_Uid;
         end if;
         Sync.Release (L);
         if Nonblock then
            return No_Uid;
         end if;
         Sched.Sleep_On (Chan (U));
      end loop;
   end Accept;

   function Send (U : Uid; D : Bytes; Fds : Bytes) return Integer is
      P : Uid;
      N : Natural;
   begin
      loop
         Sync.Acquire (L);
         P := S (U).Peer;
         if P = No_Uid or else S (P).Shut_R then
            Sync.Release (L);
            return -32;
         end if;
         if S (P).Rx.Used < Ring_Size then
            N := Ring_Put (S (P).Rx, D);
            if Fds'Length > 0 and then S (P).Ctrl_N = 0 then
               S (P).Ctrl (0 .. Fds'Length - 1) := Fds;
               S (P).Ctrl_N := Fds'Length;
            end if;
            Sync.Release (L);
            Sched.Wakeup_On (Chan (P));
            return N;
         end if;
         Sync.Release (L);
         Sched.Sleep_On (Chan (U) + 16#1000#);
      end loop;
   end Send;

   function Recv (U : Uid; D : in out Bytes; Fds : out Bytes;
                  Nfds : out Natural) return Integer is
      N : Natural;
   begin
      Nfds := 0;
      loop
         Sync.Acquire (L);
         if S (U).Rx.Used > 0 then
            N := Ring_Get (S (U).Rx, D);
            if S (U).Ctrl_N > 0 then
               Fds (Fds'First .. Fds'First + S (U).Ctrl_N - 1) :=
                 S (U).Ctrl (0 .. S (U).Ctrl_N - 1);
               Nfds := S (U).Ctrl_N / 4;
               S (U).Ctrl_N := 0;
            end if;
            Sync.Release (L);
            Sched.Wakeup_On (Chan (U) + 16#1000#);
            return N;
         end if;
         if S (U).Shut_W then
            Sync.Release (L);
            return 0;
         end if;
         Sync.Release (L);
         Sched.Sleep_On (Chan (U));
      end loop;
   end Recv;

   procedure Close (U : Uid) is
      P : Uid;
   begin
      Sync.Acquire (L);
      P := S (U).Peer;
      S (U).K := Free;
      S (U).Pathlen := 0;
      S (U).Refs := 0;
      if P /= No_Uid then
         S (P).Shut_W := True;
         S (P).Peer := No_Uid;
      end if;
      Sync.Release (L);
      Sched.Wakeup_On (Chan (U));
      if P /= No_Uid then
         Sched.Wakeup_On (Chan (P));
      end if;
   end Close;

   function Poll_Mask (U : Uid) return U32 is
      M : U32 := 0;
   begin
      Sync.Acquire (L);
      if S (U).Rx.Used > 0 then
         M := M or 1;
      end if;
      if S (U).Peer /= No_Uid and then S (S (U).Peer).Rx.Used < Ring_Size then
         M := M or 4;
      end if;
      Sync.Release (L);
      return M;
   end Poll_Mask;
end Cake.IPC.Unix;
