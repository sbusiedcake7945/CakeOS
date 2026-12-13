with System; use System;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;

package body Cake.FS.Tmpfs is
   type Byte_A is access all Cake.U8;
   for Byte_A'Storage_Size use 0;
   function As_Byte is new Ada.Unchecked_Conversion (System.Address, Byte_A);

   function To_Addr is new Ada.Unchecked_Conversion (Cake.U64, System.Address);
   function To_U64 is new Ada.Unchecked_Conversion (System.Address, Cake.U64);

   Tmp_Tag  : constant Cake.U64 := 4 * 2 ** 56;
   Ino_Mask : constant Cake.U64 := 16#00FF_FFFF_FFFF_FFFF#;

   Pool_Size : constant := 2 * 1024 * 1024;
   Blk       : constant := 512;
   Nblks     : constant := Pool_Size / Blk;
   Max_Ino   : constant := 128;
   Max_BPC   : constant := 64;

   Pool : array (0 .. Pool_Size - 1) of Cake.U8;
   Bmap : array (0 .. Nblks / 8 - 1) of Cake.U8;

   type Inode_Rec is record
      Used   : Boolean;
      Is_Dir : Boolean;
      Size   : Cake.U64;
      Mode   : Cake.U32;
      Nlen   : Natural;
      Name   : String (1 .. 12);
   end record;

   Inodes : array (1 .. Max_Ino) of Inode_Rec;
   Blocks : array (1 .. Max_Ino, 0 .. Max_BPC - 1) of Cake.U16;

   Initialized : Boolean := False;

   function Mk (I : Natural) return Inode_Id is
   begin
      return Inode_Id (Tmp_Tag or Cake.U64 (I));
   end Mk;

   function Node_Idx (I : Inode_Id) return Natural is
   begin
      return Natural (Cake.U64 (I) and Ino_Mask);
   end Node_Idx;

   function Bmap_Get (B : Cake.U64) return Boolean is
   begin
      return (Bmap (Natural (B / 8)) and Shift_Left (16#01#, Natural (B mod 8))) /= 0;
   end Bmap_Get;

   procedure Bmap_Set (B : Cake.U64; V : Boolean) is
      Idx : constant Natural := Natural (B / 8);
      Bit : constant Cake.U8 := Shift_Left (16#01#, Natural (B mod 8));
   begin
      if V then
         Bmap (Idx) := Bmap (Idx) or Bit;
      else
         Bmap (Idx) := Bmap (Idx) and not Bit;
      end if;
   end Bmap_Set;

   function Alloc_Block return Cake.U16 is
   begin
      for B in Cake.U64 range 0 .. Cake.U64 (Nblks - 1) loop
         if not Bmap_Get (B) then
            Bmap_Set (B, True);
            return Cake.U16 (B);
         end if;
      end loop;
      return 0;
   end Alloc_Block;

   procedure Free_Block (B : Cake.U16) is
   begin
      if B /= 0 then
         Bmap_Set (Cake.U64 (B), False);
      end if;
   end Free_Block;

   function Block_Addr (B : Cake.U16) return Cake.U64 is
   begin
      return Cake.U64 (B) * Blk;
   end Block_Addr;

   procedure Reset is
   begin
      Inodes (1).Used := True;
      Inodes (1).Is_Dir := True;
      Inodes (1).Size := 0;
      Inodes (1).Mode := 16#1FF#;
      Inodes (1).Nlen := 0;
      for J in 1 .. 12 loop
         Inodes (1).Name (J) := ' ';
      end loop;
      for J in 0 .. Max_BPC - 1 loop
         Blocks (1, J) := 0;
      end loop;

      for I in 2 .. Max_Ino loop
         Inodes (I).Used := False;
         Inodes (I).Is_Dir := False;
         Inodes (I).Size := 0;
         Inodes (I).Mode := 16#1FF#;
         Inodes (I).Nlen := 0;
         for J in 1 .. 12 loop
            Inodes (I).Name (J) := ' ';
         end loop;
         for J in 0 .. Max_BPC - 1 loop
            Blocks (I, J) := 0;
         end loop;
      end loop;

      for J in 0 .. Nblks / 8 - 1 loop
         Bmap (J) := 0;
      end loop;

      Initialized := True;
   end Reset;

   procedure Ensure_Init is
   begin
      if not Initialized then
         Reset;
      end if;
   end Ensure_Init;

   function Find_Inode (Name : String; Nl : Natural) return Natural is
   begin
      if Nl = 0 then
         return 0;
      end if;
      for I in 2 .. Max_Ino loop
         if Inodes (I).Used and then Inodes (I).Nlen = Nl then
            if Inodes (I).Name (Inodes (I).Name'First .. Inodes (I).Name'First + Nl - 1) =
               Name (Name'First .. Name'First + Nl - 1)
            then
               return I;
            end if;
         end if;
      end loop;
      return 0;
   end Find_Inode;

   procedure Parse_Name (Path : String; Nm : out String; Nl : out Natural) is
      I : Natural := Path'First;
   begin
      Nl := 0;
      for K in Nm'Range loop
         Nm (K) := ' ';
      end loop;
      if I <= Path'Last and then Path (I) = '/' then
         I := I + 1;
      end if;
      if I + 2 <= Path'Last and then Path (I .. I + 2) = "tmp" then
         I := I + 3;
      end if;
      while I <= Path'Last and then Path (I) = '/' loop
         I := I + 1;
      end loop;
      while I <= Path'Last and then Path (I) /= '/' loop
         if Nl < 12 then
            Nl := Nl + 1;
            Nm (Nm'First + Nl - 1) := Path (I);
         end if;
         I := I + 1;
      end loop;
   end Parse_Name;

   function Lookup (Path : String; S : out Stat) return Inode_Id is
      Nm : String (1 .. 12);
      Nl : Natural;
      I  : Natural;
   begin
      Ensure_Init;
      S := (Ino => No_Inode, Size => 0, Mode => 0, others => <>);
      Parse_Name (Path, Nm, Nl);
      if Nl = 0 then
         S.Mode := 2;
         S.Ino := Mk (1);
         return S.Ino;
      end if;
      I := Find_Inode (Nm, Nl);
      if I = 0 then
         return No_Inode;
      end if;
      S.Ino := Mk (I);
      S.Size := Inodes (I).Size;
      if Inodes (I).Is_Dir then
         S.Mode := 2;
      else
         S.Mode := 3;
      end if;
      S.Perm := Inodes (I).Mode;
      return S.Ino;
   end Lookup;

   function Create (Name : String; Is_Dir : Boolean) return Inode_Id is
      Nm : String (1 .. 12);
      Nl : Natural;
      I  : Natural;
   begin
      Ensure_Init;
      Parse_Name (Name, Nm, Nl);
      if Nl = 0 then
         return No_Inode;
      end if;
      I := Find_Inode (Nm, Nl);
      if I /= 0 then
         if Inodes (I).Is_Dir then
            return No_Inode;
         end if;
         for K in 0 .. Max_BPC - 1 loop
            Free_Block (Blocks (I, K));
            Blocks (I, K) := 0;
         end loop;
         Inodes (I).Size := 0;
         return Mk (I);
      end if;
      I := 0;
      for J in 2 .. Max_Ino loop
         if not Inodes (J).Used then
            I := J;
            exit;
         end if;
      end loop;
      if I = 0 then
         return No_Inode;
      end if;
      Inodes (I).Used := True;
      Inodes (I).Is_Dir := Is_Dir;
      Inodes (I).Size := 0;
      Inodes (I).Mode := 16#1FF#;
      Inodes (I).Nlen := Nl;
      for J in 1 .. 12 loop
         Inodes (I).Name (J) := ' ';
      end loop;
      for J in 1 .. Nl loop
         Inodes (I).Name (J) := Nm (J);
      end loop;
      for J in 0 .. Max_BPC - 1 loop
         Blocks (I, J) := 0;
      end loop;
      if Is_Dir then
         Blocks (I, 0) := Alloc_Block;
      end if;
      return Mk (I);
   end Create;

   function Ensure_Blocks (I : Natural; Need : Cake.U64) return Boolean is
      Have : Cake.U64 := 0;
   begin
      for K in 0 .. Max_BPC - 1 loop
         if Blocks (I, K) /= 0 then
            Have := Cake.U64 (K) + 1;
         end if;
      end loop;
      if Need > Cake.U64 (Max_BPC) then
         return False;
      end if;
      while Have < Need loop
         Blocks (I, Natural (Have)) := Alloc_Block;
         if Blocks (I, Natural (Have)) = 0 then
            return False;
         end if;
         Have := Have + 1;
      end loop;
      return True;
   end Ensure_Blocks;

   function Read (Ino : Inode_Id; Offset : Cake.U64;
                  Buffer : System.Address; Max : Cake.U64) return Read_Result is
      I    : constant Natural := Node_Idx (Ino);
      Dst  : constant Cake.U64 := To_U64 (Buffer);
      Done : Cake.U64 := 0;
      Sec  : Cake.U64;
      Bi   : Natural;
      Off  : Natural;
   begin
      Ensure_Init;
      if I = 0 or else I > Max_Ino or else not Inodes (I).Used then
         return (Ok => False, Len => 0);
      end if;
      if Offset >= Inodes (I).Size then
         return (Ok => True, Len => 0);
      end if;
      while Done < Max loop
         Sec := Offset + Done;
         if Sec >= Inodes (I).Size then
            exit;
         end if;
         Bi := Natural (Sec / Blk);
         Off := Natural (Sec mod Blk);
         if Blocks (I, Bi) = 0 then
            exit;
         end if;
         declare
            Take : Cake.U64 := Cake.U64 (Blk) - Cake.U64 (Off);
            Rest : constant Cake.U64 := Inodes (I).Size - Sec;
         begin
            if Take > Rest then
               Take := Rest;
            end if;
            if Take > Max - Done then
               Take := Max - Done;
            end if;
            for K in Cake.U64 range 0 .. Take - 1 loop
               As_Byte (To_Addr (Dst + Done + K)).all :=
                 Pool (Integer (Block_Addr (Blocks (I, Bi)) + Cake.U64 (Off) + K));
            end loop;
            Done := Done + Take;
         end;
      end loop;
      return (Ok => True, Len => Done);
   end Read;

   function Write (Ino : Inode_Id; Offset : Cake.U64;
                   Buffer : System.Address; Len : Cake.U64) return Read_Result is
      I    : constant Natural := Node_Idx (Ino);
      Src  : constant Cake.U64 := To_U64 (Buffer);
      Done : Cake.U64 := 0;
      Sec  : Cake.U64;
      Bi   : Natural;
      Off  : Natural;
   begin
      Ensure_Init;
      if I = 0 or else I > Max_Ino or else not Inodes (I).Used then
         return (Ok => False, Len => 0);
      end if;
      if not Ensure_Blocks (I, (Offset + Len + Blk - 1) / Blk) then
         return (Ok => False, Len => 0);
      end if;
      while Done < Len loop
         Sec := Offset + Done;
         Bi := Natural (Sec / Blk);
         Off := Natural (Sec mod Blk);
         declare
            Take : Cake.U64 := Cake.U64 (Blk) - Cake.U64 (Off);
         begin
            if Take > Len - Done then
               Take := Len - Done;
            end if;
            for K in Cake.U64 range 0 .. Take - 1 loop
               Pool (Integer (Block_Addr (Blocks (I, Bi)) + Cake.U64 (Off) + K)) :=
                 As_Byte (To_Addr (Src + Done + K)).all;
            end loop;
            Done := Done + Take;
         end;
      end loop;
      if Offset + Len > Inodes (I).Size then
         Inodes (I).Size := Offset + Len;
      end if;
      return (Ok => True, Len => Done);
   end Write;

   function Delete (Name : String) return Boolean is
      Nm : String (1 .. 12);
      Nl : Natural;
      I  : Natural;
   begin
      Ensure_Init;
      Parse_Name (Name, Nm, Nl);
      I := Find_Inode (Nm, Nl);
      if I = 0 then
         return False;
      end if;
      for K in 0 .. Max_BPC - 1 loop
         Free_Block (Blocks (I, K));
         Blocks (I, K) := 0;
      end loop;
      Inodes (I).Used := False;
      Inodes (I).Is_Dir := False;
      Inodes (I).Size := 0;
      Inodes (I).Mode := 16#1FF#;
      Inodes (I).Nlen := 0;
      for J in 1 .. 12 loop
         Inodes (I).Name (J) := ' ';
      end loop;
      return True;
   end Delete;

   function Readdir (Dir_Ino : Inode_Id; Idx : Natural;
                     E : out Dir_Entry) return Boolean is
      I : Natural;
      C : Natural := 0;
   begin
      Ensure_Init;
      E.Name := (others => ' ');
      E.Nlen := 0;
      E.Ino := No_Inode;
      E.Size := 0;
      E.Is_Dir := False;
      if Node_Idx (Dir_Ino) /= 1 then
         return False;
      end if;
      for J in 2 .. Max_Ino loop
         if Inodes (J).Used then
            if C = Idx then
               I := J;
               for K in 1 .. 12 loop
                  E.Name (K) := Inodes (I).Name (K);
               end loop;
               E.Nlen := Inodes (I).Nlen;
               E.Ino := Mk (I);
               E.Size := Inodes (I).Size;
               E.Is_Dir := Inodes (I).Is_Dir;
               return True;
            end if;
            C := C + 1;
         end if;
      end loop;
      return False;
   end Readdir;

   function Is_Tmp_Ino (I : Inode_Id) return Boolean is
   begin
      return (Cake.U64 (I) and not Ino_Mask) = Tmp_Tag;
   end Is_Tmp_Ino;

   function Is_Tmp_Path (Path : String) return Boolean is
      I : Natural := Path'First;
   begin
      if I <= Path'Last and then Path (I) = '/' then
         I := I + 1;
      end if;
      return I + 2 <= Path'Last
        and then Path (I .. I + 2) = "tmp"
        and then (I + 2 = Path'Last or else Path (I + 3) = '/');
   end Is_Tmp_Path;
end Cake.FS.Tmpfs;
