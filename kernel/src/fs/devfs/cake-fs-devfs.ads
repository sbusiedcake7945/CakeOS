with System;

package Cake.FS.Devfs is
   function Lookup (Path : String; S : out Stat) return Inode_Id;
   function Read (Ino : Inode_Id; Offset : Cake.U64;
                  Buffer : System.Address; Max : Cake.U64) return Read_Result;
   function Write (Ino : Inode_Id; Offset : Cake.U64;
                   Buffer : System.Address; Len : Cake.U64) return Read_Result;
   function Readdir (Dir_Ino : Inode_Id; Idx : Natural;
                     E : out Dir_Entry) return Boolean;
   function Tty_Ino return Inode_Id;
   function Is_Fb (I : Inode_Id) return Boolean;
end Cake.FS.Devfs;
