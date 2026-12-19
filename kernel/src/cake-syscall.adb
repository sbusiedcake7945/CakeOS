with Cake.FS.Devfs;
with Cake.Drivers.Vfb;
with System.Machine_Code;
with System;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;
with Cake.Arch.CPU;
with Cake.Arch.MMU;
with Cake.Arch.Exceptions;
with Cake.Debug;
with Cake.FS; use Cake.FS;
with Cake.Exec;
with Cake.MM.Physical;
with Cake.Arch.ATA;
with Cake.Proc;
with Cake.Crypto;
with Cake.Arch.VGA;
with Cake.Arch.PS2;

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
   function To_U64 is new Ada.Unchecked_Conversion (System.Address, Cake.U64);

   Pipe_Cap : constant := 8192;

   type Fd_Kind is (Fd_Free, Fd_Console, Fd_File, Fd_Pipe);

   type Fd_Entry is record
      Kind  : Fd_Kind;
      Ino   : Cake.FS.Inode_Id;
      Pos   : Cake.U64;
      Size  : Cake.U64;
      Pipe  : Integer;
      Wr    : Boolean;
      Dirty : Boolean;
   end record;

   type Fd_Table is array (0 .. 15) of Fd_Entry;

   Raw_Mode  : array (0 .. Cake.Proc.Max_Procs - 1) of Boolean;
   Echo_Mode : array (0 .. Cake.Proc.Max_Procs - 1) of Boolean;

   type Pipe_Rec is record
      Used : Boolean;
      Len  : Cake.U64;
      Rd   : Cake.U64;
      Data : Cake.Bytes (0 .. Pipe_Cap - 1);
   end record;

   Fds        : array (0 .. Cake.Proc.Max_Procs - 1) of Fd_Table;
   Pipes      : array (0 .. 3) of Pipe_Rec;
   Fds_Init   : Boolean := False;
   Console_Echo : Boolean := True;
   Sysroot_Fs : Cake.FS.Fs_Handle;

   type Cwd_Rec is record
      Buf : String (1 .. 96);
      Len : Natural;
   end record;

   Cwds : array (0 .. Cake.Proc.Max_Procs - 1) of Cwd_Rec;

   Empty_Fd : constant Fd_Entry :=
     (Kind => Fd_Free, Ino => Cake.FS.No_Inode, Pos => 0, Size => 0,
      Pipe => -1, Wr => False, Dirty => False);

   Console_Fd : constant Fd_Entry :=
     (Kind => Fd_Console, Ino => Cake.FS.No_Inode, Pos => 0, Size => 0,
      Pipe => -1, Wr => False, Dirty => False);

   function Alloc_Fd return Integer is
      Pslot : constant Integer := Cake.Proc.Current_Index;
   begin
      for I in 3 .. 12 loop
         if Fds (Pslot) (I).Kind = Fd_Free then
            return I;
         end if;
      end loop;
      return -1;
   end Alloc_Fd;

   procedure Serial_Put (Ch : Character) is
   begin
      CPU.Outb (16#3F8#, Character'Pos (Ch));
      Cake.Arch.VGA.Put (Ch);
   end Serial_Put;

   procedure Ensure_Root is
   begin
      if Sysroot_Fs.Kind = Cake.FS.Fs_None and then Cake.FS.Sysroot_Size > 0 then
         Sysroot_Fs := Cake.FS.Mount_Auto (Cake.FS.Sysroot_Addr, Cake.FS.Sysroot_Size);
         Debug.Put ("root: / -> sysroot, result=");
         Debug.Dec (Cake.U64 (Fs_Kind'Pos (Sysroot_Fs.Kind)));
         Debug.Line ("");
      end if;
   end Ensure_Root;
   
   procedure Flush_Root is
      Total : Cake.U32;
      Done  : Cake.U32 := 0;
      Chunk : Cake.U32;
      Base  : Cake.U64;
   begin
      if not Cake.Arch.ATA.Present then
         Debug.Line ("flush: ATA is not present, skipped");
         return;
      end if;
      if Cake.FS.Sysroot_Size = 0 then
         Debug.Line ("flush: sysroot is empty, skipped");
         return;
      end if;
      if Sysroot_Fs.Kind = Cake.FS.Fs_Ext4 then
         Cake.FS.Ext4_Flush_Dirty;
         return;
      end if;
      Total := Cake.U32 (Cake.FS.Sysroot_Size / 512);
      Base := To_U64 (Cake.FS.Sysroot_Addr);
      Debug.Put ("flush: ");
      Debug.Dec (Cake.U64 (Total));
      Debug.Line (" writing sector");
      while Done < Total loop
         if Total - Done < 255 then
            Chunk := Total - Done;
         else
            Chunk := 255;
         end if;
         Cake.Arch.ATA.Write_Sectors (Done, Cake.U8 (Chunk),
                                      To_Addr (Base + Cake.U64 (Done) * 512));
         Done := Done + Chunk;
      end loop;
      Debug.Line ("flush: ok");
   end Flush_Root;

   procedure Read_User_Str (Addr : Cake.U64; Len : Cake.U64;
                            Buf : out String; N : out Natural)
   is
      P2 : Cake.U64;
   begin
      Buf := (others => Character'Val (0));
      N := 0;
      if Len = 0 or else Len > 56 then
         return;
      end if;
      for I in Cake.U64 range 0 .. Len - 1 loop
         P2 := MMU.Translate (CPU.Get_Cr3, Addr + I);
         if P2 = 0 then
            N := 0;
            return;
         end if;
         Buf (Natural (I + 1)) :=
           Character'Val (As_Byte (To_Addr (Cake.Direct_Map + P2)).all);
      end loop;
      N := Natural (Len);
   end Read_User_Str;

   procedure Normalize (Src : String; Slen : Natural;
                        Dst : out String; Dlen : out Natural)
   is
      K     : Natural := 0;
      I     : Natural := 1;
      Start : Natural;
      Clen  : Natural;
   begin
      Dst := (others => ' ');
      while I <= Slen loop
         while I <= Slen and then Src (I) = '/' loop
            I := I + 1;
         end loop;
         exit when I > Slen;
         Start := I;
         while I <= Slen and then Src (I) /= '/' loop
            I := I + 1;
         end loop;
         Clen := I - Start;
         if Clen = 1 and then Src (Start) = '.' then
            null;
         elsif Clen = 2 and then Src (Start) = '.'
           and then Src (Start + 1) = '.'
         then
            while K > 0 and then Dst (K) /= '/' loop
               K := K - 1;
            end loop;
            if K > 0 then
               K := K - 1;
            end if;
         else
            if K < Dst'Length then
               K := K + 1;
               Dst (K) := '/';
            end if;
            for J in 0 .. Clen - 1 loop
               exit when K >= Dst'Length;
               K := K + 1;
               Dst (K) := Src (Start + J);
            end loop;
         end if;
      end loop;
      if K = 0 then
         Dst (1) := '/';
         K := 1;
      end if;
      Dlen := K;
   end Normalize;

   procedure Make_Abs (Name : String; Nlen : Natural;
                       Pth : out String; Alen : out Natural)
   is
      Raw : String (1 .. 96) := (others => ' ');
      K   : Natural := 0;
      C   : Cwd_Rec renames Cwds (Cake.Proc.Current_Index);
   begin
      if Nlen > 0 and then Name (1) = '/' then
         for I in 1 .. Nlen loop
            exit when K >= Raw'Length;
            K := K + 1;
            Raw (K) := Name (I);
         end loop;
      else
         for I in 1 .. C.Len loop
            exit when K >= Raw'Length;
            K := K + 1;
            Raw (K) := C.Buf (I);
         end loop;
         if Nlen > 0 then
            if K = 0 or else Raw (K) /= '/' then
               if K < Raw'Length then
                  K := K + 1;
                  Raw (K) := '/';
               end if;
            end if;
            for I in 1 .. Nlen loop
               exit when K >= Raw'Length;
               K := K + 1;
               Raw (K) := Name (I);
            end loop;
         end if;
      end if;
      Normalize (Raw, K, Pth, Alen);
   end Make_Abs;

   PERM_X : constant Cake.U32 := 1;
   PERM_W : constant Cake.U32 := 2;
   PERM_R : constant Cake.U32 := 4;

   function Perm_Check (S : Cake.FS.Stat; Need : Cake.U32) return Boolean is
      Uid  : constant Cake.U32 := Cake.Proc.Current_Uid;
      Gid  : constant Cake.U32 := Cake.Proc.Current_Gid;
      Bits : Cake.U32;
   begin
      if Uid = 0 then
         return True;
      end if;
      if Uid = S.Uid then
         Bits := (S.Perm / 64) mod 8;
      elsif Gid = S.Gid then
         Bits := (S.Perm / 8) mod 8;
      else
         Bits := S.Perm mod 8;
      end if;
      return (Bits and Need) = Need;
   end Perm_Check;

   function Parent_Writable (Pth : String; Alen : Natural) return Boolean is
      Last : Natural := 0;
      PS   : Cake.FS.Stat;
      PIno : Cake.FS.Inode_Id;
   begin
      if Alen >= 4
        and then Pth (Pth'First .. Pth'First + 3) = "/tmp"
        and then (Alen = 4 or else Pth (Pth'First + 4) = '/')
      then
         return True;
      end if;
      for I in reverse 1 .. Alen loop
         if Pth (I) = '/' then
            Last := I;
            exit;
         end if;
      end loop;
      if Last <= 1 then
         PIno := Cake.FS.Lookup (Sysroot_Fs, "/", PS);
      else
         PIno := Cake.FS.Lookup (Sysroot_Fs, Pth (1 .. Last - 1), PS);
      end if;
      if PIno = Cake.FS.No_Inode then
         return False;
      end if;
      return Perm_Check (PS, PERM_W);
   end Parent_Writable;

   procedure Handle (F  : access Cake.Arch.Exceptions.Frame;
                     SP : in out Cake.U64)
   is
      Nr  : constant U64 := F.Rax;
      Fd  : constant U64 := F.Rdi;
      Buf : constant U64 := F.Rsi;
      Len : constant U64 := F.Rdx;
      Pslot : constant Integer := Cake.Proc.Current_Index;
   begin
      -- Debug.Put ("syscall nr=");
      -- Debug.Dec (Nr);
      -- Debug.Line ("");
      Ensure_Root;

      if not Fds_Init then
         for P in 0 .. Cake.Proc.Max_Procs - 1 loop
            for I in 0 .. 15 loop
               Fds (P) (I) := Empty_Fd;
            end loop;
            Fds (P) (0) := Console_Fd;
            Fds (P) (1) := Console_Fd;
            Fds (P) (2) := Console_Fd;
            Cwds (P).Buf := (others => ' ');
            Cwds (P).Buf (1) := '/';
            Cwds (P).Len := 1;
            Raw_Mode (P) := False;
            Echo_Mode (P) := True;
         end loop;
         for I in 0 .. 3 loop
            Pipes (I).Used := False;
            Pipes (I).Len := 0;
            Pipes (I).Rd := 0;
         end loop;
         Fds_Init := True;
      end if;

      case Nr is
         when 1 =>
            declare
               Fd_I : constant Integer := Integer (Fd);
            begin
               if Fd_I < 0 or else Fd_I > 15
                 or else Fds (Pslot) (Fd_I).Kind = Fd_Free
               then
                  F.Rax := U64'Last;
                  return;
               end if;
               case Fds (Pslot) (Fd_I).Kind is
                  when Fd_Console =>
                                    declare
                                       Off : Cake.U64 := 0;
                                       P2  : Cake.U64;
                                       Ch  : Character;
                                    begin
                                       while Off < F.Rdx loop
                                          P2 := MMU.Translate (CPU.Get_Cr3, F.Rsi + Off);
                                          exit when P2 = 0;
                                          Ch := Character'Val
                                            (Natural (As_Byte (To_Addr (Cake.Direct_Map + P2)).all));
                                          Serial_Put (Ch);
                                          Debug.Con (Ch);
                                          Off := Off + 1;
                                       end loop;
                                       F.Rax := Off;
                                    end;
                  when Fd_File =>
                     declare
                        R     : Cake.FS.Read_Result;
                        Off   : Cake.U64 := 0;
                        Total : Cake.U64 := 0;
                        P2    : Cake.U64;
                        Chunk : Cake.U64;
                     begin
                        while Off < Len loop
                           P2 := MMU.Translate (CPU.Get_Cr3, Buf + Off);
                           exit when P2 = 0;
                           Chunk := Cake.U64'Min (Len - Off,
                                                  Cake.Page_Size - (P2 and 4095));
                           R := Cake.FS.Write (Sysroot_Fs, Fds (Pslot) (Fd_I).Ino,
                                               Fds (Pslot) (Fd_I).Pos,
                                               To_Addr (Cake.Direct_Map + P2), Chunk);
                           exit when not R.Ok or else R.Len = 0;
                           Fds (Pslot) (Fd_I).Pos := Fds (Pslot) (Fd_I).Pos + R.Len;
                           if Fds (Pslot) (Fd_I).Pos > Fds (Pslot) (Fd_I).Size then
                              Fds (Pslot) (Fd_I).Size := Fds (Pslot) (Fd_I).Pos;
                           end if;
                           Total := Total + R.Len;
                           Off := Off + R.Len;
                           exit when R.Len < Chunk;
                        end loop;
                        if Total > 0 then
                           Fds (Pslot) (Fd_I).Dirty := True;
                        end if;
                        F.Rax := Total;
                     end;
                  when Fd_Pipe =>
                     if not Fds (Pslot) (Fd_I).Wr then
                        F.Rax := U64'Last;
                        return;
                     end if;
                     declare
                        Pi    : constant Integer := Fds (Pslot) (Fd_I).Pipe;
                        Off   : Cake.U64 := 0;
                        Total : Cake.U64 := 0;
                        P2    : Cake.U64;
                        Chunk : Cake.U64;
                     begin
                        while Off < Len and then Pipes (Pi).Len < Pipe_Cap loop
                           P2 := MMU.Translate (CPU.Get_Cr3, Buf + Off);
                           exit when P2 = 0;
                           Chunk := Cake.U64'Min (Len - Off,
                                                  Cake.Page_Size - (P2 and 4095));
                           Chunk := Cake.U64'Min (Chunk, Pipe_Cap - Pipes (Pi).Len);
                           for K in Cake.U64 range 0 .. Chunk - 1 loop
                              Pipes (Pi).Data (Natural (Pipes (Pi).Len)) :=
                                As_Byte (To_Addr (Cake.Direct_Map + P2 + K)).all;
                              Pipes (Pi).Len := Pipes (Pi).Len + 1;
                           end loop;
                           Total := Total + Chunk;
                           Off := Off + Chunk;
                        end loop;
                        F.Rax := Total;
                     end;
                  when Fd_Free =>
                     F.Rax := U64'Last;
               end case;
            end;

         when Sys_Open =>
            declare
               Name : String (1 .. 56);
               Nlen : Natural;
               Pth  : String (1 .. 96);
               Alen : Natural;
               S    : Cake.FS.Stat;
               Ino  : Cake.FS.Inode_Id;
               Fd_I : Integer;
            begin
               Read_User_Str (F.Rdi, F.Rsi, Name, Nlen);
               if Nlen = 0 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               Make_Abs (Name (1 .. Nlen), Nlen, Pth, Alen);
               Ino := Cake.FS.Lookup (Sysroot_Fs, Pth (1 .. Alen), S);
               if Ino = Cake.FS.No_Inode then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               if not Perm_Check (S, PERM_R) then
                  F.Rax := Cake.U64'Last - 1;
                  return;
               end if;
               Fd_I := Alloc_Fd;
               if Fd_I < 0 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               if Ino = Cake.FS.Devfs.Tty_Ino then
                  Fds (Pslot) (Fd_I) := (Kind => Fd_Console,
                                 Ino => Cake.FS.No_Inode, Pos => 0, Size => 0,
                                 Pipe => -1, Wr => False, Dirty => False);
               else
                  Fds (Pslot) (Fd_I) := (Kind => Fd_File, Ino => Ino, Pos => 0,
                                 Size => S.Size, Pipe => -1, Wr => False,
                                 Dirty => False);
               end if;
               F.Rax := Cake.U64 (Fd_I);
            end;
         when 16 =>
            declare
               Fd_I : constant Integer := Integer (F.Rdi);
               Cmd  : constant Cake.U64 := F.Rsi;
               Arg  : constant Cake.U64 := F.Rdx;
               procedure W16 (Off : Cake.U64; V : Cake.U64) is
                  Q : Cake.U64;
               begin
                  for K in 0 .. 1 loop
                     Q := MMU.Translate (CPU.Get_Cr3, Arg + Off + Cake.U64 (K));
                     if Q /= 0 then
                        As_Byte (To_Addr (Cake.Direct_Map + Q)).all :=
                          Cake.U8 (Shift_Right (V, Natural (K) * 8) and 16#FF#);
                     end if;
                  end loop;
               end W16;
               procedure W32 (Off : Cake.U64; V : Cake.U64) is
                  Q : Cake.U64;
               begin
                  for K in 0 .. 3 loop
                     Q := MMU.Translate (CPU.Get_Cr3, Arg + Off + Cake.U64 (K));
                     if Q /= 0 then
                        As_Byte (To_Addr (Cake.Direct_Map + Q)).all :=
                          Cake.U8 (Shift_Right (V, Natural (K) * 8) and 16#FF#);
                     end if;
                  end loop;
               end W32;
            begin
               if Fd_I < 0 or else Fd_I > 15
                 or else Fds (Pslot) (Fd_I).Kind = Fd_Free
               then
                  F.Rax := U64'Last;
                  return;
               end if;
               case Fds (Pslot) (Fd_I).Kind is
                  when Fd_Console =>
                     if Cmd = 16#5413# then
                        W16 (0, Cake.Drivers.Vfb.Row_Count);
                        W16 (2, Cake.Drivers.Vfb.Col_Count);
                        W16 (4, 0);
                        W16 (6, 0);
                        F.Rax := 0;
                     else
                        F.Rax := U64'Last;
                     end if;
                  when Fd_File =>
                     if Cake.FS.Devfs.Is_Fb (Fds (Pslot) (Fd_I).Ino)
                       and then Cmd = 16#4600#
                     then
                        W32 (0, Cake.Drivers.Vfb.Width);
                        W32 (4, Cake.Drivers.Vfb.Height);
                        W32 (8, Cake.U64 (Cake.Drivers.Vfb.Bpp));
                        W32 (12, Cake.Drivers.Vfb.Pitch);
                        F.Rax := 0;
                     else
                        F.Rax := U64'Last;
                     end if;
                  when others =>
                     F.Rax := U64'Last;
               end case;
            end;

         when Sys_Read =>
               declare
                  Fd_I : constant Integer := Integer (F.Rdi);
               begin
                  if Fd_I < 0 or else Fd_I > 15
                    or else Fds (Pslot) (Fd_I).Kind = Fd_Free
                  then
                     F.Rax := Cake.U64'Last;
                     return;
                  end if;
                  case Fds (Pslot) (Fd_I).Kind is
                     when Fd_Console =>
                        declare
                           Buf_A : constant Cake.U64 := F.Rsi;
                           Max_L : constant Cake.U64 := F.Rdx;
                           Count : Cake.U64 := 0;
                           Ch    : Cake.U8;
                           P2    : Cake.U64;
                        begin
                           if Raw_Mode (Pslot) then
                              loop
                                 exit when Cake.Arch.PS2.Pop (Ch);
                                 Cake.Proc.Sleep_Chan (Cake.Arch.PS2.Kbd_Chan);
                              end loop;
                              P2 := MMU.Translate (CPU.Get_Cr3, Buf_A);
                              if P2 /= 0 then
                                 As_Byte (To_Addr (Cake.Direct_Map + P2)).all := Ch;
                                 Count := 1;
                              end if;
                              F.Rax := Count;
                              return;
                           end if;
                           loop
                              loop
                                 exit when Cake.Arch.PS2.Pop (Ch);
                                 Cake.Proc.Sleep_Chan (Cake.Arch.PS2.Kbd_Chan);
                              end loop;
                              if Ch = 13 then
                                 Ch := 10;
                              end if;
                              if Ch = 10 then
                                 Serial_Put (ASCII.LF); Debug.Con (ASCII.LF);
                                 P2 := MMU.Translate (CPU.Get_Cr3, Buf_A + Count);
                                 if P2 /= 0 then
                                    As_Byte (To_Addr (Cake.Direct_Map + P2)).all := Ch;
                                    Count := Count + 1;
                                 end if;
                                 exit;
                              elsif Ch = 4 then
                                 if Count = 0 then
                                    F.Rax := 0;
                                    return;
                                 end if;
                              elsif Ch = 8 then
                                 if Count > 0 then
                                    Count := Count - 1;
                                    if Echo_Mode (Pslot) then
                                       Serial_Put (ASCII.BS); Debug.Con (ASCII.BS);
                                       Serial_Put (' '); Debug.Con (' ');
                                       Serial_Put (ASCII.BS); Debug.Con (ASCII.BS);
                                    end if;
                                 end if;
                              elsif Ch >= 32 and then Ch < 127 and then Count < Max_L then
                                 P2 := MMU.Translate (CPU.Get_Cr3, Buf_A + Count);
                                 if P2 /= 0 then
                                    As_Byte (To_Addr (Cake.Direct_Map + P2)).all := Ch;
                                    Count := Count + 1;
                                    if Echo_Mode (Pslot) then
                                       Serial_Put (Character'Val (Natural (Ch))); Debug.Con (Character'Val (Natural (Ch)));
                                    end if;
                                 end if;
                              end if;
                           end loop;
                           F.Rax := Count;
                        end;
                     when Fd_File =>
                        declare
                           R     : Cake.FS.Read_Result;
                           Off   : Cake.U64 := 0;
                           Total : Cake.U64 := 0;
                           P2    : Cake.U64;
                           Chunk : Cake.U64;
                        begin
                           while Off < F.Rdx loop
                              P2 := MMU.Translate (CPU.Get_Cr3, F.Rsi + Off);
                              exit when P2 = 0;
                              Chunk := Cake.U64'Min (F.Rdx - Off,
                                                     Cake.Page_Size - (P2 and 4095));
                              R := Cake.FS.Read (Sysroot_Fs, Fds (Pslot) (Fd_I).Ino,
                                                 Fds (Pslot) (Fd_I).Pos,
                                                 To_Addr (Cake.Direct_Map + P2), Chunk);
                              exit when not R.Ok or else R.Len = 0;
                              Fds (Pslot) (Fd_I).Pos := Fds (Pslot) (Fd_I).Pos + R.Len;
                              Total := Total + R.Len;
                              Off := Off + R.Len;
                              exit when R.Len < Chunk;
                           end loop;
                           F.Rax := Total;
                        end;
                     when Fd_Pipe =>
                        if Fds (Pslot) (Fd_I).Wr then
                           F.Rax := Cake.U64'Last;
                           return;
                        end if;
                        declare
                           Pi    : constant Integer := Fds (Pslot) (Fd_I).Pipe;
                           Off   : Cake.U64 := 0;
                           Total : Cake.U64 := 0;
                           P2    : Cake.U64;
                           Chunk : Cake.U64;
                           Avail : Cake.U64;
                        begin
                           while Off < F.Rdx
                             and then Pipes (Pi).Rd < Pipes (Pi).Len
                           loop
                              P2 := MMU.Translate (CPU.Get_Cr3, F.Rsi + Off);
                              exit when P2 = 0;
                              Avail := Pipes (Pi).Len - Pipes (Pi).Rd;
                              Chunk := Cake.U64'Min (F.Rdx - Off,
                                                     Cake.Page_Size - (P2 and 4095));
                              Chunk := Cake.U64'Min (Chunk, Avail);
                              for K in Cake.U64 range 0 .. Chunk - 1 loop
                                 As_Byte (To_Addr (Cake.Direct_Map + P2 + K)).all :=
                                   Pipes (Pi).Data (Natural (Pipes (Pi).Rd));
                                 Pipes (Pi).Rd := Pipes (Pi).Rd + 1;
                              end loop;
                              Total := Total + Chunk;
                              Off := Off + Chunk;
                           end loop;
                           F.Rax := Total;
                        end;
                     when Fd_Free =>
                        F.Rax := Cake.U64'Last;
                  end case;
               end;

         when Sys_Close =>
            declare
               Fd_I : constant Integer := Integer (F.Rdi);
               Old  : Fd_Entry;
            begin
               if Fd_I < 0 or else Fd_I > 15 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               Old := Fds (Pslot) (Fd_I);
               Fds (Pslot) (Fd_I) := Empty_Fd;
               if Old.Kind = Fd_File and then Old.Dirty then
                  Flush_Root;
               end if;
               if Old.Kind = Fd_Pipe and then not Old.Wr then
                  Pipes (Old.Pipe).Used := False;
                  Pipes (Old.Pipe).Len  := 0;
                  Pipes (Old.Pipe).Rd   := 0;
               end if;
               F.Rax := 0;
            end;

         when Sys_Stat =>
            declare
               Name : String (1 .. 56);
               Nlen : Natural;
               Pth  : String (1 .. 96);
               Alen : Natural;
               S    : Cake.FS.Stat;
               Ino  : Cake.FS.Inode_Id;
               P2   : Cake.U64;
            begin
               Read_User_Str (F.Rdi, F.Rsi, Name, Nlen);
               if Nlen = 0 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               Make_Abs (Name (1 .. Nlen), Nlen, Pth, Alen);
               Ino := Cake.FS.Lookup (Sysroot_Fs, Pth (1 .. Alen), S);
               if Ino = Cake.FS.No_Inode then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               P2 := MMU.Translate (CPU.Get_Cr3, F.Rdx);
               if P2 = 0 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               As_U64 (To_Addr (Cake.Direct_Map + P2)).all := S.Size;
               F.Rax := 0;
            end;

         when Sys_Exec | 28 =>
            declare
               Name      : String (1 .. 56);
               Nlen      : Natural;
               Pth       : String (1 .. 96);
               Alen      : Natural;
               S         : Cake.FS.Stat;
               Ino       : Cake.FS.Inode_Id;
               R         : Cake.FS.Read_Result;
               Img       : Cake.Exec.Image;
               Child_Pid : Cake.U64;
               Child_Idx : Integer;
               Cur_Idx   : Integer;
            begin
               Read_User_Str (F.Rdi, F.Rsi, Name, Nlen);
               if Nlen = 0 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               Make_Abs (Name (1 .. Nlen), Nlen, Pth, Alen);
               Ino := Cake.FS.Lookup (Sysroot_Fs, Pth (1 .. Alen), S);
               if Ino = Cake.FS.No_Inode then
                  Debug.Line ("file not found");
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               if not Perm_Check (S, PERM_R + PERM_X) then
                  Debug.Line ("permission denied: unable to run");
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               declare
                  B : Cake.Bytes (0 .. Natural (S.Size - 1));
               begin
                  R := Cake.FS.Read (Sysroot_Fs, Ino, 0, B'Address, S.Size);
                  if not R.Ok or else R.Len /= S.Size then
                     Debug.Line ("read error");
                     F.Rax := Cake.U64'Last;
                     return;
                  end if;
                  Img := Cake.Exec.Load (B'Address, S.Size);
                  if not Img.Ok then
                     F.Rax := Cake.U64'Last;
                     return;
                  end if;
                  Child_Pid := Cake.Proc.Create (Cake.Proc.Current_Pid, Img.Root);
                  Child_Idx := Cake.Proc.Find (Child_Pid);
                  if Child_Pid = 0 or else Child_Idx < 0 then
                     F.Rax := Cake.U64'Last;
                     return;
                  end if;
                  Fds (Child_Idx) := Fds (Pslot);
                  Cwds (Child_Idx) := Cwds (Pslot);
                  Cake.Proc.Set_Creds (Child_Idx, Cake.Proc.Current_Uid, Cake.Proc.Current_Gid);
                  declare
                     Bs : Natural := 1;
                  begin
                     for J in 1 .. Alen loop
                        if Pth (J) = '/' then
                           Bs := J + 1;
                        end if;
                     end loop;
                     if Bs <= Alen then
                        Cake.Proc.Set_Name (Child_Idx, Pth (Bs .. Alen));
                     end if;
                  end;
                  declare
                     Arg_Stack : U64 := Img.Sp;
                     Argc      : Natural := 0;
                     Argv_Ptrs : array (0 .. 15) of U64;
                     User_Argv : constant U64 := F.Rdx;
                     P_Addr    : U64;
                     Ch        : U8;
                     Str_Len   : U64;
                  begin
                     if User_Argv /= 0 then
                        for I in 0 .. 15 loop
                           P_Addr := MMU.Translate (CPU.Get_Cr3, User_Argv + U64 (I) * 8);
                           exit when P_Addr = 0;
                           declare
                              Ptr : constant U64 :=
                                U64 (As_Byte (To_Addr (Direct_Map + P_Addr)).all) or
                                Shift_Left (U64 (As_Byte (To_Addr (Direct_Map + P_Addr + 1)).all), 8) or
                                Shift_Left (U64 (As_Byte (To_Addr (Direct_Map + P_Addr + 2)).all), 16) or
                                Shift_Left (U64 (As_Byte (To_Addr (Direct_Map + P_Addr + 3)).all), 24) or
                                Shift_Left (U64 (As_Byte (To_Addr (Direct_Map + P_Addr + 4)).all), 32) or
                                Shift_Left (U64 (As_Byte (To_Addr (Direct_Map + P_Addr + 5)).all), 40) or
                                Shift_Left (U64 (As_Byte (To_Addr (Direct_Map + P_Addr + 6)).all), 48) or
                                Shift_Left (U64 (As_Byte (To_Addr (Direct_Map + P_Addr + 7)).all), 56);
                           begin
                              exit when Ptr = 0;
                              Str_Len := 0;
                              loop
                                 P_Addr := MMU.Translate (CPU.Get_Cr3, Ptr + Str_Len);
                                 exit when P_Addr = 0;
                                 Ch := As_Byte (To_Addr (Direct_Map + P_Addr)).all;
                                 exit when Ch = 0;
                                 Str_Len := Str_Len + 1;
                                 exit when Str_Len > 120;
                              end loop;
                              Arg_Stack := Arg_Stack - Str_Len - 1;
                              for K in 0 .. Str_Len loop
                                 P_Addr := MMU.Translate (CPU.Get_Cr3, Ptr + K);
                                 exit when P_Addr = 0;
                                 Ch := As_Byte (To_Addr (Direct_Map + P_Addr)).all;
                                 declare
                                    Dp : constant U64 :=
                                      MMU.Translate (Img.Root, Arg_Stack + K);
                                 begin
                                    if Dp /= 0 then
                                       As_Byte (To_Addr (Direct_Map + Dp)).all := Ch;
                                    end if;
                                 end;
                              end loop;
                              Argv_Ptrs (Argc) := Arg_Stack;
                              Argc := Argc + 1;
                           end;
                        end loop;
                     end if;
                     Arg_Stack := Arg_Stack and not 7;
                     Arg_Stack := Arg_Stack - U64 (Argc + 1) * 8;
                     declare
                        Arr_VA : constant U64 := Arg_Stack;
                     begin
                        for I in 0 .. Argc loop
                           declare
                              Val : constant U64 := (if I = Argc then 0 else Argv_Ptrs (I));
                              Dp  : constant U64 :=
                                MMU.Translate (Img.Root, Arr_VA + U64 (I) * 8);
                           begin
                              if Dp /= 0 then
                                 for K in 0 .. 7 loop
                                    As_Byte (To_Addr (Direct_Map + Dp + U64 (K))).all :=
                                      U8 (Shift_Right (Val, K * 8) and 16#FF#);
                                 end loop;
                              end if;
                           end;
                        end loop;
                        Img.Sp := (Arr_VA - 64) and not 15;
                        CPU.Cli;
                        Cake.Proc.Prepare_User (Child_Idx, Img.Root,
                                                Img.Entry_Point, Img.Sp,
                                                U64 (Argc), Arr_VA);
                           Cur_Idx := Cake.Proc.Current_Index;
                           if Nr = 28 then
                              F.Rax := Child_Pid;
                           else
                              Cake.Proc.Set_Wait (Cur_Idx, Child_Pid);
                              Cake.Proc.Set_Fg_Job (Child_Pid);
                              Cake.Proc.Set_State (Cur_Idx, Cake.Proc.P_Block);
                              F.Rax := 0;
                           end if;
                           SP := Cake.Proc.Schedule (F, SP);
                     end;
                  end;
               end;
            end;

         when 10 =>
            declare
               Name : String (1 .. 56);
               Nlen : Natural;
               Pth  : String (1 .. 96);
               Alen : Natural;
               S    : Cake.FS.Stat;
               Ino  : Cake.FS.Inode_Id;
            begin
               Read_User_Str (F.Rdi, F.Rsi, Name, Nlen);
               if Nlen = 0 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               Make_Abs (Name (1 .. Nlen), Nlen, Pth, Alen);
               Ino := Cake.FS.Lookup (Sysroot_Fs, Pth (1 .. Alen), S);
               if Ino = Cake.FS.No_Inode then
                  F.Rax := Cake.U64'Last;
               else
                  F.Rax := Cake.U64 (Ino);
               end if;
            end;

         when 11 =>
            declare
               P2 : constant Cake.U64 := MMU.Translate (CPU.Get_Cr3, F.Rdi);
               D  : Cake.U64;
               A, B, C, R : U32;
               T, Fr : Cake.U64;

               procedure Cpuid (Leaf : U32; Sub : U32;
                                Ea, Eb, Ec, Ed : out U32) is
               begin
                  System.Machine_Code.Asm ("cpuid",
                    Outputs => (U32'Asm_Output ("=a", Ea),
                                U32'Asm_Output ("=b", Eb),
                                U32'Asm_Output ("=c", Ec),
                                U32'Asm_Output ("=d", Ed)),
                    Inputs => (U32'Asm_Input ("a", Leaf),
                               U32'Asm_Input ("c", Sub)),
                    Volatile => True);
               end Cpuid;

               procedure Put32_At (Off : Cake.U64; V : U32) is
               begin
                  for K in 0 .. 3 loop
                     As_Byte (To_Addr (D + Off + Cake.U64 (K))).all :=
                       U8 (Shift_Right (V, K * 8) and 16#FF#);
                  end loop;
               end Put32_At;
            begin
               if P2 = 0 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               D := Cake.Direct_Map + P2;
               As_U64 (To_Addr (D)).all := Cake.MM.Physical.Total_Bytes;
               As_U64 (To_Addr (D + 8)).all :=
                 Cake.MM.Physical.Available * Cake.Page_Size;
               As_U64 (To_Addr (D + 16)).all := Cake.Arch.Exceptions.Ticks;
               Cake.FS.Disk_Usage (Sysroot_Fs, T, Fr);
               As_U64 (To_Addr (D + 24)).all := T;
               As_U64 (To_Addr (D + 32)).all := Fr;
               Cpuid (0, 0, A, B, C, R);
               Put32_At (40, B);
               Put32_At (44, R);
               Put32_At (48, C);
               Cpuid (16#8000_0000#, 0, A, B, C, R);
               if A >= 16#8000_0004# then
                  for L in 0 .. 2 loop
                     Cpuid (16#8000_0002# + U32 (L), 0, A, B, C, R);
                     Put32_At (52 + Cake.U64 (L) * 16, A);
                     Put32_At (56 + Cake.U64 (L) * 16, B);
                     Put32_At (60 + Cake.U64 (L) * 16, C);
                     Put32_At (64 + Cake.U64 (L) * 16, R);
                  end loop;
               else
                  for K in 0 .. 47 loop
                     As_Byte (To_Addr (D + 52 + Cake.U64 (K))).all := 0;
                  end loop;
               end if;
               
               declare
                  Fs_N : String (1 .. 8);
               begin
                  if Sysroot_Fs.Kind = Cake.FS.Fs_Ext4 then
                     Fs_N := "ext4    ";
                  elsif Sysroot_Fs.Kind = Cake.FS.Fs_Fat32 then
                     Fs_N := "fat32   ";
                  else
                     Fs_N := "none    ";
                  end if;
                  for K in 0 .. 7 loop
                     As_Byte (To_Addr (D + 100 + Cake.U64 (K))).all :=
                       Character'Pos (Fs_N (K + 1));
                  end loop;
               end;
               
               F.Rax := 0;
            end;

         when 12 =>
            declare
               Name    : String (1 .. 56);
               Nlen    : Natural;
               Pth     : String (1 .. 96);
               Alen    : Natural;
               New_Ino : Cake.FS.Inode_Id;
            begin
               Read_User_Str (F.Rdi, F.Rsi, Name, Nlen);
               if Nlen = 0 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               Make_Abs (Name (1 .. Nlen), Nlen, Pth, Alen);
               if not Parent_Writable (Pth, Alen) then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               New_Ino := Cake.FS.Create (Sysroot_Fs, Pth (1 .. Alen), True);
               if New_Ino = Cake.FS.No_Inode then
                  F.Rax := Cake.U64'Last;
               else
                  if Cake.FS.Chown (Sysroot_Fs, Pth (1 .. Alen),
                                    Cake.Proc.Current_Uid, Cake.Proc.Current_Gid)
                  then
                     null;
                  end if;
                  F.Rax := 0;
                  Flush_Root;
               end if;
            end;

         when 13 =>
            declare
               Name    : String (1 .. 56);
               Nlen    : Natural;
               Pth     : String (1 .. 96);
               Alen    : Natural;
               New_Ino : Cake.FS.Inode_Id;
            begin
               Read_User_Str (F.Rdi, F.Rsi, Name, Nlen);
               if Nlen = 0 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               Make_Abs (Name (1 .. Nlen), Nlen, Pth, Alen);
               if not Parent_Writable (Pth, Alen) then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               New_Ino := Cake.FS.Create (Sysroot_Fs, Pth (1 .. Alen), False);
               if New_Ino = Cake.FS.No_Inode then
                  F.Rax := Cake.U64'Last;
               else
                  if Alen >= 4
                    and then Pth (Pth'First .. Pth'First + 3) = "/tmp"
                    and then (Alen = 4 or else Pth (Pth'First + 4) = '/')
                  then
                     F.Rax := 0;
                  else
                     if Cake.FS.Chown (Sysroot_Fs, Pth (1 .. Alen),
                                       Cake.Proc.Current_Uid, Cake.Proc.Current_Gid)
                     then
                        null;
                     end if;
                     F.Rax := 0;
                     Flush_Root;
                  end if;
               end if;               
            end;

         when 14 =>
            declare
               Name : String (1 .. 56);
               Nlen : Natural;
               Pth  : String (1 .. 96);
               Alen : Natural;
            begin
               Read_User_Str (F.Rdi, F.Rsi, Name, Nlen);
               if Nlen = 0 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               Make_Abs (Name (1 .. Nlen), Nlen, Pth, Alen);
               if not Parent_Writable (Pth, Alen) then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               if Cake.FS.Delete (Sysroot_Fs, Pth (1 .. Alen)) then
                  F.Rax := 0;
                  Flush_Root;
               else
                  F.Rax := Cake.U64'Last;
               end if;
            end;

         when 17 =>
            declare
               Name : String (1 .. 56);
               Nlen : Natural;
               Pth  : String (1 .. 96);
               Alen : Natural;
               S    : Cake.FS.Stat;
               Ino  : Cake.FS.Inode_Id;
            begin
               Read_User_Str (F.Rdi, F.Rsi, Name, Nlen);
               if Nlen = 0 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               Make_Abs (Name (1 .. Nlen), Nlen, Pth, Alen);
               Ino := Cake.FS.Lookup (Sysroot_Fs, Pth (1 .. Alen), S);
               if Ino = Cake.FS.No_Inode or else S.Mode /= 2 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               if not Perm_Check (S, PERM_X) then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               declare
                  C : Cwd_Rec renames Cwds (Pslot);
               begin
                  C.Buf := (others => ' ');
                  C.Len := 0;
                  for I in 1 .. Alen loop
                     exit when C.Len >= C.Buf'Length;
                     C.Len := C.Len + 1;
                     C.Buf (C.Len) := Pth (I);
                  end loop;
                  while C.Len > 1 and then C.Buf (C.Len) = '/' loop
                     C.Len := C.Len - 1;
                  end loop;
               end;
               F.Rax := 0;
            end;

         when 22 =>
            declare
               Pi   : Integer := -1;
               Rfd  : Integer;
               Wfd  : Integer;
               P2   : Cake.U64;
            begin
               for I in 0 .. 3 loop
                  if not Pipes (I).Used then
                     Pi := I;
                     exit;
                  end if;
               end loop;
               if Pi < 0 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               Pipes (Pi).Used := True;
               Pipes (Pi).Len := 0;
               Pipes (Pi).Rd := 0;
               Rfd := Alloc_Fd;
               if Rfd < 0 then
                  Pipes (Pi).Used := False;
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               Fds (Pslot) (Rfd) := (Kind => Fd_Pipe, Ino => Cake.FS.No_Inode, Pos => 0,
                             Size => 0, Pipe => Pi, Wr => False, Dirty => False);
               Wfd := Alloc_Fd;
               if Wfd < 0 then
                  Fds (Pslot) (Rfd) := Empty_Fd;
                  Pipes (Pi).Used := False;
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               Fds (Pslot) (Wfd) := (Kind => Fd_Pipe, Ino => Cake.FS.No_Inode, Pos => 0,
                             Size => 0, Pipe => Pi, Wr => True, Dirty => False);
               P2 := MMU.Translate (CPU.Get_Cr3, F.Rdi);
               if P2 = 0 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               As_U64 (To_Addr (Cake.Direct_Map + P2)).all := Cake.U64 (Rfd);
               As_U64 (To_Addr (Cake.Direct_Map + P2 + 8)).all := Cake.U64 (Wfd);
               F.Rax := 0;
            end;

         when 23 =>
            declare
               Fd_I : constant Integer := Integer (F.Rdi);
               Wh   : constant Integer := Integer (F.Rdx);
            begin
               if Fd_I < 0 or else Fd_I > 15
                 or else Fds (Pslot) (Fd_I).Kind /= Fd_File
               then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               if Wh = 0 then
                  Fds (Pslot) (Fd_I).Pos := F.Rsi;
               elsif Wh = 1 then
                  Fds (Pslot) (Fd_I).Pos := Fds (Pslot) (Fd_I).Pos + F.Rsi;
               elsif Wh = 2 then
                  Fds (Pslot) (Fd_I).Pos := Fds (Pslot) (Fd_I).Size + F.Rsi;
               else
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               F.Rax := Fds (Pslot) (Fd_I).Pos;
            end;

            when 24 =>
               F.Rax := Cake.Proc.Current_Pid;

            when 25 =>
               F.Rax := Cake.Proc.Parent_Of (Cake.Proc.Current_Pid);

            when 26 =>
               declare
                  Pid, Par, Cr3 : Cake.U64;
                  St : Cake.U32;
                  V  : Cake.U64;
                  P2 : Cake.U64;
               begin
                  if not Cake.Proc.Slot_Info (Integer (F.Rdi), Pid, Par, Cr3, St) then
                     F.Rax := 0;
                     return;
                  end if;
                  for Fl in 0 .. 3 loop
                     case Fl is
                        when 0 => V := Pid;
                        when 1 => V := Par;
                        when 2 => V := Cr3;
                        when others => V := Cake.U64 (St);
                     end case;
                     for K in 0 .. 7 loop
                        P2 := MMU.Translate (CPU.Get_Cr3,
                                             F.Rsi + Cake.U64 (Fl * 8 + K));
                        if P2 = 0 then
                           F.Rax := Cake.U64'Last;
                           return;
                        end if;
                        As_Byte (To_Addr (Cake.Direct_Map + P2)).all :=
                          U8 (Shift_Right (V, K * 8) and 16#FF#);
                     end loop;
                  end loop;
                  declare
                     Nm : constant Cake.Proc.Proc_Name :=
                       Cake.Proc.Name_Of (Integer (F.Rdi));
                  begin
                     for K in 0 .. 15 loop
                        P2 := MMU.Translate (CPU.Get_Cr3, F.Rsi + 32 + Cake.U64 (K));
                        if P2 = 0 then
                           F.Rax := Cake.U64'Last;
                           return;
                        end if;
                        As_Byte (To_Addr (Cake.Direct_Map + P2)).all :=
                          Cake.U8 (Character'Pos (Nm (K + 1)));
                     end loop;
                  end;
                  F.Rax := 1;
               end;

               when 27 =>
                  declare
                     Idx : constant Integer := Cake.Proc.Current_Index;
                  begin
                     Cake.Proc.Set_Wake_Tick (Idx, Cake.Arch.Exceptions.Ticks + F.Rdi);
                     Cake.Proc.Set_State (Idx, Cake.Proc.P_Block);
                     F.Rax := 0;
                     CPU.Cli;
                     SP := Cake.Proc.Schedule (F, SP);
                  end;

               when 29 =>
                  declare
                     Me  : constant Cake.U64 := Cake.Proc.Current_Pid;
                     Idx : constant Integer := Cake.Proc.Current_Index;
                  begin
                     if Cake.Proc.Reap (Me) = 0 then
                        F.Rax := 0;
                     else
                        Cake.Proc.Set_Wait (Idx, Cake.U64'Last);
                        Cake.Proc.Set_State (Idx, Cake.Proc.P_Block);
                        F.Rax := 1;
                        CPU.Cli;
                        SP := Cake.Proc.Schedule (F, SP);
                     end if;
                  end;

               when 30 =>
                  declare
                     T : constant Integer := Cake.Proc.Find (F.Rdi);
                  begin
                     if T < 0 or else F.Rdi = 0
                       or else F.Rdi = Cake.Proc.Current_Pid
                     then
                        F.Rax := Cake.U64'Last;
                     else
                        Cake.Proc.Set_State (T, Cake.Proc.P_Zombie);
                        Cake.Proc.Wake_Parent (F.Rdi);
                        F.Rax := 0;
                     end if;
                  end;

                  when 34 =>
                     F.Rax := Cake.U64 (Cake.Proc.Current_Uid);

                  when 35 =>
                     F.Rax := Cake.U64 (Cake.Proc.Current_Gid);

                  when 36 =>
                     if Cake.Proc.Current_Uid = 0
                       or else Cake.U32 (F.Rdi) = Cake.Proc.Current_Uid
                     then
                        Cake.Proc.Set_Creds (Cake.Proc.Current_Index,
                                             Cake.U32 (F.Rdi), Cake.Proc.Current_Gid);
                        F.Rax := 0;
                     else
                        F.Rax := Cake.U64'Last;
                     end if;

                  when 37 =>
                     if Cake.Proc.Current_Uid = 0
                       or else Cake.U32 (F.Rdi) = Cake.Proc.Current_Gid
                     then
                        Cake.Proc.Set_Creds (Cake.Proc.Current_Index,
                                             Cake.Proc.Current_Uid, Cake.U32 (F.Rdi));
                        F.Rax := 0;
                     else
                        F.Rax := Cake.U64'Last;
                     end if;

                     when 38 =>
                        declare
                           Name : String (1 .. 56);
                           Nlen : Natural;
                           Pth  : String (1 .. 96);
                           Alen : Natural;
                           Uid  : Cake.U32;
                           Gid  : Cake.U32;
                        begin
                           Read_User_Str (F.Rdi, F.Rsi, Name, Nlen);
                           if Nlen = 0 then
                              F.Rax := Cake.U64'Last;
                              return;
                           end if;
                           Make_Abs (Name (1 .. Nlen), Nlen, Pth, Alen);
                           if Cake.Proc.Current_Uid /= 0 then
                              F.Rax := Cake.U64'Last;
                              return;
                           end if;
                           Uid := Cake.U32 (F.Rdx and 16#FFFF_FFFF#);
                           Gid := Cake.U32 (Shift_Right (F.Rdx, 32));
                           if Cake.FS.Chown (Sysroot_Fs, Pth (1 .. Alen), Uid, Gid) then
                              F.Rax := 0;
                              Flush_Root;
                           else
                              F.Rax := Cake.U64'Last;
                           end if;
                        end;

                     when 39 =>
                        declare
                           Name : String (1 .. 56);
                           Nlen : Natural;
                           Pth  : String (1 .. 96);
                           Alen : Natural;
                           S    : Cake.FS.Stat;
                           Ino  : Cake.FS.Inode_Id;
                        begin
                           Read_User_Str (F.Rdi, F.Rsi, Name, Nlen);
                           if Nlen = 0 then
                              F.Rax := Cake.U64'Last;
                              return;
                           end if;
                           Make_Abs (Name (1 .. Nlen), Nlen, Pth, Alen);
                           Ino := Cake.FS.Lookup (Sysroot_Fs, Pth (1 .. Alen), S);
                           if Ino = Cake.FS.No_Inode then
                              F.Rax := Cake.U64'Last;
                              return;
                           end if;
                           if Cake.Proc.Current_Uid /= 0
                             and then Cake.Proc.Current_Uid /= S.Uid
                           then
                              F.Rax := Cake.U64'Last;
                              return;
                           end if;
                           if Cake.FS.Chmod (Sysroot_Fs, Pth (1 .. Alen), Cake.U32 (F.Rdx)) then
                              F.Rax := 0;
                              Flush_Root;
                           else
                              F.Rax := Cake.U64'Last;
                           end if;
                        end;

                        when 41 =>
                           declare
                              Pw_Ptr  : constant Cake.U64 := F.Rdi;
                              Set_Ptr : constant Cake.U64 := F.Rsi;
                              Pw      : Cake.Crypto.Byte_Array (0 .. 127);
                              Setting : String (1 .. 160);
                              Pw_Len  : Natural := 0;
                              Set_Len : Natural := 0;
                              P2      : Cake.U64;
                              B       : Cake.U8;
                           begin
                              loop
                                 exit when Pw_Len >= 128;
                                 P2 := MMU.Translate (CPU.Get_Cr3, Pw_Ptr + Cake.U64 (Pw_Len));
                                 exit when P2 = 0;
                                 B := As_Byte (To_Addr (Cake.Direct_Map + P2)).all;
                                 exit when B = 0;
                                 Pw (Pw_Len) := B;
                                 Pw_Len := Pw_Len + 1;
                              end loop;
                              loop
                                 exit when Set_Len >= 160;
                                 P2 := MMU.Translate (CPU.Get_Cr3, Set_Ptr + Cake.U64 (Set_Len));
                                 exit when P2 = 0;
                                 B := As_Byte (To_Addr (Cake.Direct_Map + P2)).all;
                                 exit when B = 0;
                                 Setting (Set_Len + 1) := Character'Val (B);
                                 Set_Len := Set_Len + 1;
                              end loop;
                              if Pw_Len = 0 or else Set_Len = 0 then
                                 F.Rax := 0;
                                 return;
                              end if;
                              if Cake.Crypto.Verify_Password (Pw (0 .. Pw_Len - 1),
                                                              Setting (1 .. Set_Len))
                              then
                                 F.Rax := 1;
                              else
                                 F.Rax := 0;
                              end if;
                           end;

                           when 42 =>
                              Echo_Mode (Pslot) := F.Rdi /= 0;
                              F.Rax := 0;

                           when 43 =>
                              Raw_Mode (Pslot) := F.Rdi /= 0;
                              F.Rax := 0;
                              
                           when 44 =>
                              Debug.Cls;
                              F.Rax := 0;

         when 33 =>
            declare
               Ofd : constant Integer := Integer (F.Rdi);
               Nfd : constant Integer := Integer (F.Rsi);
            begin
               if Ofd < 0 or else Ofd > 15 or else Nfd < 0 or else Nfd > 15
                 or else Fds (Pslot) (Ofd).Kind = Fd_Free
               then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               Fds (Pslot) (Nfd) := Fds (Pslot) (Ofd);
               F.Rax := Cake.U64 (Nfd);
            end;

         when Sys_Readdir =>
            declare
               E  : Cake.FS.Dir_Entry;
               P2 : Cake.U64;
            begin
               if not Cake.FS.Readdir (Sysroot_Fs, Cake.FS.Inode_Id (F.Rdi),
                                       Natural (F.Rsi), E)
               then
                  F.Rax := 0;
                  return;
               end if;
               P2 := MMU.Translate (CPU.Get_Cr3, F.Rdx);
               if P2 = 0 then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               declare
                  D : constant Cake.U64 := Cake.Direct_Map + P2;
               begin
                  As_U64 (To_Addr (D)).all := Cake.U64 (E.Nlen);
                  As_U64 (To_Addr (D + 8)).all := Cake.U64 (E.Ino);
                  As_U64 (To_Addr (D + 16)).all := E.Size;
                  As_U64 (To_Addr (D + 24)).all := (if E.Is_Dir then 1 else 0);
                  for I in 1 .. 12 loop
                     As_Byte (To_Addr (D + 32 + Cake.U64 (I - 1))).all :=
                       Character'Pos (E.Name (I));
                  end loop;
               end;
               F.Rax := 1;
            end;

         when Sys_Getcwd =>
            declare
               P2 : Cake.U64;
               C  : Cwd_Rec renames Cwds (Pslot);
            begin
               if F.Rsi < Cake.U64 (C.Len + 1) then
                  F.Rax := Cake.U64'Last;
                  return;
               end if;
               for I in 0 .. C.Len loop
                  P2 := MMU.Translate (CPU.Get_Cr3, F.Rdi + Cake.U64 (I));
                  exit when P2 = 0;
                  if I = C.Len then
                     As_Byte (To_Addr (Cake.Direct_Map + P2)).all := 0;
                  else
                     As_Byte (To_Addr (Cake.Direct_Map + P2)).all :=
                       Character'Pos (C.Buf (I + 1));
                  end if;
               end loop;
               F.Rax := Cake.U64 (C.Len);
            end;
         when 63 =>
            declare
               Buf_A : constant Cake.U64 := F.Rdi;
               procedure Field (Off : Cake.U64; S : String) is
                  P2 : Cake.U64;
                  B  : Cake.U8;
               begin
                  for K in 0 .. 64 loop
                     if K < S'Length then
                        B := Character'Pos (S (S'First + K));
                     else
                        B := 0;
                     end if;
                     P2 := MMU.Translate (CPU.Get_Cr3, Buf_A + Off + Cake.U64 (K));
                     if P2 /= 0 then
                        As_Byte (To_Addr (Cake.Direct_Map + P2)).all := B;
                     end if;
                  end loop;
               end Field;
            begin
               Field (0, "cakeOS");
               Field (65, "cake");
               Field (130, "0.1");
               Field (195, "cakeOS 0.1");
               Field (260, "x86_64");
               Field (325, "");
               F.Rax := 0;
            end;
         when 60 =>
                  declare
                     Has_File : Boolean := False;
                     Cur_Pid  : constant Cake.U64 := Cake.Proc.Current_Pid;
                  begin
                     for I in 0 .. 15 loop
                        if Fds (Pslot) (I).Kind = Fd_File and then Fds (Pslot) (I).Dirty then
                           Has_File := True;
                           exit;
                        end if;
                     end loop;
                     if Has_File then
                        Flush_Root;
                     end if;
                     Cake.Proc.Finish (Cur_Pid, F.Rdi);
                     Cake.Proc.Wake_Parent (Cur_Pid);
                     if Cur_Pid = 1 then
                        Debug.Line ("exception: PID1 is empty");
                        loop
                           CPU.Hlt;
                        end loop;
                     end if;
                     CPU.Cli;
                     SP := Cake.Proc.Schedule (F, SP);
                  end;

         when others =>
            Debug.Put ("unknown syscall ");
            Debug.Dec (Nr);
            Debug.Line ("");
            F.Rax := U64'Last;
      end case;
   end Handle;
end Cake.Syscall;
