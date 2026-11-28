package Cake.Arch.GDT is
   procedure Init (Kernel_Stack_Top : Cake.U64);
   procedure Set_Kernel_Stack (Top : Cake.U64);
end Cake.Arch.GDT;
