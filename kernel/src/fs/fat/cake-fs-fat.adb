with System; use System;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;
with Cake.Debug;

package body Cake.FS.Fat is
   package Debug renames Cake.Debug;

   type Byte_A is access all Cake.U8;
   for Byte_A'Storage_Size use 0;
   function As_Byte is new Ada.Unchecked_Conversion (System.Address, Byte_A);

   function To_Addr is new Ada.Unchecked_Conversion (Cake.U64, System.Address);
   function To_U64 is new Ada.Unchecked_Conversion (System.Address, Cake.U64);

   Ino_Tag : constant Cake.U64 := 2 * 2 ** 56;
   Ino_Mask : constant Cake.U64 := 16#00FF_FFFF_FFFF_FFFF#;

   function Get8 (A : Cake.U64) return Cake.U64 is
   begin
      return Cake.U64 (As_Byte (To_Addr (A)).all);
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

   procedure Put8 (A : Cake.U64; V : Cake.U8) is
   begin
      As_Byte (To_Addr (A)).all := V;
   end Put8;

   procedure Put16 (A : Cake.U64; V : Cake.U16) is
   begin
      Put8 (A, Cake.U8 (V and 16#FF#));
      Put8 (A + 1, Cake.U8 (Shift_Right (V, 8)));
   end Put16;

   procedure Put32 (A : Cake.U64; V : Cake.U32) is
   begin
      Put8 (A, Cake.U8 (V and 16#FF#));
      Put8 (A + 1, Cake.U8 (Shift_Right (V, 8) and 16#FF#));
      Put8 (A + 2, Cake.U8 (Shift_Right (V, 16) and 16#FF#));
      Put8 (A + 3, Cake.U8 (Shift_Right (V, 24) and 16#FF#));
   end Put32;

   type Node is record
      Used    : Boolean;
      Cluster : Cake.U32;
      Off     : Cake.U64;
      Size    : Cake.U64;
      Mode    : Cake.U32;
   end record;

   Nodes : array (1 .. 512) of Node;
   Node_Count : Cake.U32 := 0;

   function Mk_Ino (I : Cake.U32) return Inode_Id is
   begin
      return Inode_Id (Ino_Tag or Cake.U64 (I));
   end Mk_Ino;

   function Node_Idx (I : Inode_Id) return Natural is
   begin
      return Natural (Cake.U64 (I) and Ino_Mask);
   end Node_Idx;

   function Is_Fat_Ino (I : Inode_Id) return Boolean is
   begin
      return (Cake.U64 (I) and not Ino_Mask) = Ino_Tag;
   end Is_Fat_Ino;

   function Add_Node (Clus : Cake.U32; O : Cake.U64;
                      Sz : Cake.U64; M : Cake.U32) return Inode_Id is
   begin
      for I in 1 .. Node_Count loop
         if Nodes (Natural (I)).Cluster = Clus
           and then Nodes (Natural (I)).Off = O
         then
            Nodes (Natural (I)).Used := True;
            Nodes (Natural (I)).Size := Sz;
            Nodes (Natural (I)).Mode := M;
            return Mk_Ino (I);
         end if;
      end loop;
      if Node_Count >= 512 then
         return No_Inode;
      end if;
      Node_Count := Node_Count + 1;
      Nodes (Natural (Node_Count)) :=
        (Used => True, Cluster => Clus, Off => O, Size => Sz, Mode => M);
      return Mk_Ino (Node_Count);
   end Add_Node;

   type Ctx is record
      Base        : Cake.U64;
      Bytes_Sec   : Cake.U32;
      Sec_Cluster : Cake.U32;
      Root_Clus   : Cake.U32;
      Fat_Off     : Cake.U64;
      Data_Off    : Cake.U64;
      Clus_Bytes  : Cake.U64;
      Total_Clus  : Cake.U32;
      Fat_Sz      : Cake.U64;
      Num_Fats    : Cake.U64;
   end record;

   Fat : Ctx;

   function Clus_Off (C : Cake.U32) return Cake.U64 is
   begin
      return Fat.Data_Off + Cake.U64 (C - 2) * Fat.Clus_Bytes;
   end Clus_Off;

   function Next_Clus (C : Cake.U32) return Cake.U32 is
   begin
      return Cake.U32 (Get32 (Fat.Fat_Off + Cake.U64 (C) * 4) and 16#0FFF_FFFF#);
   end Next_Clus;

   procedure Set_Fat (C : Cake.U32; Val : Cake.U32) is
      Off : constant Cake.U64 := Cake.U64 (C) * 4;
      Old : constant Cake.U32 := Cake.U32 (Get32 (Fat.Fat_Off + Off));
      V   : constant Cake.U32 := (Val and 16#0FFF_FFFF#) or (Old and 16#F000_0000#);
   begin
      for K in 0 .. Fat.Num_Fats - 1 loop
         Put32 (Fat.Fat_Off + K * Fat.Fat_Sz + Off, V);
      end loop;
   end Set_Fat;

   procedure Zero_Clus (C : Cake.U32) is
      B : constant Cake.U64 := Clus_Off (C);
   begin
      for I in Cake.U64 range 0 .. Fat.Clus_Bytes - 1 loop
         Put8 (B + I, 0);
      end loop;
   end Zero_Clus;

   function Alloc_Clus return Cake.U32 is
   begin
      for C in Cake.U32 range 2 .. Fat.Total_Clus + 1 loop
         if Next_Clus (C) = 0 then
            Set_Fat (C, 16#0FFF_FFFF#);
            Zero_Clus (C);
            return C;
         end if;
      end loop;
      return 0;
   end Alloc_Clus;
   
   function Low (C : Character) return Character is
   begin
      if C >= 'A' and then C <= 'Z' then
         return Character'Val (Character'Pos (C) + 32);
      end if;
      return C;
   end Low;
   
   function Up (C : Character) return Character is
   begin
      if C >= 'a' and then C <= 'z' then
         return Character'Val (Character'Pos (C) - 32);
      end if;
      return C;
   end Up;

   function Eq_Ignore (A : String; B : String) return Boolean is
   begin
      if A'Length /= B'Length then
         return False;
      end if;
      for I in 0 .. A'Length - 1 loop
         if Up (A (A'First + I)) /= Up (B (B'First + I)) then
            return False;
         end if;
      end loop;
      return True;
   end Eq_Ignore;

   LFN_Off : constant array (0 .. 12) of Natural :=
     (1, 3, 5, 7, 9, 14, 16, 18, 20, 22, 24, 28, 30);

   procedure LFN_Put (E : Cake.U64; Seq : Cake.U8;
                      Buf : in out String; Len : in out Natural)
   is
      Base : constant Natural := (Natural (Seq and 16#1F#) - 1) * 13;
      Ch   : Cake.U8;
      Pos  : Natural;
   begin
      for K in 0 .. 12 loop
         Ch := Cake.U8 (Get8 (E + Cake.U64 (LFN_Off (K))));
         exit when Ch = 0 or else Ch = 16#FF#;
         Pos := Base + K + 1;
         if Pos <= Buf'Length then
            Buf (Pos) := Character'Val (Ch);
            if Pos > Len then
               Len := Pos;
            end if;
         end if;
      end loop;
   end LFN_Put;

   procedure To_83 (Src : String; Dst : out String) is
      Dot : Natural := 0;
      K   : Natural;
   begin
      Dst := (others => ' ');
      for I in Src'Range loop
         if Src (I) = '.' then
            Dot := I;
         end if;
      end loop;
      if Dot = 0 or else Dot = Src'First then
         K := 0;
         for I in Src'Range loop
            exit when K >= 8;
            K := K + 1;
            Dst (K) := Up (Src (I));
         end loop;
      else
         K := 0;
         for I in Src'First .. Dot - 1 loop
            exit when K >= 8;
            K := K + 1;
            Dst (K) := Up (Src (I));
         end loop;
         K := 8;
         for I in Dot + 1 .. Src'Last loop
            exit when K >= 11;
            K := K + 1;
            Dst (K) := Up (Src (I));
         end loop;
      end if;
   end To_83;

   function Mount (Data : System.Address; Size : Cake.U64) return Fs_Handle is
      Base    : constant Cake.U64 := To_U64 (Data);
      Fat_Sec : Cake.U64;
   begin
      if Size < 512 or else Get16 (Base + 510) /= 16#AA55# then
         Debug.Line ("fat32: boot imzasi yok");
         return (Kind => Fs_None, Ctx => System.Null_Address);
      end if;

      Fat.Base := Base;
      Fat.Bytes_Sec := Cake.U32 (Get16 (Base + 11));
      Fat.Sec_Cluster := Cake.U32 (Get8 (Base + 13));
      Fat.Root_Clus := Cake.U32 (Get32 (Base + 44));
      Fat_Sec := Get32 (Base + 36);
      Fat.Num_Fats := Get8 (Base + 16);

      if Fat.Bytes_Sec = 0 or else Fat.Sec_Cluster = 0
        or else Fat_Sec = 0 or else Fat.Num_Fats = 0
      then
         Debug.Line ("fat32: bpb gecersiz");
         return (Kind => Fs_None, Ctx => System.Null_Address);
      end if;

      Fat.Clus_Bytes := Cake.U64 (Fat.Sec_Cluster) * Cake.U64 (Fat.Bytes_Sec);
      Fat.Fat_Off := Base + Cake.U64 (Get16 (Base + 14)) * Cake.U64 (Fat.Bytes_Sec);
      Fat.Fat_Sz := Fat_Sec * Cake.U64 (Fat.Bytes_Sec);
      Fat.Data_Off := Fat.Fat_Off + Fat.Num_Fats * Fat.Fat_Sz;

      declare
            Total_Sec      : Cake.U64 := Get32 (Base + 32);
            Reserved       : constant Cake.U64 := Cake.U64 (Get16 (Base + 14));
            Data_Start_Sec : constant Cake.U64 := Reserved + Fat.Num_Fats * Fat_Sec;
            Data_Rel       : constant Cake.U64 := Fat.Data_Off - Base;
            Avail          : Cake.U64;
         begin
            if Total_Sec = 0 then
               Total_Sec := Get16 (Base + 19);
            end if;
            if Total_Sec > Data_Start_Sec then
               Fat.Total_Clus :=
                 Cake.U32 ((Total_Sec - Data_Start_Sec) / Cake.U64 (Fat.Sec_Cluster));
            else
               Fat.Total_Clus := 0;
            end if;
            if Size > Data_Rel then
               Avail := (Size - Data_Rel) / Fat.Clus_Bytes;
               if Cake.U64 (Fat.Total_Clus) > Avail then
                  Fat.Total_Clus := Cake.U32 (Avail);
               end if;
            else
               Fat.Total_Clus := 0;
            end if;
         end;

      Debug.Put ("fat32: ");
      Debug.Dec (Cake.U64 (Fat.Bytes_Sec));
      Debug.Put ("B/sec ");
      Debug.Dec (Cake.U64 (Fat.Sec_Cluster));
      Debug.Put ("sec/clus root=");
      Debug.Dec (Cake.U64 (Fat.Root_Clus));
      Debug.Put (" clus=");
      Debug.Dec (Cake.U64 (Fat.Total_Clus));
      Debug.Line ("");

      return (Kind => Fs_Fat32, Ctx => Data);
   end Mount;

   procedure Disk_Usage (Total, Free : out Cake.U64) is
      F : Cake.U64 := 0;
   begin
      Total := Cake.U64 (Fat.Total_Clus) * Fat.Clus_Bytes;
      if Fat.Total_Clus > 0 then
         for C in Cake.U32 range 2 .. Fat.Total_Clus + 1 loop
            if Next_Clus (C) = 0 then
               F := F + Fat.Clus_Bytes;
            end if;
         end loop;
      end if;
      Free := F;
   end Disk_Usage;

   function Find_In_Dir (Dir_Clus : Cake.U32; Comp : String;
                         Found_Clus : out Cake.U32; Found_Size : out Cake.U64;
                         Found_Mode : out Cake.U32; Found_Ent : out Cake.U64) return Boolean
   is
      Want : String (1 .. 11);
      C    : Cake.U32 := Dir_Clus;
      E    : Cake.U64;
      N    : constant Cake.U64 := Fat.Clus_Bytes / 32;
      Attr : Cake.U8;
      B0   : Cake.U8;
      Hit  : Boolean;
      LN   : String (1 .. 64) := (others => ' ');
      LLen : Natural := 0;
      Ent_Name : String (1 .. 11);
   begin
      Found_Ent := 0;
      To_83 (Comp, Want);
      loop
         for I in Cake.U64 range 0 .. N - 1 loop
            E := Clus_Off (C) + I * 32;
            B0 := As_Byte (To_Addr (E)).all;
            Attr := As_Byte (To_Addr (E + 11)).all;
            if B0 = 0 then
               return False;
            end if;
            if B0 /= 16#E5# and then Attr = 16#0F# then
               LFN_Put (E, B0, LN, LLen);
            elsif B0 /= 16#E5# and then (Attr and 16#08#) = 0 then
               for J in 1 .. 11 loop
                  Ent_Name (J) :=
                    Character'Val (As_Byte (To_Addr (E + Cake.U64 (J - 1))).all);
               end loop;
               Hit := Ent_Name = Want;
               if not Hit and then LLen > 0 then
                  Hit := Eq_Ignore (LN (1 .. LLen), Comp);
               end if;
               LN := (others => ' ');
               LLen := 0;
               if Hit then
                  Found_Clus := Cake.U32 (Shift_Left (Cake.U32 (Get16 (E + 20)), 16)
                                          or Cake.U32 (Get16 (E + 26)));
                  Found_Size := Get32 (E + 28);
                  Found_Mode := (if (Attr and 16#10#) /= 0 then 2 else 1);
                  Found_Ent := E;
                  return True;
               end if;
            end if;
         end loop;
         C := Next_Clus (C);
         exit when C >= 16#0FFF_FFF8# or else C < 2;
      end loop;
      return False;
   end Find_In_Dir;

   function Lookup (Path : String; S : out Stat) return Inode_Id is
      C     : Cake.U32 := Fat.Root_Clus;
      Nc    : Cake.U32;
      Ns    : Cake.U64;
      Nm    : Cake.U32;
      Ne    : Cake.U64 := 0;
      I     : Natural;
      Start : Natural;
      Last  : Natural;
      Any   : Boolean := False;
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
            if not Find_In_Dir (C, Path (Start .. Last), Nc, Ns, Nm, Ne) then
               return No_Inode;
            end if;
            C := Nc;
            S.Size := Ns;
            S.Mode := Nm;
            Any := True;
         end if;
         while I <= Path'Last and then Path (I) = '/' loop
            I := I + 1;
         end loop;
      end loop;
      if not Any then
         S.Mode := 2;
         S.Ino := Add_Node (Fat.Root_Clus, 0, 0, 2);
         return S.Ino;
      end if;
      S.Ino := Add_Node (C, Ne, S.Size, S.Mode);
      return S.Ino;
   end Lookup;

   function Read (Ino : Inode_Id; Offset : Cake.U64;
                  Buffer : System.Address; Max : Cake.U64) return Read_Result
   is
      Nd   : Node;
      Dst  : constant Cake.U64 := To_U64 (Buffer);
      Len  : Cake.U64;
      Done : Cake.U64 := 0;
      C    : Cake.U32;
      Skip : Cake.U64;
      Src  : Cake.U64;
      Take : Cake.U64;
   begin
      if not Is_Fat_Ino (Ino) then
         return (Ok => False, Len => 0);
      end if;
      declare
         I : constant Natural := Node_Idx (Ino);
      begin
         if I = 0 or else I > Natural (Node_Count) then
            return (Ok => False, Len => 0);
         end if;
         Nd := Nodes (I);
      end;
      if not Nd.Used or else Offset >= Nd.Size then
         return (Ok => True, Len => 0);
      end if;
      Len := Cake.U64'Min (Max, Nd.Size - Offset);
      if Len = 0 then
         return (Ok => True, Len => 0);
      end if;
      C := Nd.Cluster;
      Skip := Offset;
      while Skip >= Fat.Clus_Bytes loop
         Skip := Skip - Fat.Clus_Bytes;
         C := Next_Clus (C);
         if C >= 16#0FFF_FFF8# or else C < 2 then
            return (Ok => True, Len => Done);
         end if;
      end loop;
      while Done < Len loop
         Take := Cake.U64'Min (Len - Done, Fat.Clus_Bytes - Skip);
         Src := Clus_Off (C) + Skip;
         for I in Cake.U64 range 0 .. Take - 1 loop
            As_Byte (To_Addr (Dst + Done + I)).all := As_Byte (To_Addr (Src + I)).all;
         end loop;
         Done := Done + Take;
         Skip := 0;
         exit when Done >= Len;
         C := Next_Clus (C);
         exit when C >= 16#0FFF_FFF8# or else C < 2;
      end loop;
      return (Ok => True, Len => Done);
   end Read;

   function Dir_Add (Dir_Clus : Cake.U32; Name : String; Is_Dir : Boolean;
                     First : Cake.U32; Size : Cake.U64) return Cake.U64
   is
      Want : String (1 .. 11);
      C    : Cake.U32 := Dir_Clus;
      N    : constant Cake.U64 := Fat.Clus_Bytes / 32;
      E    : Cake.U64;
      B0   : Cake.U8;
      Attr : Cake.U8;
      Prev : Cake.U32;
   begin
      To_83 (Name, Want);
      loop
         for I in Cake.U64 range 0 .. N - 1 loop
            E := Clus_Off (C) + I * 32;
            B0 := As_Byte (To_Addr (E)).all;
            if B0 = 0 or else B0 = 16#E5# then
               Attr := (if Is_Dir then 16#10# else 16#20#);
               for J in 1 .. 11 loop
                  Put8 (E + Cake.U64 (J - 1), Cake.U8 (Character'Pos (Want (J))));
               end loop;
               Put8 (E + 11, Attr);
               for J in 12 .. 25 loop
                  Put8 (E + Cake.U64 (J), 0);
               end loop;
               Put16 (E + 20, Cake.U16 (Shift_Right (First, 16)));
               Put16 (E + 26, Cake.U16 (First and 16#FFFF#));
               Put32 (E + 28, Cake.U32 (Size));
               return E;
            end if;
         end loop;
         Prev := C;
         C := Next_Clus (C);
         if C >= 16#0FFF_FFF8# or else C < 2 then
            C := Alloc_Clus;
            if C = 0 then
               return 0;
            end if;
            Set_Fat (Prev, C);
         end if;
      end loop;
   end Dir_Add;

   procedure Split_Path (Path : String; Parent : out Cake.U32; Leaf : out String;
                         Llen : out Natural)
   is
      C          : Cake.U32 := Fat.Root_Clus;
      I          : Natural := Path'First;
      Start      : Natural;
      Last       : Natural;
      Last_Slash : Natural := 0;
      Nc : Cake.U32; Ns : Cake.U64; Nm : Cake.U32; Ne : Cake.U64;
      J : Natural;
   begin
      Leaf := (others => ' ');
      Llen := 0;
      Parent := 0;
      if I <= Path'Last and then Path (I) = '/' then
         I := I + 1;
      end if;
      for K in I .. Path'Last loop
         if Path (K) = '/' then
            Last_Slash := K;
         end if;
      end loop;
      if Last_Slash > 0 then
         J := I;
         while J < Last_Slash loop
            Start := J;
            while J < Last_Slash and then Path (J) /= '/' loop
               J := J + 1;
            end loop;
            Last := J - 1;
            if Last >= Start then
               if not Find_In_Dir (C, Path (Start .. Last), Nc, Ns, Nm, Ne) then
                  return;
               end if;
               C := Nc;
            end if;
            while J < Last_Slash and then Path (J) = '/' loop
               J := J + 1;
            end loop;
         end loop;
         I := Last_Slash + 1;
      end if;
      Parent := C;
      for K in I .. Path'Last loop
         exit when Llen >= Leaf'Length;
         Llen := Llen + 1;
         Leaf (Llen) := Path (K);
      end loop;
   end Split_Path;

   function Create (Path : String; Is_Dir : Boolean) return Inode_Id is
      Parent : Cake.U32;
      Leaf   : String (1 .. 12);
      Llen   : Natural;
      First  : Cake.U32 := 0;
      E      : Cake.U64;
      S      : Stat;
   begin
      if Lookup (Path, S) /= No_Inode then
         return No_Inode;
      end if;
      Split_Path (Path, Parent, Leaf, Llen);
      if Parent = 0 or else Llen = 0 then
         return No_Inode;
      end if;
      if Is_Dir then
         First := Alloc_Clus;
         if First = 0 then
            return No_Inode;
         end if;
      end if;
      E := Dir_Add (Parent, Leaf (1 .. Llen), Is_Dir, First, 0);
      if E = 0 then
         return No_Inode;
      end if;
      if Is_Dir then
         declare
            B : constant Cake.U64 := Clus_Off (First);
         begin
            for J in 1 .. 11 loop
               Put8 (B + Cake.U64 (J - 1),
                     Cake.U8 (Character'Pos ((if J = 1 then '.' else ' '))));
            end loop;
            Put8 (B + 11, 16#10#);
            Put16 (B + 20, Cake.U16 (Shift_Right (First, 16)));
            Put16 (B + 26, Cake.U16 (First and 16#FFFF#));
            for J in 1 .. 11 loop
               Put8 (B + 32 + Cake.U64 (J - 1),
                     Cake.U8 (Character'Pos ((if J <= 2 then '.' else ' '))));
            end loop;
            Put8 (B + 43, 16#10#);
            Put16 (B + 52, Cake.U16 (Shift_Right (Parent, 16)));
            Put16 (B + 58, Cake.U16 (Parent and 16#FFFF#));
         end;
      end if;
      return Add_Node (First, E, 0, (if Is_Dir then 2 else 1));
   end Create;

   function Write (Ino : Inode_Id; Offset : Cake.U64;
                   Buffer : System.Address; Len : Cake.U64) return Read_Result
   is
      Nd       : Node;
      Src      : constant Cake.U64 := To_U64 (Buffer);
      C        : Cake.U32;
      Prev     : Cake.U32 := 0;
      Skip     : Cake.U64 := Offset;
      Done     : Cake.U64 := 0;
      Take     : Cake.U64;
      Dst      : Cake.U64;
      New_Size : Cake.U64;
      I        : Natural;
   begin
      if not Is_Fat_Ino (Ino) then
         return (Ok => False, Len => 0);
      end if;
      I := Node_Idx (Ino);
      if I = 0 or else I > Natural (Node_Count) then
         return (Ok => False, Len => 0);
      end if;
      Nd := Nodes (I);
      if not Nd.Used then
         return (Ok => False, Len => 0);
      end if;
      C := Nd.Cluster;
      if C = 0 then
         C := Alloc_Clus;
         if C = 0 then
            return (Ok => False, Len => 0);
         end if;
         Nd.Cluster := C;
         Nodes (I) := Nd;
         if Nd.Off /= 0 then
            Put16 (Nd.Off + 20, Cake.U16 (Shift_Right (C, 16)));
            Put16 (Nd.Off + 26, Cake.U16 (C and 16#FFFF#));
         end if;
      end if;
      while Skip >= Fat.Clus_Bytes loop
         Skip := Skip - Fat.Clus_Bytes;
         Prev := C;
         C := Next_Clus (C);
         if C >= 16#0FFF_FFF8# or else C < 2 then
            C := Alloc_Clus;
            if C = 0 then
               return (Ok => True, Len => Done);
            end if;
            Set_Fat (Prev, C);
         end if;
      end loop;
      while Done < Len loop
         Take := Cake.U64'Min (Len - Done, Fat.Clus_Bytes - Skip);
         Dst := Clus_Off (C) + Skip;
         for K in Cake.U64 range 0 .. Take - 1 loop
            Put8 (Dst + K, As_Byte (To_Addr (Src + Done + K)).all);
         end loop;
         Done := Done + Take;
         Skip := 0;
         exit when Done >= Len;
         Prev := C;
         C := Next_Clus (C);
         if C >= 16#0FFF_FFF8# or else C < 2 then
            C := Alloc_Clus;
            if C = 0 then
               return (Ok => True, Len => Done);
            end if;
            Set_Fat (Prev, C);
         end if;
      end loop;
      New_Size := Cake.U64'Max (Nd.Size, Offset + Done);
      Nd.Size := New_Size;
      Nodes (I) := Nd;
      if Nd.Off /= 0 then
         Put32 (Nd.Off + 28, Cake.U32 (New_Size));
      end if;
      return (Ok => True, Len => Done);
   end Write;

   function Delete (Path : String) return Boolean is
      S   : Stat;
      Ino : Inode_Id;
      Nd  : Node;
      C   : Cake.U32;
      Nx  : Cake.U32;
      I   : Natural;
   begin
      Ino := Lookup (Path, S);
      if Ino = No_Inode then
         return False;
      end if;
      I := Node_Idx (Ino);
      Nd := Nodes (I);
      if Nd.Off /= 0 then
         Put8 (Nd.Off, 16#E5#);
      end if;
      C := Nd.Cluster;
      while C >= 2 and then C < 16#0FFF_FFF8# loop
         Nx := Next_Clus (C);
         Set_Fat (C, 0);
         C := Nx;
      end loop;
      Nd.Used := False;
      Nodes (I) := Nd;
      return True;
   end Delete;

   function Readdir (Dir_Ino : Inode_Id; Idx : Natural;
                     E : out Dir_Entry) return Boolean
   is
      Nd    : Node;
      C     : Cake.U32;
      N     : constant Cake.U64 := Fat.Clus_Bytes / 32;
      Ent   : Cake.U64;
      B0    : Cake.U8;
      Attr  : Cake.U8;
      Count : Natural := 0;
      Nlen  : Natural;
      Name  : String (1 .. 12);
      Clus  : Cake.U32;
      LN    : String (1 .. 64) := (others => ' ');
      LLen  : Natural := 0;
   begin
      if Dir_Ino = 0 then
         C := Fat.Root_Clus;
      else
         if not Is_Fat_Ino (Dir_Ino) then
            return False;
         end if;
         declare
            I : constant Natural := Node_Idx (Dir_Ino);
         begin
            if I = 0 or else I > Natural (Node_Count) then
               return False;
            end if;
            Nd := Nodes (I);
         end;
         if not Nd.Used then
            return False;
         end if;
         C := Nd.Cluster;
      end if;
      loop
         for I in Cake.U64 range 0 .. N - 1 loop
            Ent := Clus_Off (C) + I * 32;
            B0 := As_Byte (To_Addr (Ent)).all;
            exit when B0 = 0;
            Attr := As_Byte (To_Addr (Ent + 11)).all;
            if B0 /= 16#E5# and then Attr = 16#0F# then
               LFN_Put (Ent, B0, LN, LLen);
            elsif B0 /= 16#E5# and then (Attr and 16#08#) = 0 then
               if Count = Idx then
                  Nlen := 0;
                  Name := (others => ' ');
                  if LLen > 0 then
                     Nlen := Natural'Min (LLen, 12);
                     for J in 1 .. Nlen loop
                        Name (J) := LN (J);
                     end loop;
                  else
                     for J in 0 .. 7 loop
                        declare
                           Ch : constant Cake.U8 :=
                             As_Byte (To_Addr (Ent + Cake.U64 (J))).all;
                        begin
                           exit when Ch = 32;
                           Nlen := Nlen + 1;
                           Name (Nlen) := Low (Character'Val (Ch));
                        end;
                     end loop;
                     if As_Byte (To_Addr (Ent + 8)).all /= 32 then
                        Nlen := Nlen + 1;
                        Name (Nlen) := '.';
                        for J in 8 .. 10 loop
                           declare
                              Ch : constant Cake.U8 :=
                                As_Byte (To_Addr (Ent + Cake.U64 (J))).all;
                           begin
                              exit when Ch = 32;
                              Nlen := Nlen + 1;
                              Name (Nlen) := Low (Character'Val (Ch));
                           end;
                        end loop;
                     end if;
                  end if;
                  E.Name := Name;
                  E.Nlen := Nlen;
                  E.Is_Dir := (Attr and 16#10#) /= 0;
                  E.Size := Get32 (Ent + 28);
                  Clus := Cake.U32 (Shift_Left (Cake.U32 (Get16 (Ent + 20)), 16)
                                    or Cake.U32 (Get16 (Ent + 26)));
                  if Clus < 2 and then E.Is_Dir then
                     Clus := Fat.Root_Clus;
                  end if;
                  E.Ino := Add_Node (Clus, Ent, E.Size, (if E.Is_Dir then 2 else 1));
                  return True;
               end if;
               Count := Count + 1;
               LN := (others => ' ');
               LLen := 0;
            end if;
         end loop;
         C := Next_Clus (C);
         exit when C >= 16#0FFF_FFF8# or else C < 2;
      end loop;
      return False;
   end Readdir;
end Cake.FS.Fat;
