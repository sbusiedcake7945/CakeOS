with Cake.MM.Physical;
with Cake.Arch.MMU;
with Cake.Arch.CPU;
with Cake.Sync;

package body Cake.DRM is

   type Gem is record
      Used   : Boolean := False;
      Frame  : U32 := 0;
      Order  : Natural := 0;
      Size   : Natural := 0;
      Width  : U32 := 0;
      Height : U32 := 0;
      Pitch  : U32 := 0;
      Fb_Id  : U32 := 0;
      Refs   : Natural := 0;
   end record;

   G : array (0 .. Max_Gem - 1) of Gem;
   L : Sync.Spinlock;
   Scanout : U64 := 0;
   W, H, P : U32 := 0;
   Master : Boolean := False;
   Next_Fb : U32 := 1;

   procedure Init (FB_Phys : U64; Width, Height, Pitch : U32) is
   begin
      Scanout := FB_Phys;
      W := Width; H := Height; P := Pitch;
      for I in G'Range loop
         G (I) := (others => <>);
      end loop;
   end Init;

   function Alloc_Gem (Width, Height, Bpp : U32) return Integer is
      Pitch : constant U32 := Width * ((Bpp + 7) / 8);
      Size  : constant Natural := Natural (Pitch * Height);
      Need  : constant Natural := (Size + Page_Size - 1) / Page_Size;
      Ord   : Natural := 0;
      F     : U32;
   begin
      if Width = 0 or Height = 0 or Width > 8192 or Height > 8192 then
         return -1;
      end if;
      while Shift_Left (U64 (1), Ord) < U64 (Need) loop
         Ord := Ord + 1;
      end loop;
      Sync.Acquire (L);
      for I in G'Range loop
         if not G (I).Used then
            F := Physical.Alloc (Ord);
            if F = Physical.No_Frame then
               Sync.Release (L);
               return -1;
            end if;
            G (I) := (Used => True, Frame => F, Order => Ord, Size => Size,
                      Width => Width, Height => Height, Pitch => Pitch,
                      Fb_Id => 0, Refs => 1);
            Sync.Release (L);
            return I;
         end if;
      end loop;
      Sync.Release (L);
      return -1;
   end Alloc_Gem;

   function Ioctl (Cmd : U32; Arg : U64) return I64 is
      type U32_A is access all U32;
      for U32_A'Storage_Size use 0;
      type U64_A is access all U64;
      for U64_A'Storage_Size use 0;
      function C32 is new Ada.Unchecked_Conversion (U64, U32_A);
      function C64 is new Ada.Unchecked_Conversion (U64, U64_A);
      A : constant U64 := Arg;
      R : Integer;
   begin
      case Cmd is
         when D_Set_Master =>
            if Master then return I64 (Syscall.EPERM); end if;
            Master := True;
            return 0;
         when D_Drop_Master =>
            Master := False;
            return 0;
         when D_Set_Client_Cap =>
            return 0;
         when D_Get_Cap =>
            C64 (A + 8).all := 0;
            if C32 (A).all = 1 then
               C64 (A + 8).all := 1;
            end if;
            return 0;
         when D_Create_Dumb =>
            R := Alloc_Gem (C32 (A + 4).all, C32 (A + 8).all, C32 (A).all);
            if R < 0 then
               return I64 (Syscall.ENOMEM);
            end if;
            C32 (A + 12).all := G (R).Pitch;
            C64 (A + 16).all := U64 (G (R).Size);
            C32 (A + 28).all := U32 (R);
            return 0;
         when D_Map_Dumb =>
            declare
               Hn : constant U32 := C32 (A).all;
            begin
               if Hn >= Max_Gem or else not G (Integer (Hn)).Used then
                  return I64 (Syscall.EINVAL);
               end if;
               C64 (A + 16).all := U64 (Hn) * 16#1_0000_0000#;
               return 0;
            end;
         when D_Destroy_Dumb =>
            declare
               Hn : constant Integer := Integer (C32 (A).all);
            begin
               if Hn in G'Range and then G (Hn).Used then
                  Sync.Acquire (L);
                  Physical.Free (G (Hn).Frame, G (Hn).Order);
                  G (Hn).Used := False;
                  Sync.Release (L);
               end if;
               return 0;
            end;
         when D_Add_Fb2 =>
            declare
               Hn : constant Integer := Integer (C32 (A + 4).all);
            begin
               if Hn not in G'Range or else not G (Hn).Used then
                  return I64 (Syscall.EINVAL);
               end if;
               Sync.Acquire (L);
               G (Hn).Fb_Id := Next_Fb;
               Next_Fb := Next_Fb + 1;
               C32 (A).all := G (Hn).Fb_Id;
               Sync.Release (L);
               return 0;
            end;
         when D_Get_Resources =>
            C32 (A + 32).all := 1;
            C32 (A + 36).all := 1;
            C32 (A + 40).all := 1;
            C32 (A + 44).all := 1;
            C32 (A + 48).all := W;
            C32 (A + 52).all := W;
            C32 (A + 56).all := H;
            C32 (A + 60).all := H;
            return 0;
         when D_Page_Flip =>
            Flip (C32 (A + 4).all);
            return 0;
         when others =>
            return I64 (Syscall.EINVAL);
      end case;
   end Ioctl;

   function Mmap (Handle : U32; Length : Natural) return U64 is
      Root : constant U64 := CPU.Get_Cr3;
      Base : constant U64 := 16#0000_7000_0000_0000# + U64 (Handle) * 16#0400_0000#;
      Hn   : constant Integer := Integer (Handle);
   begin
      if Hn not in G'Range or else not G (Hn).Used then
         return 0;
      end if;
      for Pg in 0 .. (Length + Page_Size - 1) / Page_Size - 1 loop
         MMU.Map (Root, Base + U64 (Pg) * Page_Size,
                  Physical.To_Phys (G (Hn).Frame) + U64 (Pg) * Page_Size,
                  MMU.F_Present or MMU.F_User or MMU.F_Write or MMU.F_NX);
      end loop;
      return Base;
   end Mmap;

   procedure Flip (Fb_Id : U32) is
   begin
      for I in G'Range loop
         if G (I).Used and then G (I).Fb_Id = Fb_Id then
            Scanout := Physical.To_Phys (G (I).Frame);
            Sched.Wakeup_On (16#4452_4D00#);
            return;
         end if;
      end loop;
   end Flip;
end Cake.DRM;
