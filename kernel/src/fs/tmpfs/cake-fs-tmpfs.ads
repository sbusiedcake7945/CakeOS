with System;

package Cake.FS.Tmpfs is
   function Lookup (Path : String; S : out Stat) return Inode_Id;
   function Read (Ino : Inode_Id; Offset : Cake.U64;
                  Buffer : System.Address; Max : Cake.U64) return Read_Result;
   function Create (Name : String; Is_Dir : Boolean) return Inode_Id;
   function Write (Ino : Inode_Id; Offset : Cake.U64;
                   Buffer : System.Address; Len : Cake.U64) return Read_Result;
   function Delete (Name : String) return Boolean;
   function Readdir (Dir_Ino : Inode_Id; Idx : Natural;
                     E : out Dir_Entry) return Boolean;
   function Is_Tmp_Ino (I : Inode_Id) return Boolean;
   function Is_Tmp_Path (Path : String) return Boolean;
end Cake.FS.Tmpfs;
