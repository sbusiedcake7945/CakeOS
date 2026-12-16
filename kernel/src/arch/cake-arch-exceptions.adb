with Cake.Syscall;
with Cake.Proc;
with System;
with System.Machine_Code; use System.Machine_Code;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;
with Cake.Arch.CPU;
with Cake.Debug;
with Cake.Arch.PS2;
with Cake.Drivers.Vfb;

package body Cake.Arch.Exceptions is
   package CPU renames Cake.Arch.CPU;

   function To_U64 is new Ada.Unchecked_Conversion (System.Address, U64);

   Tick_Count : U64 := 0;

   function Ticks return U64 is (Tick_Count);

   function Cr2 return U64 is
      R : U64;
   begin
      Asm ("movq %%cr2, %0",
           Outputs => U64'Asm_Output ("=r", R), Volatile => True);
      return R;
   end Cr2;

   function Dispatch (F : access Frame) return U64 is
      V  : constant U64 := F.Vector;
      SP : U64 := To_U64 (F.all'Address);
   begin
      if V = 128 then
         Cake.Syscall.Handle (F, SP);
         return SP;
      end if;

      if V = 32 then
         Tick_Count := Tick_Count + 1;
         Cake.Drivers.Vfb.Blink_Tick;
         CPU.Outb (16#20#, 16#20#);
         return Cake.Proc.Schedule (F, SP);
      end if;

      if V >= 33 and then V <= 47 then
         if V = 33 then
            Cake.Arch.PS2.IRQ1_Handler;
         end if;
         if V >= 40 then
            CPU.Outb (16#A0#, 16#20#);
         end if;
         CPU.Outb (16#20#, 16#20#);
         return SP;
      end if;

      if V = 3 then
         Debug.Line ("breakpoint ok, resuming via iretq");
         return SP;
      end if;

      Debug.Put ("exception: exception vector ");
      Debug.Dec (V);
      Debug.Put (" (");
      case V is
         when 6 => Debug.Put ("invalid opcode");
         when 8 => Debug.Put ("double fault");
         when 13 => Debug.Put ("general protection");
         when 14 => Debug.Put ("page fault");
         when others => Debug.Put ("other");
      end case;
      Debug.Put (")");
      Debug.Line ("");
      Debug.Put ("  err=0x");
      Debug.Hex (F.Err);
      Debug.Put (" rip=0x");
      Debug.Hex (F.Rip);
      Debug.Line ("");
      Debug.Put ("  cr2=0x");
      Debug.Hex (CPU.Rd_Cr2);
      Debug.Put (" rax=0x");
      Debug.Hex (F.Rax);
      Debug.Line ("");
      Debug.Put ("  cs=0x");
      Debug.Hex (F.Cs);
      Debug.Put (" ss=0x");
      Debug.Hex (F.Ss);
      Debug.Put (" rsp=0x");
      Debug.Hex (F.Rsp);
      Debug.Line ("");
      CPU.Panic ("exception");

   end Dispatch;
end Cake.Arch.Exceptions;
