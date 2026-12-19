package Cake.TTY is
   procedure Put (C : Character);
   procedure Put_Byte (B : Cake.U8);
   function Read (User_VA : Cake.U64; Max : Cake.U64) return Cake.U64;
   function Write (User_VA : Cake.U64; Len : Cake.U64) return Cake.U64;
   procedure Set_Raw (On : Boolean);
   procedure Set_Echo (On : Boolean);
   function Raw_Mode return Boolean;
   function Echo_Mode return Boolean;
end Cake.TTY;
