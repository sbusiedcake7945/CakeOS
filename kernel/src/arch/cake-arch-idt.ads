package Cake.Arch.IDT is
   procedure Set_Gate (Num : Cake.U8; Handler : Cake.U64;
                       Sel : Cake.U16; Typ : Cake.U8; DPL : Cake.U8);
   procedure Init;
   procedure Set_Syscall_Gate;
end Cake.Arch.IDT;
