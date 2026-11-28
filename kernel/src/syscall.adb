with System;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;
with Cake.Arch.CPU;
with Cake.Arch.MMU;
with Cake.Arch.Exceptions;
with Cake.Debug;
with Cake.FS; use Cake.FS;
with Cake.Initrd;
with Cake.Sysroot;
with Cake.Exec;

package body Cake.Syscall is
   package CPU renames Cake.Arch.CPU;
   package MMU renames Cake.Arch.MMU;

   type Byte_A is access all Cake.U8;
   for Byte_A'Storage_Size use 0;
   function As_Byte is new Ada.Unchecked_Conversion (System.Address, Byte_A);

   type U64_A is access all Cake.U64;
   for U64_A'Storage_Size use 0;
   function As_U64 is new Ada.Unchecked_Conversion (System.Address, U64_A);

   function To_Addr is new Ada.Unchecked_Conversion (Cake.U64, System.Address);

   type Fd_Entry is record
      Valid : Boolean;
      Ino   : Cake.FS.Inode_Id;
      Fs    : Fs_Kind;
      Pos   : Cake.U64;
   end record;

   type Fd_Table is array (0 .. 15) of Fd_Entry;

   Root_Fs    : Cake.FS.Fs_Handle;
   Sysroot_Fs : Cake.FS.Fs_Handle;

   function Alloc_Fd (Fds : in out Fd_Table) return Integer is
   begin
      for I in 0 .. 15 loop
         if not Fds (I).Valid then
            return I;
         end if;
      end loop;
      return -1;
   end Alloc_Fd;

   procedure Serial_Put (Ch : Character) is
   begin
      CPU.Outb (16#3F8#, Character'Pos (Ch));
   end Serial_Put;

   procedure Handle (F : access Cake.Arch.Exceptions.Frame) is
      Fds : Fd_Table;
      Initialized : Boolean := False;
      Nr  : constant U64 := F.Rax;
      Fd  : constant U64 := F.Rdi;
      Buf : constant U64 := F.Rsi;
      Len : constant U64 := F.Rdx;
      P   : U64;
   begin
      if Root_Fs.Kind = Cake.FS.Fs_None then
         Root_Fs := Cake.FS.Mount_Cake (Cake.Initrd.Data'Address, Cake.Initrd.Size);
      end if;

      if Sysroot_Fs.Kind = Cake.FS.Fs_None then
         Sysroot_Fs := Cake.FS.Mount_Fat32 (Cake.Sysroot.Data'Address, Cake.Sysroot.Size);
      end if;

      if not Initialized then
         for I in 0 .. 15 loop
            Fds (I).Valid := False;
            Fds (I).Pos := 0;
         end loop;
         Initialized := True;
      end if;

      case Nr is
         when 1 =>
            if Fd /= 1 or else Len > 4096 then
               F.Rax := U64'Last;
               return;
            end if;
            for I in U64 range 0 .. Len - 1 loop
               P := MMU.Translate (CPU.Get_Cr3, Buf + I);
               exit when P = 0;
               declare
                  Ch : constant U8 := As_Byte (To_Addr (Direct_Map + P)).all;
               begin
                  Serial_Put (Character'Val (Natural (Ch)));
               end;
            end loop;
            F.Rax := Len;

         when Sys_Open =>
            declare
               Name_Buf : constant Cake.U64 := F.Rdi;
               Name_Len : constant Cake.U64 := F.Rsi;
               Name : String (1 .. 56) := (others => Character'Val (0));
               Fd_I : Integer;
               S : Cake.FS.Stat;
               Ino : Cake.FS.Inode_Id;
            begin
               if Name_Len > 56 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               for I in Cake.U64 range 0 .. Name_Len - 1 loop
                  declare
                     P2 : constant Cake.U64 := MMU.Translate (CPU.Get_Cr3, Name_Buf + I);
                  begin
                     if P2 = 0 then
                        F.Rax := Cake.U64'Last;
                        return;
                     end if;
                     Name (Natural (I + 1)) := Character'Val (As_Byte (To_Addr (Cake.Direct_Map + P2)).all);
                  end;
               end loop;
               
               -- Önce FAT32'ye bak
               Ino := Cake.FS.Lookup (Sysroot_Fs, Name (1 .. Natural (Name_Len)), S);
               if Ino /= Cake.FS.No_Inode then
                  Fd_I := Alloc_Fd (Fds);
                  if Fd_I < 0 then
                     F.Rax := Cake.U64'Last;
                     return;
                  end if;
                  Fds (Fd_I).Valid := True;
                  Fds (Fd_I).Ino := Ino;
                  Fds (Fd_I).Fs := Fs_Fat32;
                  Fds (Fd_I).Pos := 0;
                  F.Rax := Cake.U64 (Fd_I);
                  return;
               end if;
               
               -- Bulamazsa CAKEFS'e bak
               Ino := Cake.FS.Lookup (Root_Fs, Name (1 .. Natural (Name_Len)), S);
               if Ino = Cake.FS.No_Inode then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               Fd_I := Alloc_Fd (Fds);
               if Fd_I < 0 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               Fds (Fd_I).Valid := True;
               Fds (Fd_I).Ino := Ino;
               Fds (Fd_I).Fs := Fs_Cake;
               Fds (Fd_I).Pos := 0;
               F.Rax := Cake.U64 (Fd_I);
            end;

         when Sys_Read =>
            declare
               Fd_I   : constant Integer := Integer (F.Rdi);
               Buf2   : constant Cake.U64 := F.Rsi;
               Len2   : constant Cake.U64 := F.Rdx;
               P2     : Cake.U64;
               R      : Cake.FS.Read_Result;
            begin
               if Fd_I < 0 or else Fd_I > 15 or else not Fds (Fd_I).Valid then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               P2 := MMU.Translate (CPU.Get_Cr3, Buf2);
               if P2 = 0 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               
               if Fds (Fd_I).Fs = Fs_Fat32 then
                  R := Cake.FS.Read (Sysroot_Fs, Fds (Fd_I).Ino, Fds (Fd_I).Pos,
                                     To_Addr (Cake.Direct_Map + P2), Len2);
               else
                  R := Cake.FS.Read (Root_Fs, Fds (Fd_I).Ino, Fds (Fd_I).Pos,
                                     To_Addr (Cake.Direct_Map + P2), Len2);
               end if;
               
               if not R.Ok then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               Fds (Fd_I).Pos := Fds (Fd_I).Pos + R.Len;
               F.Rax := R.Len;
            end;

         when Sys_Close =>
            declare
               Fd_I : constant Integer := Integer (F.Rdi);
            begin
               if Fd_I < 0 or else Fd_I > 15 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               Fds (Fd_I).Valid := False;
               F.Rax := 0;
            end;

         when Sys_Stat =>
            declare
               Name_Buf : constant Cake.U64 := F.Rdi;
               Name_Len : constant Cake.U64 := F.Rsi;
               Size_Ptr : constant Cake.U64 := F.Rdx;
               Name : String (1 .. 56) := (others => Character'Val (0));
               S : Cake.FS.Stat;
               Ino : Cake.FS.Inode_Id;
               P2 : Cake.U64;
            begin
               if Name_Len > 56 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               for I in Cake.U64 range 0 .. Name_Len - 1 loop
                  declare
                     P3 : constant Cake.U64 := MMU.Translate (CPU.Get_Cr3, Name_Buf + I);
                  begin
                     if P3 = 0 then
                        F.Rax := Cake.U64'Last;
                        return;
                     end if;
                     Name (Natural (I + 1)) := Character'Val (As_Byte (To_Addr (Cake.Direct_Map + P3)).all);
                  end;
               end loop;
               
               Ino := Cake.FS.Lookup (Sysroot_Fs, Name (1 .. Natural (Name_Len)), S);
               if Ino = Cake.FS.No_Inode then
                  Ino := Cake.FS.Lookup (Root_Fs, Name (1 .. Natural (Name_Len)), S);
               end if;
               
               if Ino = Cake.FS.No_Inode then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               P2 := MMU.Translate (CPU.Get_Cr3, Size_Ptr);
               if P2 = 0 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               As_U64 (To_Addr (Cake.Direct_Map + P2)).all := S.Size;
               F.Rax := 0;
            end;

         when Sys_Exec =>
            Debug.Put ("exec syscall: ");
            declare
               Name_Buf : constant Cake.U64 := F.Rdi;
               Name_Len : constant Cake.U64 := F.Rsi;
               Name : String (1 .. 56) := (others => Character'Val (0));
               S : Cake.FS.Stat;
               Ino : Cake.FS.Inode_Id;
               R : Cake.FS.Read_Result;
               Img : Cake.Exec.Image;
               Target_Fs : Fs_Handle;
            begin
               if Name_Len > 56 then
                  Debug.Line ("isim cok uzun");
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               for I in Cake.U64 range 0 .. Name_Len - 1 loop
                  declare
                     P2 : constant Cake.U64 := MMU.Translate (CPU.Get_Cr3, Name_Buf + I);
                  begin
                     if P2 = 0 then
                        F.Rax := Cake.U64'Last;
                        return;
                     end if;
                     Name (Natural (I + 1)) := Character'Val (As_Byte (To_Addr (Cake.Direct_Map + P2)).all);
                  end;
               end loop;
               Debug.Put ("isim: ");
               Debug.Line (Name (1 .. Natural (Name_Len)));
               
               -- Önce FAT32'ye bak
               Ino := Cake.FS.Lookup (Sysroot_Fs, Name (1 .. Natural (Name_Len)), S);
               if Ino /= Cake.FS.No_Inode then
                  Target_Fs := Sysroot_Fs;
               else
                  Ino := Cake.FS.Lookup (Root_Fs, Name (1 .. Natural (Name_Len)), S);
                  if Ino = Cake.FS.No_Inode then
                     Debug.Line ("dosya bulunamadi");
                     F.Rax := Cake.U64'Last;
                     return;
                  end if;
                  Target_Fs := Root_Fs;
               end if;
               
               Debug.Put ("ino: ");
               Debug.Dec (Cake.U64 (Ino));
               Debug.Put (" size: ");
               Debug.Dec (S.Size);
               Debug.Line ("");
               declare
                  Buf : Cake.Bytes (0 .. Natural (S.Size - 1));
               begin
                  R := Cake.FS.Read (Target_Fs, Ino, 0, Buf'Address, S.Size);
                  if not R.Ok or else R.Len /= S.Size then
                     Debug.Line ("okuma hatasi");
                     F.Rax := Cake.U64'Last;
                     return;
                  end if;
                  Img := Cake.Exec.Load (Buf'Address, S.Size);
                  if not Img.Ok then
                     Debug.Line ("exec load hatasi");
                     F.Rax := Cake.U64'Last;
                     return;
                  end if;
                  Debug.Line ("exec basarili, ring3'e gecis");
                  Cake.Exec.Enter (Img);
               end;
            end;

         when Sys_Readdir =>
            F.Rax := Cake.U64'Last;

         when Sys_Getcwd =>
            declare
               Buf : constant Cake.U64 := F.Rdi;
               Max : constant Cake.U64 := F.Rsi;
               P : Cake.U64;
            begin
               if Max < 2 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               P := MMU.Translate (CPU.Get_Cr3, Buf);
               if P = 0 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               As_Byte (To_Addr (Cake.Direct_Map + P)).all := Character'Pos ('/');
               As_Byte (To_Addr (Cake.Direct_Map + P + 1)).all := 0;
               F.Rax := 0;
            end;

         when 60 =>
            Debug.Put ("user exit kod=");
            Debug.Dec (F.Rdi);
            Debug.Line ("");
            loop
               CPU.Hlt;
            end loop;

         when others =>
            Debug.Put ("bilinmeyen syscall ");
            Debug.Dec (Nr);
            Debug.Line ("");
            F.Rax := U64'Last;
      end case;
   end Handle;
end Cake.Syscall;
