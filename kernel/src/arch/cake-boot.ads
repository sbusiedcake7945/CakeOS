package Cake.Boot is
   procedure Trampoline
     with Export => True, Convention => Assembler,
          External_Name => "cake_trampoline", Linker_Section => ".boot";

   procedure Main
     with Export => True, Convention => Assembler,
          External_Name => "cake_main", No_Return => True;
   procedure Thread_A with Export => True, Convention => Assembler, External_Name => "cake_thread_a";
   procedure Thread_B with Export => True, Convention => Assembler, External_Name => "cake_thread_b";
   procedure Enter_User;
end Cake.Boot;
