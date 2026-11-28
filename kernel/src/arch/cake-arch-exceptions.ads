package Cake.Arch.Exceptions is

   type Frame is record
      Rax, Rcx, Rdx, Rbx, Rbp, Rsi, Rdi : Cake.U64;
      R8, R9, R10, R11, R12, R13, R14, R15 : Cake.U64;
      Vector : Cake.U64;
      Err    : Cake.U64;
      Rip, Cs, Rflags, Rsp, Ss : Cake.U64;
   end record with Pack, Size => 1408;

   function Dispatch (F : access Frame) return Cake.U64
     with Export => True, Convention => C,
          External_Name => "cake_interrupt_dispatch";

   function Ticks return Cake.U64;
end Cake.Arch.Exceptions;
