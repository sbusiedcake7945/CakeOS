with System;

package Cake.FS.Fat is
   function Mount (Data : System.Address; Size : Cake.U64) return Fs_Handle;
   function Lookup (Path : String; S : out Stat) return Inode_Id;
   function Read (Ino : Inode_Id; Offset : Cake.U64;
                  Buffer : System.Address; Max : Cake.U64) return Read_Result;
   function Create (Path : String; Is_Dir : Boolean) return Inode_Id;
   function Write (Ino : Inode_Id; Offset : Cake.U64;
                   Buffer : System.Address; Len : Cake.U64) return Read_Result;
   function Delete (Path : String) return Boolean;
   function Readdir (Dir_Ino : Inode_Id; Idx : Natural;
                     E : out Dir_Entry) return Boolean;
   procedure Disk_Usage (Total, Free : out Cake.U64);
end Cake.FS.Fat;
