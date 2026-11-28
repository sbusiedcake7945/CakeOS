with System;

package Cake.FS is
   type Fs_Kind is (Fs_None, Fs_Cake, Fs_Fat32, Fs_Ext4);

   type Inode_Id is new Cake.U64;
   No_Inode : constant Inode_Id := 0;

   type Stat is record
      Ino  : Inode_Id;
      Size : Cake.U64;
      Mode : Cake.U32;
      Uid  : Cake.U32 := 0;
      Gid  : Cake.U32 := 0;
      Perm : Cake.U32 := 16#1FF#;
   end record;

   type Fs_Handle is record
      Kind : Fs_Kind;
      Ctx  : System.Address;
   end record;

   type Read_Result is record
      Ok  : Boolean;
      Len : Cake.U64;
   end record;

   type Dir_Entry is record
      Name : String (1 .. 12);
      Nlen : Natural;
      Ino  : Inode_Id;
      Size : Cake.U64;
      Is_Dir : Boolean;
   end record;

   function Mount_Cake (Data : System.Address; Size : Cake.U64) return Fs_Handle;
   function Mount_Fat32 (Data : System.Address; Size : Cake.U64) return Fs_Handle;
   function Mount_Ext4 (Data : System.Address; Size : Cake.U64) return Fs_Handle;
   function Mount_Auto (Data : System.Address; Size : Cake.U64) return Fs_Handle;

   function Lookup (H : Fs_Handle; Name : String; S : out Stat) return Inode_Id;
   function Read (H : Fs_Handle; Ino : Inode_Id; Offset : Cake.U64;
                  Buffer : System.Address; Max : Cake.U64) return Read_Result;
   function Create (H : Fs_Handle; Path : String; Is_Dir : Boolean) return Inode_Id;
   function Write (H : Fs_Handle; Ino : Inode_Id; Offset : Cake.U64;
                   Buffer : System.Address; Len : Cake.U64) return Read_Result;
   function Delete (H : Fs_Handle; Path : String) return Boolean;
   function Readdir (Fs : Fs_Handle; Dir_Ino : Inode_Id; Idx : Natural;
                     E : out Dir_Entry) return Boolean;

   procedure Set_Sysroot (Addr : System.Address; Size : Cake.U64);
   function Sysroot_Addr return System.Address;
   function Sysroot_Size return Cake.U64;
   procedure Disk_Usage (H : Fs_Handle; Total, Free : out Cake.U64);
   procedure Ext4_Flush_Dirty;
   function Chown (H : Fs_Handle; Path : String; Uid, Gid : Cake.U32) return Boolean;
   function Chmod (H : Fs_Handle; Path : String; Mode : Cake.U32) return Boolean;
end Cake.FS;
