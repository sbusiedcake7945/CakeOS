with System;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;
with Cake.MM.Physical;
with Cake.Arch.CPU;
with Cake.Arch.Exceptions;

package body Cake.Sched is
   package Physical renames Cake.MM.Physical;
   package CPU renames Cake.Arch.CPU;
   package Exc renames Cake.Arch.Exceptions;

   Stack_Order : constant := 2;
   Quantum_Max : constant := 5;

   function To_U64 is new Ada.Unchecked_Conversion (System.Address, U64);
   function To_Pool is new Ada.Unchecked_Conversion (System.Address, Pool_Access);
   function To_Frame is new Ada.Unchecked_Conversion (U64, System.Address);

   Pool         : Pool_Access := null;
   Run          : Valid_Tid := 0;
   RQ_Head      : Tid := No_Tid;
   RQ_Tail      : Tid := No_Tid;
   Need_Resched : Boolean := False;
   Started      : Boolean := False;

   procedure Enqueue (T : Valid_Tid) is
   begin
      Pool (T).St := Ready;
      Pool (T).Next := No_Tid;
      if RQ_Tail = No_Tid then
         RQ_Head := T;
         RQ_Tail := T;
      else
         Pool (Valid_Tid (RQ_Tail)).Next := T;
         RQ_Tail := T;
      end if;
   end Enqueue;

   function Pick return Tid is
      T : Tid;
   begin
      if RQ_Head = No_Tid then
         return No_Tid;
      end if;
      T := RQ_Head;
      RQ_Head := Pool (Valid_Tid (T)).Next;
      if RQ_Head = No_Tid then
         RQ_Tail := No_Tid;
      end if;
      Pool (Valid_Tid (T)).Next := No_Tid;
      return T;
   end Pick;

   procedure Init is
      F : U32;
   begin
      F := Physical.Alloc (3);
      if F = Physical.No_Frame then
         CPU.Panic ("sched: pool yok");
      end if;
      Pool := To_Pool (Physical.To_Virt (F));
      for T in Valid_Tid loop
         Pool (T).SP := 0;
         Pool (T).Stack := 0;
         Pool (T).St := Free;
         Pool (T).Prio := 0;
         Pool (T).Quantum := 0;
         Pool (T).Next := No_Tid;
      end loop;
      Pool (0).St := Running;
      Pool (0).Prio := 16;
      Pool (0).Quantum := Quantum_Max;
      Run := 0;
      RQ_Head := No_Tid;
      RQ_Tail := No_Tid;
      Need_Resched := False;
      Started := True;
   end Init;

   function Spawn (Entry_Point : System.Address; Prio : U8) return Tid is
      F    : U32;
      Top  : U64;
      Base : U64;
      Fr   : Exc.Frame;
      type Frame_A is access all Exc.Frame;
      for Frame_A'Storage_Size use 0;
      function As_Frame is new Ada.Unchecked_Conversion (System.Address, Frame_A);
   begin
      if not Started then
         return No_Tid;
      end if;
      for T in Valid_Tid loop
         if Pool (T).St = Free then
            F := Physical.Alloc (Stack_Order);
            if F = Physical.No_Frame then
               return No_Tid;
            end if;
            Top := Direct_Map + Physical.To_Phys (F)
                   + Shift_Left (U64 (1), Stack_Order) * Page_Size;
            Base := Top - 176;

            Fr := (Rax => 0, Rcx => 0, Rdx => 0, Rbx => 0, Rbp => 0,
                   Rsi => 0, Rdi => 0,
                   R8 => 0, R9 => 0, R10 => 0, R11 => 0,
                   R12 => 0, R13 => 0, R14 => 0, R15 => 0,
                   Vector => 0, Err => 0,
                   Rip => To_U64 (Entry_Point),
                   Cs => 16#08#, Rflags => 16#202#,
                   Rsp => Top, Ss => 16#10#);

            As_Frame (To_Frame (Base)).all := Fr;

            Pool (T).Stack := Top;
            Pool (T).SP := Base;
            Pool (T).Prio := Prio;
            Pool (T).Quantum := Quantum_Max;
            Pool (T).Next := No_Tid;
            Enqueue (T);
            return T;
         end if;
      end loop;
      return No_Tid;
   end Spawn;

   procedure Yield is
   begin
      Need_Resched := True;
   end Yield;

   function On_Interrupt (Current_SP : U64) return U64 is
      Nxt : Tid;
      Old : constant Valid_Tid := Run;
   begin
      if not Started then
         return Current_SP;
      end if;

      if Pool (Old).Quantum <= 1 or Need_Resched then
         Pool (Old).SP := Current_SP;
         Enqueue (Old);
         Pool (Old).Quantum := Quantum_Max;
         Need_Resched := False;
         
         Nxt := Pick;
         if Nxt = No_Tid or Nxt = Old then
            return Current_SP;
         end if;
         
         Run := Valid_Tid (Nxt);
         Pool (Run).St := Running;
         return Pool (Run).SP;
      else
         Pool (Old).Quantum := Pool (Old).Quantum - 1;
         return Current_SP;
      end if;
   end On_Interrupt;

   function Current return Tid is (Run);
end Cake.Sched;
