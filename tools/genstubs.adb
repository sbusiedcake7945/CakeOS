with Ada.Text_IO; use Ada.Text_IO;

procedure Genstubs is
   F : File_Type;

   type Err_Vecs is array (Positive range <>) of Natural;
   With_Err : constant Err_Vecs := (8, 10, 11, 12, 13, 14, 17, 21, 29, 30);

   function Has_Err (N : Natural) return Boolean is
   begin
      for I in With_Err'Range loop
         if With_Err (I) = N then
            return True;
         end if;
      end loop;
      return False;
   end Has_Err;

   function Img (N : Natural) return String is
      S : constant String := Natural'Image (N);
   begin
      return S (2 .. S'Last);
   end Img;

begin
   Create (F, Out_File, "stubs.S");
   Put_Line (F, ".text");
   Put_Line (F, ".code64");

   for N in 0 .. 47 loop
      Put_Line (F, ".globl cake_stub_" & Img (N));
      Put_Line (F, "cake_stub_" & Img (N) & ":");
      if not Has_Err (N) then
         Put_Line (F, "  pushq $0");
      end if;
      Put_Line (F, "  pushq $" & Img (N));
      Put_Line (F, "  jmp cake_stub_common");
   end loop;

   Put_Line (F, ".globl cake_stub_128");
   Put_Line (F, "cake_stub_128:");
   Put_Line (F, "  pushq $0");
   Put_Line (F, "  pushq $128");
   Put_Line (F, "  jmp cake_stub_common");

      Put_Line (F, "cake_stub_common:");
   Put_Line (F, "  cld");
   Put_Line (F, "  pushq %r15");
   Put_Line (F, "  pushq %r14");
   Put_Line (F, "  pushq %r13");
   Put_Line (F, "  pushq %r12");
   Put_Line (F, "  pushq %r11");
   Put_Line (F, "  pushq %r10");
   Put_Line (F, "  pushq %r9");
   Put_Line (F, "  pushq %r8");
   Put_Line (F, "  pushq %rdi");
   Put_Line (F, "  pushq %rsi");
   Put_Line (F, "  pushq %rbp");
   Put_Line (F, "  pushq %rbx");
   Put_Line (F, "  pushq %rdx");
   Put_Line (F, "  pushq %rcx");
   Put_Line (F, "  pushq %rax");
   Put_Line (F, "  movq %rsp, %rdi");
   Put_Line (F, "  call cake_interrupt_dispatch");
   Put_Line (F, "  movq %rax, %rsp");
   Put_Line (F, "  popq %rax");
   Put_Line (F, "  popq %rcx");
   Put_Line (F, "  popq %rdx");
   Put_Line (F, "  popq %rbx");
   Put_Line (F, "  popq %rbp");
   Put_Line (F, "  popq %rsi");
   Put_Line (F, "  popq %rdi");
   Put_Line (F, "  popq %r8");
   Put_Line (F, "  popq %r9");
   Put_Line (F, "  popq %r10");
   Put_Line (F, "  popq %r11");
   Put_Line (F, "  popq %r12");
   Put_Line (F, "  popq %r13");
   Put_Line (F, "  popq %r14");
   Put_Line (F, "  popq %r15");
   Put_Line (F, "  addq $16, %rsp");
   Put_Line (F, "  iretq");
   
   Put_Line (F, ".section .rodata");
   Put_Line (F, ".align 8");
   Put_Line (F, ".globl cake_stub_table");
   Put_Line (F, "cake_stub_table:");
   for N in 0 .. 47 loop
      Put_Line (F, "  .quad cake_stub_" & Img (N));
   end loop;

   Close (F);
end Genstubs;
