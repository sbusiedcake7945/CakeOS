with Interfaces; use Interfaces;
with Cake.Arch.CPU;

package body Cake.Arch.Timer is
   package CPU renames Cake.Arch.CPU;

   procedure Init (Hz : U32) is
      Div : U32;
   begin
      CPU.Outb (16#20#, 16#11#);
      CPU.Outb (16#A0#, 16#11#);
      CPU.Outb (16#21#, 16#20#);
      CPU.Outb (16#A1#, 16#28#);
      CPU.Outb (16#21#, 4);
      CPU.Outb (16#A1#, 2);
      CPU.Outb (16#21#, 1);
      CPU.Outb (16#A1#, 1);
      CPU.Outb (16#21#, 16#FE#);
      CPU.Outb (16#A1#, 16#FF#);

      Div := 1193182 / Hz;
      CPU.Outb (16#43#, 16#36#);
      CPU.Outb (16#40#, U8 (Div and 16#FF#));
      CPU.Outb (16#40#, U8 (Shift_Right (Div, 8) and 16#FF#));
   end Init;
end Cake.Arch.Timer;
