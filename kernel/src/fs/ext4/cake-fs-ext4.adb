with System; use System;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;
with Cake.Debug;
with Cake.Arch.ATA;

package body Cake.FS.Ext4 is
   package Debug renames Cake.Debug;

   type Byte_A is access all Cake.U8;
   for Byte_A'Storage_Size use 0;
   function As_Byte is new Ada.Unchecked_Conversion (System.Address, Byte_A);

   function To_Addr is new Ada.Unchecked_Conversion (Cake.U64, System.Address);
   function To_U64 is new Ada.Unchecked_Conversion (System.Address, Cake.U64);
   function Ptr (A : Cake.U64) return Cake.U64;

   function Get8 (A : Cake.U64) return Cake.U64 is
   begin
      return Cake.U64 (As_Byte (To_Addr (Ptr (A))).all);
   end Get8;

   function Get16 (A : Cake.U64) return Cake.U64 is
   begin
      return Get8 (A) or Shift_Left (Get8 (A + 1), 8);
   end Get16;

   function Get32 (A : Cake.U64) return Cake.U64 is
   begin
      return Get8 (A) or Shift_Left (Get8 (A + 1), 8)
        or Shift_Left (Get8 (A + 2), 16) or Shift_Left (Get8 (A + 3), 24);
   end Get32;

   procedure Mark_Dirty (A : Cake.U64);
   
   procedure Write8 (A : Cake.U64; V : Cake.U8) is
   begin
      Mark_Dirty (A);
      As_Byte (To_Addr (Ptr (A))).all := V;
   end Write8;

   procedure Write16 (A : Cake.U64; V : Cake.U64) is
   begin
      Write8 (A, Cake.U8 (V and 16#FF#));
      Write8 (A + 1, Cake.U8 (Shift_Right (V, 8) and 16#FF#));
   end Write16;

   procedure Write32 (A : Cake.U64; V : Cake.U64) is
   begin
      Write8 (A, Cake.U8 (V and 16#FF#));
      Write8 (A + 1, Cake.U8 (Shift_Right (V, 8) and 16#FF#));
      Write8 (A + 2, Cake.U8 (Shift_Right (V, 16) and 16#FF#));
      Write8 (A + 3, Cake.U8 (Shift_Right (V, 24) and 16#FF#));
   end Write32;

   type Ext4_Ctx is record
      Base             : Cake.U64;
      Block_Size       : Cake.U64;
      Inodes_Per_Group : Cake.U64;
      Inode_Size       : Cake.U64;
      Gdt_Block        : Cake.U64;
      Sb               : Cake.U64;
      Blocks_Count     : Cake.U64;
      Inodes_Count     : Cake.U64;
      Blocks_Per_Group : Cake.U64;
      Size             : Cake.U64;
      Block_Shift      : Cake.U64;
      Desc_Size        : Cake.U64;
   end record;

   X : Ext4_Ctx;

   N_Slots : constant := 64;
   No_Block : constant Cake.U64 := Cake.U64'Last;
   type Slot_Buf_T is array (0 .. 4095) of Cake.U8;
   Slot_Buf : array (0 .. N_Slots - 1) of Slot_Buf_T;
   Slot_Blk : array (0 .. N_Slots - 1) of Cake.U64 := (others => No_Block);
   Slot_Dirty : array (0 .. N_Slots - 1) of Boolean := (others => False);
   Hand : Natural := 0;

   function Slot_Mem (S : Natural) return Cake.U64 is
   begin
      return To_U64 (Slot_Buf (S) (0)'Address);
   end Slot_Mem;

   procedure Load_Block (S : Natural; Blk : Cake.U64) is
      Byte_Off : constant Cake.U64 := Blk * X.Block_Size;
   begin
      Cake.Arch.ATA.Read_Sectors
        (Cake.U32 (Byte_Off / 512), Cake.U8 (X.Block_Size / 512),
         To_Addr (Slot_Mem (S)));
      Slot_Blk (S) := Blk;
      Slot_Dirty (S) := False;
   end Load_Block;

   procedure Evict (S : Natural) is
      Byte_Off : Cake.U64;
   begin
      if Slot_Dirty (S) then
         Byte_Off := Slot_Blk (S) * X.Block_Size;
         Cake.Arch.ATA.Write_Sectors
           (Cake.U32 (Byte_Off / 512), Cake.U8 (X.Block_Size / 512),
            To_Addr (Slot_Mem (S)));
         Slot_Dirty (S) := False;
      end if;
   end Evict;

   function Slot_For (Blk : Cake.U64) return Natural is
      S : Natural;
   begin
      for I in 0 .. N_Slots - 1 loop
         if Slot_Blk (I) = Blk then
            return I;
         end if;
      end loop;
      S := Hand;
      Hand := (Hand + 1) mod N_Slots;
      Evict (S);
      Load_Block (S, Blk);
      return S;
   end Slot_For;

   function Ptr (A : Cake.U64) return Cake.U64 is
      Off : Cake.U64;
      Blk : Cake.U64;
   begin
      for S in 0 .. N_Slots - 1 loop
         if A >= Slot_Mem (S) and then A < Slot_Mem (S) + 4096 then
            return A;
         end if;
      end loop;
      Off := A - X.Base;
      Blk := Shift_Right (Off, Natural (X.Block_Shift));
      return Slot_Mem (Slot_For (Blk)) +
        (Off - Shift_Left (Blk, Natural (X.Block_Shift)));
   end Ptr;

   procedure Mark_Dirty (A : Cake.U64) is
      Off : Cake.U64;
      Blk : Cake.U64;
   begin
      if A < X.Base or else A >= X.Base + X.Size then
         return;
      end if;
      Off := A - X.Base;
      Blk := Shift_Right (Off, Natural (X.Block_Shift));
      Slot_Dirty (Slot_For (Blk)) := True;
   end Mark_Dirty;

   function Blk_Addr (Blk : Cake.U64) return Cake.U64 is
   begin
      return Ptr (X.Base + Blk * X.Block_Size);
   end Blk_Addr;

function Mount (Data : System.Address; Size : Cake.U64) return Fs_Handle is
      Base  : constant Cake.U64 := To_U64 (Data);
      Sb    : Cake.U64;
      Logbs : Cake.U64;
   begin
      if Size < 2048 then
         return (Kind => Fs_None, Ctx => System.Null_Address);
      end if;
      Sb := Base + 1024;
      X.Base := Base;
      X.Block_Size := 4096;
      X.Block_Shift := 12;
      if Get16 (Sb + 16#38#) /= 16#EF53# then
         Debug.Line ("ext4: no magic");
         return (Kind => Fs_None, Ctx => System.Null_Address);
      end if;
      Logbs := Get32 (Sb + 16#18#);
      X.Block_Size := Shift_Left (Cake.U64 (1024), Natural (Logbs));
      if X.Block_Size /= 4096 then
         Debug.Line ("ext4: unsupported block size");
         return (Kind => Fs_None, Ctx => System.Null_Address);
      end if;
      X.Inodes_Per_Group := Get32 (Sb + 16#28#);
      X.Size := Size;
      X.Block_Shift := Logbs + 10;
      Slot_Blk := (others => No_Block);
      Slot_Dirty := (others => False);
      Hand := 0;
      X.Inode_Size := Get16 (Sb + 16#58#);
      X.Gdt_Block := Get32 (Sb + 16#14#) + 1;
      X.Desc_Size := Get16 (Sb + 16#FE#);
      if X.Desc_Size = 0 then
         X.Desc_Size := 32;
      end if;
      X.Sb := Sb;
      X.Blocks_Count := Get32 (Sb + 16#04#);
      X.Inodes_Count := Get32 (Sb + 16#00#);
      X.Blocks_Per_Group := Get32 (Sb + 16#20#);
      Debug.Put ("ext4: block=");
      Debug.Dec (X.Block_Size);
      Debug.Put (" inode_size=");
      Debug.Dec (X.Inode_Size);
      Debug.Line ("");
      return (Kind => Fs_Ext4, Ctx => Data);
   end Mount;

   function Gd_Addr (Group : Cake.U64) return Cake.U64 is
   begin
      return Blk_Addr (X.Gdt_Block) + Group * X.Desc_Size;
   end Gd_Addr;

   function Bitmap_Get (Bm : Cake.U64; Idx : Cake.U64) return Boolean is
      B : Cake.U8;
   begin
      B := Cake.U8 (Get8 (Bm + Idx / 8));
      return (B and Shift_Left (Cake.U8 (1), Natural (Idx mod 8))) /= 0;
   end Bitmap_Get;

   procedure Bitmap_Set (Bm : Cake.U64; Idx : Cake.U64; Val : Boolean) is
      A   : Cake.U64;
      B   : Cake.U8;
      Bit : Cake.U8;
   begin
      A := Bm + Idx / 8;
      B := Cake.U8 (Get8 (A));
      Bit := Shift_Left (Cake.U8 (1), Natural (Idx mod 8));
      if Val then
         B := B or Bit;
      else
         B := B and not Bit;
      end if;
      Write8 (A, B);
   end Bitmap_Set;

   function Alloc_Block return Cake.U64 is
      Gd    : Cake.U64;
      Bm    : Cake.U64;
      Limit : Cake.U64;
   begin
      Gd := Gd_Addr (0);
      Bm := Blk_Addr (Get32 (Gd));
      Limit := X.Blocks_Count;
      if Limit > X.Blocks_Per_Group then
         Limit := X.Blocks_Per_Group;
      end if;
      for I in Cake.U64 range 0 .. Limit - 1 loop
         if not Bitmap_Get (Bm, I) then
            Bitmap_Set (Bm, I, True);
            Write16 (Gd + 16#0C#, Get16 (Gd + 16#0C#) - 1);
            Write32 (X.Sb + 16#0C#, Get32 (X.Sb + 16#0C#) - 1);
            return I;
         end if;
      end loop;
      return 0;
   end Alloc_Block;

   procedure Free_Block (Blk : Cake.U64) is
      Gd : Cake.U64;
      Bm : Cake.U64;
   begin
      Gd := Gd_Addr (0);
      Bm := Blk_Addr (Get32 (Gd));
      Bitmap_Set (Bm, Blk, False);
      Write16 (Gd + 16#0C#, Get16 (Gd + 16#0C#) + 1);
      Write32 (X.Sb + 16#0C#, Get32 (X.Sb + 16#0C#) + 1);
   end Free_Block;

   function Alloc_Inode return Cake.U64 is
      Gd    : Cake.U64;
      Bm    : Cake.U64;
      Limit : Cake.U64;
   begin
      Gd := Gd_Addr (0);
      Bm := Blk_Addr (Get32 (Gd + 4));
      Limit := X.Inodes_Count;
      if Limit > X.Inodes_Per_Group then
         Limit := X.Inodes_Per_Group;
      end if;
      for I in Cake.U64 range 0 .. Limit - 1 loop
         if not Bitmap_Get (Bm, I) then
            Bitmap_Set (Bm, I, True);
            Write16 (Gd + 16#0E#, Get16 (Gd + 16#0E#) - 1);
            Write32 (X.Sb + 16#10#, Get32 (X.Sb + 16#10#) - 1);
            return I + 1;
         end if;
      end loop;
      return 0;
   end Alloc_Inode;

   procedure Free_Inode (Ino : Cake.U64) is
      Gd : Cake.U64;
      Bm : Cake.U64;
   begin
      Gd := Gd_Addr (0);
      Bm := Blk_Addr (Get32 (Gd + 4));
      Bitmap_Set (Bm, Ino - 1, False);
      Write16 (Gd + 16#0E#, Get16 (Gd + 16#0E#) + 1);
      Write32 (X.Sb + 16#10#, Get32 (X.Sb + 16#10#) + 1);
   end Free_Inode;

   procedure Zero_Block (Blk : Cake.U64) is
      A : Cake.U64;
   begin
      A := Blk_Addr (Blk);
      for I in Cake.U64 range 0 .. X.Block_Size - 1 loop
         Write8 (A + I, 0);
      end loop;
   end Zero_Block;

   function Inode_Addr (Ino : Cake.U64) return Cake.U64 is
      Group : Cake.U64;
      Index : Cake.U64;
      Itab  : Cake.U64;
   begin
      if Ino = 0 or else X.Inodes_Per_Group = 0 then
         return 0;
      end if;
      Group := (Ino - 1) / X.Inodes_Per_Group;
      Index := (Ino - 1) mod X.Inodes_Per_Group;
      Itab := Get32 (Blk_Addr (X.Gdt_Block) + Group * X.Desc_Size + 8);
      if Itab = 0 or else Itab >= X.Blocks_Count then
         return 0;
      end if;
      return X.Base + Itab * X.Block_Size + Index * X.Inode_Size;
   end Inode_Addr;

   function Map_Block (Iaddr : Cake.U64; Lblk : Cake.U64) return Cake.U64 is
      Cur     : Cake.U64 := Iaddr + 16#28#;
      Entries : Cake.U64;
      Depth   : Cake.U64;
      Ent     : Cake.U64;
      Eblk    : Cake.U64;
      Elen    : Cake.U64;
      Estart  : Cake.U64;
      Best    : Cake.U64;
      Leaf    : Cake.U64;
      I       : Cake.U64;
   begin
      for D in 1 .. 5 loop
         if Get16 (Cur) /= 16#F30A# then
            return 0;
         end if;
         Entries := Get16 (Cur + 2);
         Depth := Get16 (Cur + 6);
         if Depth = 0 then
            I := 0;
            while I < Entries loop
               Ent := Cur + 12 + I * 12;
               Eblk := Get32 (Ent);
               Elen := Get16 (Ent + 4) and 16#7FFF#;
               Estart := Shift_Left (Get16 (Ent + 6), 32) or Get32 (Ent + 8);
               if Lblk >= Eblk and then Lblk < Eblk + Elen then
                  return Estart + (Lblk - Eblk);
               end if;
               I := I + 1;
            end loop;
            return 0;
         else
            Best := 0;
            I := 0;
            while I < Entries loop
               Ent := Cur + 12 + I * 12;
               if Get32 (Ent) <= Lblk then
                  Best := Ent;
               end if;
               I := I + 1;
            end loop;
            if Best = 0 then
               return 0;
            end if;
            Leaf := Shift_Left (Get16 (Best + 8), 32) or Get32 (Best + 4);
            Cur := Blk_Addr (Leaf);
         end if;
      end loop;
      return 0;
   end Map_Block;

   function Read (Ino : Inode_Id; Offset : Cake.U64;
                  Buffer : System.Address; Max : Cake.U64) return Read_Result
   is
      Iaddr : Cake.U64;
      Size  : Cake.U64;
      Dst   : constant Cake.U64 := To_U64 (Buffer);
      Done  : Cake.U64 := 0;
      Pos   : Cake.U64 := Offset;
      Lblk  : Cake.U64;
      Pblk  : Cake.U64;
      Off   : Cake.U64;
      Take  : Cake.U64;
      Src   : Cake.U64;
   begin
      Iaddr := Inode_Addr (Cake.U64 (Ino));
      if Iaddr = 0 then
         return (Ok => False, Len => 0);
      end if;
      Size := Get32 (Iaddr + 4);
      if Offset >= Size then
         return (Ok => True, Len => 0);
      end if;
      while Pos < Size and then Done < Max loop
         Lblk := Pos / X.Block_Size;
         Off := Pos mod X.Block_Size;
         Pblk := Map_Block (Iaddr, Lblk);
         if Pblk = 0 then
            exit;
         end if;
         Take := Cake.U64'Min (Max - Done,
                 Cake.U64'Min (Size - Pos, X.Block_Size - Off));
         Src := Blk_Addr (Pblk) + Off;
         for I in Cake.U64 range 0 .. Take - 1 loop
            As_Byte (To_Addr (Dst + Done + I)).all :=
              As_Byte (To_Addr (Src + I)).all;
         end loop;
         Done := Done + Take;
         Pos := Pos + Take;
      end loop;
      return (Ok => True, Len => Done);
   end Read;

   procedure Next_Pos (Pos : in out Cake.U64; Rec_Len : Cake.U64) is
      Off : Cake.U64;
   begin
      Off := Pos mod X.Block_Size;
      if Off + Rec_Len >= X.Block_Size then
         Pos := (Pos / X.Block_Size + 1) * X.Block_Size;
      else
         Pos := Pos + Rec_Len;
      end if;
   end Next_Pos;

   function Find_In_Dir (Dir_Ino : Cake.U64; Name : String) return Cake.U64 is
      Iaddr   : Cake.U64;
      Size    : Cake.U64;
      Pos     : Cake.U64 := 0;
      Pblk    : Cake.U64;
      Ent     : Cake.U64;
      Ino_Num : Cake.U64;
      Rec_Len : Cake.U64;
      Nlen    : Cake.U64;
      Match   : Boolean;
   begin
      Iaddr := Inode_Addr (Dir_Ino);
      if Iaddr = 0 then
         return 0;
      end if;
      Size := Get32 (Iaddr + 4);
      while Pos < Size loop
         Pblk := Map_Block (Iaddr, Pos / X.Block_Size);
         Ent := Blk_Addr (Pblk) + (Pos mod X.Block_Size);
         Ino_Num := Get32 (Ent);
         Rec_Len := Get16 (Ent + 4);
         Nlen := Get8 (Ent + 6);
         if Rec_Len = 0 then
            return 0;
         end if;
         if Ino_Num /= 0 and then Nlen = Cake.U64 (Name'Length) then
            Match := True;
            for J in Cake.U64 range 0 .. Nlen - 1 loop
               if Character'Val (Get8 (Ent + 8 + J))
                 /= Name (Name'First + Natural (J))
               then
                  Match := False;
                  exit;
               end if;
            end loop;
            if Match then
               return Ino_Num;
            end if;
         end if;
         Next_Pos (Pos, Rec_Len);
      end loop;
      return 0;
   end Find_In_Dir;

   function Lookup (Path : String; S : out Stat) return Inode_Id is
      Cur   : Cake.U64 := 2;
      I     : Natural;
      Start : Natural;
      Last  : Natural;
      Nxt   : Cake.U64;
      Iaddr : Cake.U64;
   begin
      S := (Ino => No_Inode, Size => 0, Mode => 0, others => <>);
      if Path'Length = 0 then
         return No_Inode;
      end if;
      I := Path'First;
      if Path (I) = '/' then
         I := I + 1;
      end if;
      while I <= Path'Last loop
         Start := I;
         while I <= Path'Last and then Path (I) /= '/' loop
            I := I + 1;
         end loop;
         Last := I - 1;
         if Last >= Start then
            Nxt := Find_In_Dir (Cur, Path (Start .. Last));
            if Nxt = 0 then
               return No_Inode;
            end if;
            Cur := Nxt;
         end if;
         while I <= Path'Last and then Path (I) = '/' loop
            I := I + 1;
         end loop;
      end loop;
      Iaddr := Inode_Addr (Cur);
      if Iaddr = 0 then
         return No_Inode;
      end if;
      S.Ino := Inode_Id (Cur);
      S.Size := Get32 (Iaddr + 4);
      S.Uid := Cake.U32 (Get16 (Iaddr + 2));
      S.Gid := Cake.U32 (Get16 (Iaddr + 24));
      S.Perm := Cake.U32 (Get16 (Iaddr) and 16#1FF#);
      if (Get16 (Iaddr) and 16#F000#) = 16#4000# then
         S.Mode := 2;
      else
         S.Mode := 1;
      end if;
      return S.Ino;
   end Lookup;

   function Readdir (Dir_Ino : Inode_Id; Idx : Natural;
                     E : out Dir_Entry) return Boolean
   is
      Iaddr   : Cake.U64;
      Size    : Cake.U64;
      Pos     : Cake.U64 := 0;
      Count   : Natural := 0;
      Ent     : Cake.U64;
      Ino_Num : Cake.U64;
      Rec_Len : Cake.U64;
      Nlen    : Cake.U64;
      Ftype   : Cake.U64;
      Faddr   : Cake.U64;
   begin
      E := (Name => (others => ' '), Nlen => 0, Ino => No_Inode,
            Size => 0, Is_Dir => False);
      Iaddr := Inode_Addr (Cake.U64 (Dir_Ino));
      if Iaddr = 0 then
         return False;
      end if;
      Size := Get32 (Iaddr + 4);
      while Pos < Size loop
         Ent := Blk_Addr (Map_Block (Iaddr, Pos / X.Block_Size))
                + (Pos mod X.Block_Size);
         Ino_Num := Get32 (Ent);
         Rec_Len := Get16 (Ent + 4);
         Nlen := Get8 (Ent + 6);
         Ftype := Get8 (Ent + 7);
         if Rec_Len = 0 then
            return False;
         end if;
         if Ino_Num /= 0 then
            if Count = Idx then
               for J in Cake.U64 range 0 .. Cake.U64'Min (Nlen, 12) - 1 loop
                  E.Name (Natural (J) + 1) :=
                    Character'Val (Get8 (Ent + 8 + J));
               end loop;
               E.Nlen := Natural (Cake.U64'Min (Nlen, 12));
               E.Ino := Inode_Id (Ino_Num);
               E.Is_Dir := Ftype = 2;
               Faddr := Inode_Addr (Ino_Num);
               if Faddr /= 0 then
                  E.Size := Get32 (Faddr + 4);
               end if;
               return True;
            end if;
            Count := Count + 1;
         end if;
         Next_Pos (Pos, Rec_Len);
      end loop;
      return False;
   end Readdir;
   function Align (V : Cake.U64; A : Cake.U64) return Cake.U64 is
   begin
      return (V + A - 1) and not (A - 1);
   end Align;

   procedure Add_Extent (Iaddr : Cake.U64; Lblk : Cake.U64; Pblk : Cake.U64) is
      Hdr     : constant Cake.U64 := Iaddr + 16#28#;
      Entries : constant Cake.U64 := Get16 (Hdr + 2);
      Max_E   : constant Cake.U64 := Get16 (Hdr + 4);
   begin
      if Entries >= Max_E then
         return;
      end if;
      declare
         Ent : constant Cake.U64 := Hdr + 12 + Entries * 12;
      begin
         Write32 (Ent, Lblk);
         Write16 (Ent + 4, 1);
         Write16 (Ent + 6, 0);
         Write32 (Ent + 8, Pblk);
      end;
      Write16 (Hdr + 2, Entries + 1);
   end Add_Extent;

   function Ensure_Block (Iaddr : Cake.U64; Lblk : Cake.U64) return Cake.U64 is
      Pblk : Cake.U64;
      Nb   : Cake.U64;
   begin
      Pblk := Map_Block (Iaddr, Lblk);
      if Pblk /= 0 then
         return Pblk;
      end if;
      Nb := Alloc_Block;
      if Nb = 0 then
         return 0;
      end if;
      Zero_Block (Nb);
      Add_Extent (Iaddr, Lblk, Nb);
      Write32 (Iaddr + 16#1C#, Get32 (Iaddr + 16#1C#) + X.Block_Size / 512);
      return Nb;
   end Ensure_Block;

   procedure Init_Dir_Block (Blk : Cake.U64; Self_Ino : Cake.U64;
                             Parent_Ino : Cake.U64)
   is
      B : constant Cake.U64 := Blk_Addr (Blk);
   begin
      Write32 (B, Self_Ino);
      Write16 (B + 4, 12);
      Write8 (B + 6, 1);
      Write8 (B + 7, 2);
      Write8 (B + 8, Character'Pos ('.'));
      Write32 (B + 12, Parent_Ino);
      Write16 (B + 16, X.Block_Size - 12);
      Write8 (B + 18, 2);
      Write8 (B + 19, 2);
      Write8 (B + 20, Character'Pos ('.'));
      Write8 (B + 21, Character'Pos ('.'));
   end Init_Dir_Block;

   procedure Setup_Inode (Ino : Cake.U64; Is_Dir : Boolean; Blk : Cake.U64) is
      Ia : constant Cake.U64 := Inode_Addr (Ino);
   begin
      for I in Cake.U64 range 0 .. X.Inode_Size - 1 loop
         Write8 (Ia + I, 0);
      end loop;
      if Is_Dir then
         Write16 (Ia + 16#00#, 16#41ED#);
         Write32 (Ia + 16#04#, X.Block_Size);
         Write16 (Ia + 16#1A#, 3);
         Write32 (Ia + 16#1C#, X.Block_Size / 512);
         Write32 (Ia + 16#20#, 16#0008_0000#);
         Write16 (Ia + 16#28#, 16#F30A#);
         Write16 (Ia + 16#2A#, 1);
         Write16 (Ia + 16#2C#, 4);
         Write16 (Ia + 16#2E#, 0);
         Write32 (Ia + 16#34#, 0);
         Write16 (Ia + 16#38#, 1);
         Write16 (Ia + 16#3A#, 0);
         Write32 (Ia + 16#3C#, Blk);
      else
         Write16 (Ia + 16#00#, 16#81A4#);
         Write32 (Ia + 16#04#, 0);
         Write16 (Ia + 16#1A#, 1);
         Write32 (Ia + 16#1C#, 0);
         Write32 (Ia + 16#20#, 16#0008_0000#);
         Write16 (Ia + 16#28#, 16#F30A#);
         Write16 (Ia + 16#2A#, 0);
         Write16 (Ia + 16#2C#, 4);
         Write16 (Ia + 16#2E#, 0);
      end if;
      Write32 (Ia + 16#08#, 16#6000_0000#);
      Write32 (Ia + 16#0C#, 16#6000_0000#);
      Write32 (Ia + 16#10#, 16#6000_0000#);
   end Setup_Inode;

   function Dir_Grow_And_Add (Parent : Cake.U64; Name : String;
                              Child : Cake.U64; Is_Dir : Boolean) return Boolean
   is
      Iaddr    : constant Cake.U64 := Inode_Addr (Parent);
      Size     : constant Cake.U64 := Get32 (Iaddr + 4);
      New_Lblk : constant Cake.U64 := Size / X.Block_Size;
      Nb       : Cake.U64;
      Ftype    : constant Cake.U8 := (if Is_Dir then 2 else 1);
      B        : Cake.U64;
   begin
      Nb := Alloc_Block;
      if Nb = 0 then
         return False;
      end if;
      Zero_Block (Nb);
      Add_Extent (Iaddr, New_Lblk, Nb);
      Write32 (Iaddr + 4, Size + X.Block_Size);
      Write32 (Iaddr + 16#1C#, Get32 (Iaddr + 16#1C#) + X.Block_Size / 512);
      B := Blk_Addr (Nb);
      Write32 (B, Child);
      Write16 (B + 4, X.Block_Size);
      Write8 (B + 6, Cake.U8 (Name'Length));
      Write8 (B + 7, Ftype);
      for J in Natural range 0 .. Name'Length - 1 loop
         Write8 (B + 8 + Cake.U64 (J),
                 Cake.U8 (Character'Pos (Name (Name'First + J))));
      end loop;
      return True;
   end Dir_Grow_And_Add;

   function Dir_Add (Parent : Cake.U64; Name : String; Child : Cake.U64;
                     Is_Dir : Boolean) return Boolean
   is
      Iaddr   : constant Cake.U64 := Inode_Addr (Parent);
      Size    : constant Cake.U64 := Get32 (Iaddr + 4);
      Nblocks : Cake.U64;
      Needed  : constant Cake.U64 := Align (8 + Cake.U64 (Name'Length), 4);
      Ftype   : constant Cake.U8 := (if Is_Dir then 2 else 1);
      Pblk    : Cake.U64;
      Baddr   : Cake.U64;
      Off     : Cake.U64;
      Ent     : Cake.U64;
      Ino_Num : Cake.U64;
      Rec_Len : Cake.U64;
      Nlen    : Cake.U64;
      Used    : Cake.U64;
      Ne      : Cake.U64;
   begin
      if Size = 0 then
         Nblocks := 0;
      else
         Nblocks := (Size + X.Block_Size - 1) / X.Block_Size;
      end if;
      if Nblocks > 0 then
         for Lb in Cake.U64 range 0 .. Nblocks - 1 loop
            Pblk := Map_Block (Iaddr, Lb);
            if Pblk /= 0 then
               Baddr := Blk_Addr (Pblk);
               Off := 0;
               while Off + 8 <= X.Block_Size loop
                  Ent := Baddr + Off;
                  Ino_Num := Get32 (Ent);
                  Rec_Len := Get16 (Ent + 4);
                  Nlen := Get8 (Ent + 6);
                  exit when Rec_Len < 8;
                  if Ino_Num = 0 then
                     Used := 0;
                  else
                     Used := Align (8 + Nlen, 4);
                  end if;
                  if Rec_Len - Used >= Needed then
                     if Ino_Num /= 0 then
                        Write16 (Ent + 4, Used);
                     end if;
                     Ne := Ent + Used;
                     Write32 (Ne, Child);
                     Write16 (Ne + 4, Rec_Len - Used);
                     Write8 (Ne + 6, Cake.U8 (Name'Length));
                     Write8 (Ne + 7, Ftype);
                     for J in Natural range 0 .. Name'Length - 1 loop
                        Write8 (Ne + 8 + Cake.U64 (J),
                                Cake.U8 (Character'Pos (Name (Name'First + J))));
                     end loop;
                     return True;
                  end if;
                  Off := Off + Rec_Len;
               end loop;
            end if;
         end loop;
      end if;
      return Dir_Grow_And_Add (Parent, Name, Child, Is_Dir);
   end Dir_Add;

   function Dir_Remove (Parent : Cake.U64; Name : String) return Boolean is
      Iaddr   : constant Cake.U64 := Inode_Addr (Parent);
      Size    : constant Cake.U64 := Get32 (Iaddr + 4);
      Nblocks : Cake.U64;
      Pblk    : Cake.U64;
      Baddr   : Cake.U64;
      Off     : Cake.U64;
      Ent     : Cake.U64;
      Ino_Num : Cake.U64;
      Rec_Len : Cake.U64;
      Nlen    : Cake.U64;
      Match   : Boolean;
   begin
      if Size = 0 then
         Nblocks := 0;
      else
         Nblocks := (Size + X.Block_Size - 1) / X.Block_Size;
      end if;
      if Nblocks > 0 then
         for Lb in Cake.U64 range 0 .. Nblocks - 1 loop
            Pblk := Map_Block (Iaddr, Lb);
            if Pblk /= 0 then
               Baddr := Blk_Addr (Pblk);
               Off := 0;
               while Off + 8 <= X.Block_Size loop
                  Ent := Baddr + Off;
                  Ino_Num := Get32 (Ent);
                  Rec_Len := Get16 (Ent + 4);
                  Nlen := Get8 (Ent + 6);
                  exit when Rec_Len < 8;
                  if Ino_Num /= 0 and then Nlen = Cake.U64 (Name'Length) then
                     Match := True;
                     for J in Natural range 0 .. Name'Length - 1 loop
                        if Character'Val (Get8 (Ent + 8 + Cake.U64 (J)))
                          /= Name (Name'First + J)
                        then
                           Match := False;
                           exit;
                        end if;
                     end loop;
                     if Match then
                        Write32 (Ent, 0);
                        return True;
                     end if;
                  end if;
                  Off := Off + Rec_Len;
               end loop;
            end if;
         end loop;
      end if;
      return False;
   end Dir_Remove;

   procedure Free_Inode_Blocks (Ino : Cake.U64) is
      Iaddr   : constant Cake.U64 := Inode_Addr (Ino);
      Hdr     : constant Cake.U64 := Iaddr + 16#28#;
      Entries : Cake.U64;
      Depth   : Cake.U64;
   begin
      if Get16 (Hdr) /= 16#F30A# then
         return;
      end if;
      Entries := Get16 (Hdr + 2);
      Depth := Get16 (Hdr + 6);
      if Depth = 0 and then Entries > 0 then
         for I in Cake.U64 range 0 .. Entries - 1 loop
            declare
               Ent    : constant Cake.U64 := Hdr + 12 + I * 12;
               Elen   : constant Cake.U64 := Get16 (Ent + 4) and 16#7FFF#;
               Estart : constant Cake.U64 :=
                 Shift_Left (Get16 (Ent + 6), 32) or Get32 (Ent + 8);
            begin
               if Elen > 0 then
                  for K in Cake.U64 range 0 .. Elen - 1 loop
                     Free_Block (Estart + K);
                  end loop;
               end if;
            end;
         end loop;
      end if;
      Write16 (Hdr + 2, 0);
   end Free_Inode_Blocks;

   procedure Split_Path (Path : String; Pp : out String; Pl : out Natural;
                         Lf : out String; Ll : out Natural)
   is
      Last_Slash : Natural := 0;
   begin
      Pp := (others => ' ');
      Lf := (others => ' ');
      Pl := 0;
      Ll := 0;
      for I in Path'Range loop
         if Path (I) = '/' then
            Last_Slash := I;
         end if;
      end loop;
      if Last_Slash = 0 then
         Pp (1) := '/';
         Pl := 1;
         for I in Path'Range loop
            Ll := Ll + 1;
            Lf (Ll) := Path (I);
         end loop;
      else
         for I in 0 .. Last_Slash - Path'First loop
            Pl := Pl + 1;
            Pp (Pl) := Path (Path'First + I);
         end loop;
         if Pl > 1 and then Pp (Pl) = '/' then
            Pl := Pl - 1;
         end if;
         if Pl = 0 then
            Pp (1) := '/';
            Pl := 1;
         end if;
         for I in Last_Slash + 1 .. Path'Last loop
            Ll := Ll + 1;
            Lf (Ll) := Path (I);
         end loop;
      end if;
   end Split_Path;

   function Create (Path : String; Is_Dir : Boolean) return Inode_Id is
      Pp : String (1 .. 96);
      Lf : String (1 .. 64);
      Pl : Natural;
      Ll : Natural;
      S  : Stat;
      Parent_Ino : Inode_Id;
      New_Ino    : Cake.U64;
      Tmp        : Stat;
      Nb         : Cake.U64;
   begin
      Split_Path (Path, Pp, Pl, Lf, Ll);
      if Ll = 0 or else Ll > 60 then
         return No_Inode;
      end if;
      Parent_Ino := Lookup (Pp (1 .. Pl), S);
      if Parent_Ino = No_Inode or else S.Mode /= 2 then
         return No_Inode;
      end if;
      if Lookup (Path, Tmp) /= No_Inode then
         return No_Inode;
      end if;
      New_Ino := Alloc_Inode;
      if New_Ino = 0 then
         return No_Inode;
      end if;
      if Is_Dir then
         Nb := Alloc_Block;
         if Nb = 0 then
            Free_Inode (New_Ino);
            return No_Inode;
         end if;
         Zero_Block (Nb);
         Init_Dir_Block (Nb, New_Ino, Cake.U64 (Parent_Ino));
         Setup_Inode (New_Ino, True, Nb);
      else
         Setup_Inode (New_Ino, False, 0);
      end if;
      if not Dir_Add (Cake.U64 (Parent_Ino), Lf (1 .. Ll), New_Ino, Is_Dir) then
         Free_Inode (New_Ino);
         return No_Inode;
      end if;
      if Is_Dir then
         declare
            Pia : constant Cake.U64 := Inode_Addr (Cake.U64 (Parent_Ino));
         begin
            Write16 (Pia + 16#1A#, Get16 (Pia + 16#1A#) + 1);
         end;
      end if;
      return Inode_Id (New_Ino);
   end Create;

   function Write (Ino : Inode_Id; Offset : Cake.U64;
                   Buffer : System.Address; Len : Cake.U64) return Read_Result
   is
      Iaddr : constant Cake.U64 := Inode_Addr (Cake.U64 (Ino));
      Src   : constant Cake.U64 := To_U64 (Buffer);
      Done  : Cake.U64 := 0;
      Pos   : Cake.U64 := Offset;
      Lblk  : Cake.U64;
      Off   : Cake.U64;
      Pblk  : Cake.U64;
      Take  : Cake.U64;
   begin
      if Iaddr = 0 then
         return (Ok => False, Len => 0);
      end if;
      while Done < Len loop
         Lblk := Pos / X.Block_Size;
         Off := Pos mod X.Block_Size;
         Pblk := Ensure_Block (Iaddr, Lblk);
         if Pblk = 0 then
            exit;
         end if;
         Take := Len - Done;
         if Take > X.Block_Size - Off then
            Take := X.Block_Size - Off;
         end if;
         for I in Cake.U64 range 0 .. Take - 1 loop
            Write8 (Blk_Addr (Pblk) + Off + I,
                    As_Byte (To_Addr (Src + Done + I)).all);
         end loop;
         Done := Done + Take;
         Pos := Pos + Take;
      end loop;
      if Pos > Get32 (Iaddr + 4) then
         Write32 (Iaddr + 4, Pos);
      end if;
      Write32 (Iaddr + 16#10#, 16#6000_0000#);
      return (Ok => True, Len => Done);
   end Write;

   function Delete (Path : String) return Boolean is
      Pp : String (1 .. 96);
      Lf : String (1 .. 64);
      Pl : Natural;
      Ll : Natural;
      S  : Stat;
      Cs : Stat;
      Parent_Ino : Inode_Id;
      Child_Ino  : Inode_Id;
   begin
      Split_Path (Path, Pp, Pl, Lf, Ll);
      if Ll = 0 then
         return False;
      end if;
      Parent_Ino := Lookup (Pp (1 .. Pl), S);
      if Parent_Ino = No_Inode then
         return False;
      end if;
      Child_Ino := Lookup (Path, Cs);
      if Child_Ino = No_Inode then
         return False;
      end if;
      if Cs.Mode = 2 then
         return False;
      end if;
      if not Dir_Remove (Cake.U64 (Parent_Ino), Lf (1 .. Ll)) then
         return False;
      end if;
      Free_Inode_Blocks (Cake.U64 (Child_Ino));
      Free_Inode (Cake.U64 (Child_Ino));
      return True;
   end Delete;
   procedure Disk_Usage (Total, Free : out Cake.U64) is
   begin
      if X.Blocks_Count = 0 then
         Total := 0;
         Free := 0;
         return;
      end if;
      Total := X.Blocks_Count * X.Block_Size;
      Free := Get32 (X.Sb + 16#0C#) * X.Block_Size;
   end Disk_Usage;
procedure Flush_Dirty is
      Count : Cake.U64 := 0;
   begin
      for S in 0 .. N_Slots - 1 loop
         if Slot_Dirty (S) then
            declare
               Byte_Off : constant Cake.U64 := Slot_Blk (S) * X.Block_Size;
            begin
               Cake.Arch.ATA.Write_Sectors
                 (Cake.U32 (Byte_Off / 512), Cake.U8 (X.Block_Size / 512),
                  To_Addr (Slot_Mem (S)));
            end;
            Slot_Dirty (S) := False;
            Count := Count + 1;
         end if;
      end loop;
      if Count > 0 then
         Debug.Put ("flush: ");
         Debug.Dec (Count);
         Debug.Line (" block writed");
      end if;
   end Flush_Dirty;
   
   function Chown (Path : String; Uid, Gid : Cake.U32) return Boolean is
      S     : Cake.FS.Stat;
      Ino   : Cake.U64;
      Iaddr : Cake.U64;
   begin
      Ino := Cake.U64 (Lookup (Path, S));
      if Ino = 0 then
         return False;
      end if;
      Iaddr := Inode_Addr (Ino);
      if Iaddr = 0 then
         return False;
      end if;
      Write16 (Iaddr + 2, Cake.U64 (Uid and 16#FFFF#));
      Write16 (Iaddr + 24, Cake.U64 (Gid and 16#FFFF#));
      return True;
   end Chown;

   function Chmod (Path : String; Mode : Cake.U32) return Boolean is
      S     : Cake.FS.Stat;
      Ino   : Cake.U64;
      Iaddr : Cake.U64;
      Old   : Cake.U64;
   begin
      Ino := Cake.U64 (Lookup (Path, S));
      if Ino = 0 then
         return False;
      end if;
      Iaddr := Inode_Addr (Ino);
      if Iaddr = 0 then
         return False;
      end if;
      Old := Get16 (Iaddr);
      Write16 (Iaddr, (Old and 16#F000#) or (Cake.U64 (Mode) and 16#0FFF#));
      return True;
   end Chmod;
end Cake.FS.Ext4;
