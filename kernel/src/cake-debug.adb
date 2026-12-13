with Interfaces; use Interfaces;
with Cake.Arch.CPU;
with Cake.Arch.VGA;
with Cake.Drivers.Vfb;

package body Cake.Debug is
   use Cake.Arch.CPU;

   Com : constant Cake.U16 := 16#3F8#;

   procedure Raw (C : Cake.U8) is
   begin
      while (Inb (Com + 5) and 16#20#) = 0 loop
         null;
      end loop;
      Outb (Com, C);
      if Cake.Drivers.Vfb.Active then
         Cake.Drivers.Vfb.Put (Character'Val (Natural (C)));
      elsif C = 10 or else C = 13 or else C = 8 or else C = 9
        or else (C >= 32 and then C < 127)
      then
         Cake.Arch.VGA.Put (Character'Val (Natural (C)));
      end if;
   end Raw;

   procedure Init is
   begin
      Outb (Com + 1, 0);
      Outb (Com + 3, 16#80#);
      Outb (Com + 0, 1);
      Outb (Com + 1, 0);
      Outb (Com + 3, 16#03#);
      Outb (Com + 2, 16#C7#);
      Outb (Com + 4, 16#0B#);
   end Init;

   procedure Put (S : String) is
   begin
      for I in S'Range loop
         Raw (Cake.U8 (Character'Pos (S (I))));
      end loop;
   end Put;

   procedure Line (S : String) is
   begin
      Put (S);
      Raw (13);
      Raw (10);
   end Line;

   procedure Hex (V : Cake.U64) is
      D : constant String := "0123456789abcdef";
      N : Cake.U64;
   begin
      Put ("0x");
      for K in reverse 0 .. 15 loop
         N := Shift_Right (V, K * 4) and 15;
         Raw (Cake.U8 (Character'Pos (D (Natural (N) + 1))));
      end loop;
   end Hex;

   procedure Con (C : Character) is
   begin
      if Cake.Drivers.Vfb.Active then
         Cake.Drivers.Vfb.Put (C);
      else
         Cake.Arch.VGA.Put (C);
      end if;
   end Con;

   procedure Dec (V : Cake.U64) is
      B : String (1 .. 20) := (others => ' ');
      P : Natural := 20;
      X : Cake.U64 := V;
   begin
      loop
         B (P) := Character'Val (48 + Natural (X mod 10));
         X := X / 10;
         P := P - 1;
         exit when X = 0 or P = 0;
      end loop;
      Put (B (P + 1 .. 20));
   end Dec;
   procedure Cls is
   begin
      if Cake.Drivers.Vfb.Active then
         Cake.Drivers.Vfb.Clear;
      else
         Cake.Arch.VGA.Clear;
      end if;
   end Cls;
end Cake.Debug;
