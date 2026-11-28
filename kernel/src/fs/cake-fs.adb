with System; use System;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;
with Cake.Debug;
with Cake.FS.Fat;
with Cake.FS.Devfs;
with Cake.FS.Ext4;


package body Cake.FS is
   package Debug renames Cake.Debug;

   type Byte_A is access all Cake.U8;
   for Byte_A'Storage_Size use 0;
   function As_Byte is new Ada.Unchecked_Conversion (System.Address, Byte_A);

   type U64_A is access all Cake.U64;
   for U64_A'Storage_Size use 0;
   function As_U64 is new Ada.Unchecked_Conversion (System.Address, U64_A);

   function To_Addr is new Ada.Unchecked_Conversion (Cake.U64, System.Address);
   function To_U64 is new Ada.Unchecked_Conversion (System.Address, Cake.U64);

   Cake_Tag : constant Cake.U64 := 1 * 2 ** 56;
   Dev_Tag  : constant Cake.U64 := 3 * 2 ** 56;
   Ino_Mask : constant Cake.U64 := 16#00FF_FFFF_FFFF_FFFF#;

   type Node is record
      Used : Boolean;
      Off  : Cake.U64;
      Size : Cake.U64;
   end record;

   Nodes : array (1 .. 256) of Node;
   Node_Count : Cake.U32 := 0;

   function Mk_Ino (I : Cake.U32) return Inode_Id is
   begin
      return Inode_Id (Cake_Tag or Cake.U64 (I));
   end Mk_Ino;

   function Add_Node (O : Cake.U64; Sz : Cake.U64) return Inode_Id is
   begin
      for I in 1 .. Node_Count loop
         if Nodes (Natural (I)).Off = O then
            return Mk_Ino (I);
         end if;
      end loop;
      if Node_Count >= 256 then
         return No_Inode;
      end if;
      Node_Count := Node_Count + 1;
      Nodes (Natural (Node_Count)) := (Used => True, Off => O, Size => Sz);
      return Mk_Ino (Node_Count);
   end Add_Node;

   function Is_Dev_Ino (I : Inode_Id) return Boolean is
   begin
      return (Cake.U64 (I) and not Ino_Mask) = Dev_Tag;
   end Is_Dev_Ino;

   function Is_Dev_Path (Name : String) return Boolean is
      I : Natural := Name'First;
   begin
      if I <= Name'Last and then Name (I) = '/' then
         I := I + 1;
      end if;
      return I + 2 <= Name'Last
        and then Name (I .. I + 2) = "dev"
        and then (I + 2 = Name'Last or else Name (I + 3) = '/');
   end Is_Dev_Path;

   function Mount_Cake (Data : System.Address; Size : Cake.U64) return Fs_Handle is
      Base : constant Cake.U64 := To_U64 (Data);
      M    : String (1 .. 8);
   begin
      if Size < 16 then
         return (Kind => Fs_None, Ctx => System.Null_Address);
      end if;
      for I in 1 .. 8 loop
         M (I) := Character'Val (As_Byte (To_Addr (Base + Cake.U64 (I - 1))).all);
      end loop;
      if M /= "CAKEFS01" then
         Debug.Line ("fs: cakefs magic hatali");
         return (Kind => Fs_None, Ctx => System.Null_Address);
      end if;
      return (Kind => Fs_Cake, Ctx => Data);
   end Mount_Cake;

   function Mount_Fat32 (Data : System.Address; Size : Cake.U64) return Fs_Handle is
   begin
      return Fat.Mount (Data, Size);
   end Mount_Fat32;

   function Mount_Ext4 (Data : System.Address; Size : Cake.U64) return Fs_Handle is
   begin
      return Ext4.Mount (Data, Size);
   end Mount_Ext4;
   
   procedure Ext4_Flush_Dirty is
   begin
      Ext4.Flush_Dirty;
   end Ext4_Flush_Dirty;

   function Mount_Auto (Data : System.Address; Size : Cake.U64) return Fs_Handle is
      Base : constant Cake.U64 := To_U64 (Data);
      Lo   : Cake.U8;
      Hi   : Cake.U8;
   begin
      if Size >= 2048 then
         Lo := As_Byte (To_Addr (Base + 1080)).all;
         Hi := As_Byte (To_Addr (Base + 1081)).all;
         if (Cake.U16 (Lo) or Shift_Left (Cake.U16 (Hi), 8)) = 16#EF53# then
            return Ext4.Mount (Data, Size);
         end if;
      end if;
      return Mount_Fat32 (Data, Size);
   end Mount_Auto;
   procedure Disk_Usage (H : Fs_Handle; Total, Free : out Cake.U64) is
   begin
      Total := 0;
      Free := 0;
      if H.Kind = Fs_Fat32 then
         Fat.Disk_Usage (Total, Free);
      elsif H.Kind = Fs_Ext4 then
         Ext4.Disk_Usage (Total, Free);
      end if;
   end Disk_Usage;
   Sysroot_Add : System.Address;
   Sysroot_Siz : Cake.U64;

   procedure Set_Sysroot (Addr : System.Address; Size : Cake.U64) is
   begin
      Sysroot_Add := Addr;
      Sysroot_Siz := Size;
   end Set_Sysroot;

   function Sysroot_Addr return System.Address is
   begin
      return Sysroot_Add;
   end Sysroot_Addr;

   function Sysroot_Size return Cake.U64 is
   begin
      return Sysroot_Siz;
   end Sysroot_Size;

   function Lookup_Cake (Base : Cake.U64; Name : String; S : out Stat) return Inode_Id is
      Count : constant Cake.U64 := As_U64 (To_Addr (Base + 8)).all;
      Eo    : Cake.U64;
      Nm    : String (1 .. 56);
      Hit   : Boolean;
   begin
      S := (Ino => No_Inode, Size => 0, Mode => 0, others => <>);
      for I in Cake.U64 range 0 .. Count - 1 loop
         Eo := 16 + I * 72;
         for J in 1 .. 56 loop
            Nm (J) := Character'Val (As_Byte (To_Addr (Base + Eo + Cake.U64 (J - 1))).all);
         end loop;
         Hit := True;
         for J in 1 .. Name'Length loop
            if Nm (J) /= Name (Name'First + J - 1) then
               Hit := False;
               exit;
            end if;
         end loop;
         if Hit and then (Name'Length = 56 or else Nm (Name'Length + 1) = ASCII.NUL) then
            S.Size := As_U64 (To_Addr (Base + Eo + 64)).all;
            S.Mode := 1;
            S.Ino := Add_Node (As_U64 (To_Addr (Base + Eo + 56)).all, S.Size);
            return S.Ino;
         end if;
      end loop;
      return No_Inode;
   end Lookup_Cake;

   function Lookup (H : Fs_Handle; Name : String; S : out Stat) return Inode_Id is
   begin
      if Is_Dev_Path (Name) then
         return Devfs.Lookup (Name, S);
      end if;
      if H.Kind = Fs_Cake and then H.Ctx /= System.Null_Address then
         return Lookup_Cake (To_U64 (H.Ctx), Name, S);
      elsif H.Kind = Fs_Fat32 then
         return Fat.Lookup (Name, S);
      elsif H.Kind = Fs_Ext4 then
         return Ext4.Lookup (Name, S);
      end if;
      S := (Ino => No_Inode, Size => 0, Mode => 0, others => <>);
      return No_Inode;
   end Lookup;

   function Read (H : Fs_Handle; Ino : Inode_Id; Offset : Cake.U64;
                  Buffer : System.Address; Max : Cake.U64) return Read_Result
   is
      Dst : constant Cake.U64 := To_U64 (Buffer);
      I   : Natural;
      Nd  : Node;
      Src : Cake.U64;
   begin
      if Is_Dev_Ino (Ino) then
         return Devfs.Read (Ino, Offset, Buffer, Max);
      end if;
      if H.Kind = Fs_Fat32 then
         return Fat.Read (Ino, Offset, Buffer, Max);
      end if;
      if H.Kind = Fs_Ext4 then
         return Ext4.Read (Ino, Offset, Buffer, Max);
      end if;
      if H.Kind /= Fs_Cake or else (Cake.U64 (Ino) and not Ino_Mask) /= Cake_Tag then
         return (Ok => False, Len => 0);
      end if;
      I := Natural (Cake.U64 (Ino) and Ino_Mask);
      if I = 0 or else I > Natural (Node_Count) then
         return (Ok => False, Len => 0);
      end if;
      Nd := Nodes (I);
      if not Nd.Used or else Offset >= Nd.Size then
         return (Ok => True, Len => 0);
      end if;
      declare
         Len : constant Cake.U64 := Cake.U64'Min (Max, Nd.Size - Offset);
      begin
         Src := To_U64 (H.Ctx) + Nd.Off + Offset;
         for K in Cake.U64 range 0 .. Len - 1 loop
            As_Byte (To_Addr (Dst + K)).all := As_Byte (To_Addr (Src + K)).all;
         end loop;
         return (Ok => True, Len => Len);
      end;
   end Read;

   function Create (H : Fs_Handle; Path : String; Is_Dir : Boolean) return Inode_Id is
   begin
      if Is_Dev_Path (Path) then
         return No_Inode;
      end if;
      if H.Kind = Fs_Fat32 then
         return Fat.Create (Path, Is_Dir);
      end if;
      if H.Kind = Fs_Ext4 then
         return Ext4.Create (Path, Is_Dir);
      end if;
      return No_Inode;
   end Create;

   function Write (H : Fs_Handle; Ino : Inode_Id; Offset : Cake.U64;
                   Buffer : System.Address; Len : Cake.U64) return Read_Result is
   begin
      if Is_Dev_Ino (Ino) then
         return Devfs.Write (Ino, Offset, Buffer, Len);
      end if;
      if H.Kind = Fs_Fat32 then
         return Fat.Write (Ino, Offset, Buffer, Len);
      end if;
      if H.Kind = Fs_Ext4 then
         return Ext4.Write (Ino, Offset, Buffer, Len);
      end if;
      return (Ok => False, Len => 0);
   end Write;

   function Delete (H : Fs_Handle; Path : String) return Boolean is
   begin
      if Is_Dev_Path (Path) then
         return False;
      end if;
      if H.Kind = Fs_Fat32 then
         return Fat.Delete (Path);
      end if;
      if H.Kind = Fs_Ext4 then
         return Ext4.Delete (Path);
      end if;
      return False;
   end Delete;

   function Chown (H : Fs_Handle; Path : String; Uid, Gid : Cake.U32) return Boolean is
   begin
      if Is_Dev_Path (Path) then
         return False;
      end if;
      if H.Kind = Fs_Ext4 then
         return Ext4.Chown (Path, Uid, Gid);
      end if;
      return False;
   end Chown;

   function Chmod (H : Fs_Handle; Path : String; Mode : Cake.U32) return Boolean is
   begin
      if Is_Dev_Path (Path) then
         return False;
      end if;
      if H.Kind = Fs_Ext4 then
         return Ext4.Chmod (Path, Mode);
      end if;
      return False;
   end Chmod;

   function Readdir (Fs : Fs_Handle; Dir_Ino : Inode_Id; Idx : Natural;
                     E : out Dir_Entry) return Boolean is
   begin
      if Is_Dev_Ino (Dir_Ino) then
         return Devfs.Readdir (Dir_Ino, Idx, E);
      end if;
      if Fs.Kind = Fs_Fat32 then
         return Fat.Readdir (Dir_Ino, Idx, E);
      end if;
      if Fs.Kind = Fs_Ext4 then
         return Ext4.Readdir (Dir_Ino, Idx, E);
      end if;
      return False;
   end Readdir;
end Cake.FS;
