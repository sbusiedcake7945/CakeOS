package Cake.Arch.PS2 is
   procedure Init;
   procedure IRQ1_Handler;
   procedure Enable_Irq;
   procedure Pump;
   function Pop (C : out Cake.U8) return Boolean;
   Kbd_Chan : constant Cake.U64 := 16#4B42_0000#;
end Cake.Arch.PS2;
