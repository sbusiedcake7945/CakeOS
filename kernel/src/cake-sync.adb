with Interfaces; use Interfaces;
with System;
with System.Machine_Code; use System.Machine_Code;
with Cake.Arch.CPU;

package body Cake.Sync is

   package CPU renames Cake.Arch.CPU;

   function Fetch_Add (A : System.Address) return U32 is
      R : U32 := 1;
   begin
      System.Machine_Code.Asm
        ("lock xaddl %0, (%1)",
         Outputs  => U32'Asm_Output ("+r", R),
         Inputs   => System.Address'Asm_Input ("r", A),
         Volatile => True, Clobber => "memory");
      return R;
   end Fetch_Add;

   procedure Acquire (L : in out Spinlock) is
      My : U32;
   begin
      L.Flags := CPU.Irq_Save;
      My := Fetch_Add (L.Ticket'Address);
      while L.Serving /= My loop
         CPU.Relax;
      end loop;
      CPU.Lfence;
   end Acquire;

   procedure Release (L : in out Spinlock) is
      F : constant U64 := L.Flags;
   begin
      CPU.Lfence;
      L.Serving := L.Serving + 1;
      CPU.Irq_Restore (F);
   end Release;

   function Held (L : Spinlock) return Boolean is (L.Ticket /= L.Serving);
end Cake.Sync;
