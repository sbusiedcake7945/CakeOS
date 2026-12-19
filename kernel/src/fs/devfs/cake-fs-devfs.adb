with System; use System;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;
with Cake.Arch.CPU;
with Cake.Arch.ATA;
with Cake.Evdev;
with Cake.Debug;
with Cake.Drivers.Vfb;
package body Cake.FS.Devfs is
   package CPU renames Cake.Arch.CPU;

   type Byte_A is access all Cake.U8;
   for Byte_A'Storage_Size use 0;
   function As_Byte is new Ada.Unchecked_Conversion (System.Address, Byte_A);

   function To_Addr is new Ada.Unchecked_Conversion (Cake.U64, System.Address);
   function To_U64 is new Ada.Unchecked_Conversion (System.Address, Cake.U64);

   Dev_Tag  : constant Cake.U64 := 3 * 2 ** 56;
   Ino_Mask : constant Cake.U64 := 16#00FF_FFFF_FFFF_FFFF#;

   type Dev_Kind is (D_Null, D_Zero, D_Console, D_Random, D_Disk, D_Input,
                     D_Fb, D_Tty);

   type Dev_Rec is record
      Name : String (1 .. 12);
      Nlen : Natural;
      Kind : Dev_Kind;
      Dev  : Natural;
   end record;

   Devs : constant array (1 .. 9) of Dev_Rec :=
     (("null        ", 4, D_Null, 0),
      ("zero        ", 4, D_Zero, 0),
      ("console     ", 7, D_Console, 0),
      ("random      ", 6, D_Random, 0),
      ("sysroot.img ", 11, D_Disk, 0),
      ("input0      ", 6, D_Input, 0),
      ("input1      ", 6, D_Input, 1),
      ("fb0         ", 3, D_Fb, 0),
      ("tty         ", 3, D_Tty, 0));

   Rng : Cake.U64 := 88172645463325252;

   function Mk (I : Natural) return Inode_Id is
   begin
      return Inode_Id (Dev_Tag or Cake.U64 (I));
   end Mk;

   function Node_Idx (I : Inode_Id) return Natural is
   begin
      return Natural (Cake.U64 (I) and Ino_Mask);
   end Node_Idx;

   function Lookup (Path : String; S : out Stat) return Inode_Id is
      I  : Natural := Path'First;
      Nm : String (1 .. 12) := (others => ' ');
      Nl : Natural := 0;
   begin
      S := (Ino => No_Inode, Size => 0, Mode => 0, others => <>);
      if I <= Path'Last and then Path (I) = '/' then
         I := I + 1;
      end if;
      if I + 2 <= Path'Last and then Path (I .. I + 2) = "dev" then
         I := I + 3;
      end if;
      while I <= Path'Last and then Path (I) = '/' loop
         I := I + 1;
      end loop;
      if I > Path'Last then
         S.Mode := 2;
         S.Ino := Mk (0);
         return S.Ino;
      end if;
      while I <= Path'Last and then Path (I) /= '/' loop
         if Nl < 12 then
            Nl := Nl + 1;
            Nm (Nl) := Path (I);
         end if;
         I := I + 1;
      end loop;
      for K in 1 .. 9 loop
         if Devs (K).Nlen = Nl and then Devs (K).Name (1 .. Nl) = Nm (1 .. Nl) then
            S.Mode := 3;
            S.Perm := 16#666#;
            if Devs (K).Kind = D_Disk then
               S.Size := Cake.FS.Sysroot_Size;
            elsif Devs (K).Kind = D_Fb then S.Size := Cake.Drivers.Vfb.Height * Cake.Drivers.Vfb.Pitch;
            elsif Devs (K).Kind = D_Input then
               S.Size := 4096;
            else
               S.Size := 0;
            end if;
            S.Ino := Mk (K);
            return S.Ino;
         end if;
      end loop;
      return No_Inode;
   end Lookup;

   function Read (Ino : Inode_Id; Offset : Cake.U64;
                  Buffer : System.Address; Max : Cake.U64) return Read_Result
   is
      I   : constant Natural := Node_Idx (Ino);
      Dst : constant Cake.U64 := To_U64 (Buffer);
      N   : Cake.U64;
   begin
      if I = 0 or else I > 9 then
         return (Ok => False, Len => 0);
      end if;
      case Devs (I).Kind is
         when D_Null =>
            return (Ok => True, Len => 0);
         when D_Zero =>
            N := Cake.U64'Min (Max, 4096);
            for K in Cake.U64 range 0 .. N - 1 loop
               As_Byte (To_Addr (Dst + K)).all := 0;
            end loop;
            return (Ok => True, Len => N);
         when D_Random =>
            N := Cake.U64'Min (Max, 4096);
            for K in Cake.U64 range 0 .. N - 1 loop
               Rng := Rng * 6364136223846793005 + 1442695040888963407;
               As_Byte (To_Addr (Dst + K)).all :=
                 Cake.U8 (Shift_Right (Rng, 33) and 16#FF#);
            end loop;
            return (Ok => True, Len => N);
         when D_Console =>
            return (Ok => True, Len => 0);
         when D_Disk =>
            if not Cake.Arch.ATA.Present or else Offset mod 512 /= 0 then
               return (Ok => True, Len => 0);
            end if;
            declare
               Sec   : Cake.U32 := Cake.U32 (Offset / 512);
               Nsec  : Cake.U32 := Cake.U32 (Max / 512);
               Done  : Cake.U64 := 0;
               Chunk : Cake.U32;
               Cur   : Cake.U64 := Dst;
            begin
               while Nsec > 0 loop
                  if Nsec < 255 then
                     Chunk := Nsec;
                  else
                     Chunk := 255;
                  end if;
                  Cake.Arch.ATA.Read_Sectors (Sec, Cake.U8 (Chunk), To_Addr (Cur));
                  Done := Done + Cake.U64 (Chunk) * 512;
                  Cur := Cur + Cake.U64 (Chunk) * 512;
                  Sec := Sec + Chunk;
                  Nsec := Nsec - Chunk;
               end loop;
               return (Ok => True, Len => Done);
            end;
            when D_Input =>
               declare
                  R : constant Integer :=
                    Cake.Evdev.Read (Devs (I).Dev, Dst, Natural (Max));
               begin
                  if R < 0 then
                     return (Ok => False, Len => 0);
                  end if;
                  return (Ok => True, Len => Cake.U64 (R));
               end;
            when D_Fb =>
               return (Ok => True,
                       Len => Cake.Drivers.Vfb.Read_Raw (Offset, Buffer, Max));
            when D_Tty =>
               return (Ok => True, Len => 0);
      end case;
   end Read;

   function Write (Ino : Inode_Id; Offset : Cake.U64;
                   Buffer : System.Address; Len : Cake.U64) return Read_Result
   is
      I   : constant Natural := Node_Idx (Ino);
      Src : constant Cake.U64 := To_U64 (Buffer);
      B   : Cake.U8;
   begin
      if I = 0 or else I > 9 then
         return (Ok => False, Len => 0);
      end if;
      case Devs (I).Kind is
         when D_Console =>
            for K in Cake.U64 range 0 .. Len - 1 loop
               B := As_Byte (To_Addr (Src + K)).all;
               CPU.Outb (16#3F8#, B);
            end loop;
            return (Ok => True, Len => Len);
         when D_Disk =>
            if not Cake.Arch.ATA.Present or else Offset mod 512 /= 0 then
               return (Ok => False, Len => 0);
            end if;
            declare
               Sec   : Cake.U32 := Cake.U32 (Offset / 512);
               Nsec  : Cake.U32 := Cake.U32 (Len / 512);
               Done  : Cake.U64 := 0;
               Chunk : Cake.U32;
               Cur   : Cake.U64 := Src;
            begin
               while Nsec > 0 loop
                  if Nsec < 255 then
                     Chunk := Nsec;
                  else
                     Chunk := 255;
                  end if;
                  Cake.Arch.ATA.Write_Sectors (Sec, Cake.U8 (Chunk), To_Addr (Cur));
                  Done := Done + Cake.U64 (Chunk) * 512;
                  Cur := Cur + Cake.U64 (Chunk) * 512;
                  Sec := Sec + Chunk;
                  Nsec := Nsec - Chunk;
               end loop;
               return (Ok => True, Len => Done);
            end;
         when D_Fb =>
            return (Ok => True,
                    Len => Cake.Drivers.Vfb.Write_Raw (Offset, Buffer, Len));
         when D_Tty =>
            return (Ok => True, Len => Len);
         when others =>
            return (Ok => True, Len => Len);
      end case;
   end Write;

   function Readdir (Dir_Ino : Inode_Id; Idx : Natural;
                     E : out Dir_Entry) return Boolean
   is
      K : Natural;
   begin
      if Node_Idx (Dir_Ino) /= 0 or else Idx >= 9 then
         return False;
      end if;
      K := Idx + 1;
      E.Name := (others => ' ');
      E.Name (1 .. Devs (K).Nlen) := Devs (K).Name (1 .. Devs (K).Nlen);
      E.Nlen := Devs (K).Nlen;
      E.Ino := Mk (K);
      if Devs (K).Kind = D_Disk then
         E.Size := Cake.FS.Sysroot_Size;
      else
         E.Size := 0;
      end if;
      E.Is_Dir := False;
      return True;
   end Readdir;
   function Tty_Ino return Inode_Id is
   begin
      return Mk (9);
   end Tty_Ino;

   function Is_Fb (I : Inode_Id) return Boolean is
      K : constant Natural := Node_Idx (I);
   begin
      if (Cake.U64 (I) and Dev_Tag) /= Dev_Tag then
         return False;
      end if;
      return K in 1 .. 9 and then Devs (K).Kind = D_Fb;
   end Is_Fb;
end Cake.FS.Devfs;
