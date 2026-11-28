with Cake.MM.Physical;
with Cake.Arch.MMU;
with Cake.Arch.CPU;
with Cake.Sync;

package body Cake.IPC.Shm is

   type Seg is record
      Key    : U32 := 0;
      Used   : Boolean := False;
      Marked : Boolean := False;
      Pages  : Natural := 0;
      Order  : Natural := 0;
      Frame  : U32 := 0;
      Attach : Natural := 0;
      Owner  : U32 := 0;
      Mode   : U32 := 0;
   end record;

   T : array (Sid) of Seg;
   L : Sync.Spinlock;

   procedure Init is
   begin
      for I in Sid loop
         T (I) := (others => <>);
      end loop;
   end Init;

   function Get (Key : U32; Size : Natural; Flags : U32) return Integer is
      Need : constant Natural := (Size + Page_Size - 1) / Page_Size;
      Ord  : Natural := 0;
      F    : U32;
   begin
      if Size = 0 or Size > 64 * 1024 * 1024 then
         return -22;
      end if;
      Sync.Acquire (L);
      if Key /= 0 then
         for I in Sid loop
            if T (I).Used and then T (I).Key = Key then
               Sync.Release (L);
               return Integer (I);
            end if;
         end loop;
      end if;
      if (Flags and 16#1000#) = 0 then
         Sync.Release (L);
         return -2;
      end if;
      while Shift_Left (U64 (1), Ord) < U64 (Need) loop
         Ord := Ord + 1;
      end loop;
      for I in Sid loop
         if not T (I).Used then
            F := Physical.Alloc (Ord);
            if F = Physical.No_Frame then
               Sync.Release (L);
               return -12;
            end if;
            T (I) := (Key => Key, Used => True, Marked => False,
                      Pages => Need, Order => Ord, Frame => F,
                      Attach => 0, Owner => 0, Mode => Flags and 16#1FF#);
            Sync.Release (L);
            return Integer (I);
         end if;
      end loop;
      Sync.Release (L);
      return -28;
   end Get;

   function At (Id : Integer; Addr : U64; Flags : U32) return U64 is
      Root : constant U64 := CPU.Get_Cr3;
      Base : U64 := Addr;
      S    : Seg;
      Perm : U64;
   begin
      if Id not in Integer (Sid'First) .. Integer (Sid'Last) then
         return 0;
      end if;
      Sync.Acquire (L);
      S := T (Sid (Id));
      if not S.Used or else S.Marked then
         Sync.Release (L);
         return 0;
      end if;
      T (Sid (Id)).Attach := T (Sid (Id)).Attach + 1;
      Sync.Release (L);
      if Base = 0 then
         Base := 16#0000_6000_0000_0000# + U64 (Id) * 16#0400_0000#;
      end if;
      if (Flags and 16#2000#) /= 0 then
         Perm := MMU.F_Present or MMU.F_User or MMU.F_NX;
      else
         Perm := MMU.User_RW;
      end if;
      for P in 0 .. S.Pages - 1 loop
         MMU.Map (Root, Base + U64 (P) * Page_Size,
                  Physical.To_Phys (S.Frame) + U64 (P) * Page_Size, Perm);
      end loop;
      return Base;
   end At;

   function Dt (Addr : U64) return Integer is
      Root : constant U64 := CPU.Get_Cr3;
   begin
      for I in Sid loop
         if T (I).Used then
            Sync.Acquire (L);
            if T (I).Attach > 0 then
               T (I).Attach := T (I).Attach - 1;
               if T (I).Attach = 0 and then T (I).Marked then
                  Physical.Free (T (I).Frame, T (I).Order);
                  T (I).Used := False;
               end if;
            end if;
            Sync.Release (L);
            for P in 0 .. T (I).Pages - 1 loop
               MMU.Unmap (Root, Addr + U64 (P) * Page_Size);
            end loop;
            return 0;
         end if;
      end loop;
      return -22;
   end Dt;

   function Ctl (Id : Integer; Cmd : U32; Arg : U64) return Integer is
   begin
      if Id not in Integer (Sid'First) .. Integer (Sid'Last) then
         return -22;
      end if;
      Sync.Acquire (L);
      case Cmd is
         when 0 =>
            T (Sid (Id)).Marked := True;
            if T (Sid (Id)).Attach = 0 then
               Physical.Free (T (Sid (Id)).Frame, T (Sid (Id)).Order);
               T (Sid (Id)).Used := False;
            end if;
         when 1 =>
            null;
         when 2 =>
            null;
         when others =>
            Sync.Release (L);
            return -22;
      end case;
      Sync.Release (L);
      return 0;
   end Ctl;
end Cake.IPC.Shm;
