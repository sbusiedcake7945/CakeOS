package Cake.Arch.PS2 is
   procedure Init;
   procedure IRQ1_Handler;
   procedure Enable_Irq;
   procedure Pump;
   function Pop (C : out Cake.U8) return Boolean;
end Cake.Arch.PS2;
