with System;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;
with Cake.Arch.CPU;
with Cake.Arch.IDT;
with Cake.Debug;
with Cake.Evdev;
with Cake.Proc;
with Cake.Arch.Exceptions;

package body Cake.Arch.PS2 is
   package CPU renames Cake.Arch.CPU;

   type U64_A is access all Cake.U64;
   for U64_A'Storage_Size use 0;
   function To_U64 is new Ada.Unchecked_Conversion (System.Address, Cake.U64);

   Buf_Size : constant := 256;
   Buf      : array (0 .. Buf_Size - 1) of Cake.U8;
   Head     : Natural := 0 with Volatile;
   Tail     : Natural := 0 with Volatile;
   Shift_Down : Boolean := False;
   Ctrl_Down : Boolean := False;
   Ext : Boolean := False;
   Key_Down : array (0 .. 255) of Boolean := (others => False);
   Last_Make : array (0 .. 127) of Cake.U64 := (others => 0);

   function Pop (C : out Cake.U8) return Boolean is
   begin
      if Head = Tail then
         return False;
      end if;
      C := Buf (Tail);
      Tail := (Tail + 1) mod Buf_Size;
      return True;
   end Pop;

   procedure Push (C : Cake.U8) is
      Next : constant Natural := (Head + 1) mod Buf_Size;
   begin
      if Next /= Tail then
         Buf (Head) := C;
         Head := Next;
         Cake.Proc.Wake_Chan (Kbd_Chan);
      end if;
   end Push;

   function Map_Sc (Sc : Cake.U8) return Cake.U8 is
   begin
      case Sc is
         when 16#1C# => return 10;
         when 16#0E# => return 8;
         when 16#39# => return 32;
         when 16#01# => return 27;
         when 16#02# => return Character'Pos ('1');
         when 16#03# => return Character'Pos ('2');
         when 16#04# => return Character'Pos ('3');
         when 16#05# => return Character'Pos ('4');
         when 16#06# => return Character'Pos ('5');
         when 16#07# => return Character'Pos ('6');
         when 16#08# => return Character'Pos ('7');
         when 16#09# => return Character'Pos ('8');
         when 16#0A# => return Character'Pos ('9');
         when 16#0B# => return Character'Pos ('0');
         when 16#10# => return Character'Pos ('q');
         when 16#11# => return Character'Pos ('w');
         when 16#12# => return Character'Pos ('e');
         when 16#13# => return Character'Pos ('r');
         when 16#14# => return Character'Pos ('t');
         when 16#15# => return Character'Pos ('y');
         when 16#16# => return Character'Pos ('u');
         when 16#17# => return Character'Pos ('i');
         when 16#18# => return Character'Pos ('o');
         when 16#19# => return Character'Pos ('p');
         when 16#1E# => return Character'Pos ('a');
         when 16#1F# => return Character'Pos ('s');
         when 16#20# => return Character'Pos ('d');
         when 16#21# => return Character'Pos ('f');
         when 16#22# => return Character'Pos ('g');
         when 16#23# => return Character'Pos ('h');
         when 16#24# => return Character'Pos ('j');
         when 16#25# => return Character'Pos ('k');
         when 16#26# => return Character'Pos ('l');
         when 16#2C# => return Character'Pos ('z');
         when 16#2D# => return Character'Pos ('x');
         when 16#2E# => return Character'Pos ('c');
         when 16#2F# => return Character'Pos ('v');
         when 16#30# => return Character'Pos ('b');
         when 16#31# => return Character'Pos ('n');
         when 16#32# => return Character'Pos ('m');
         when 16#35# => return Character'Pos ('/');
         when 16#34# => return Character'Pos ('.');
         when 16#33# => return Character'Pos (',');
         when 16#0C# => return Character'Pos ('-');
         when 16#0D# => return Character'Pos ('=');
         when 16#27# => return Character'Pos (';');
         when 16#28# => return Character'Pos (''');
         when 16#1A# => return Character'Pos ('[');
         when 16#1B# => return Character'Pos (']');
         when 16#2B# => return Character'Pos ('\');
         when others => return 0;
      end case;
   end Map_Sc;

   function Shift_Char (C : Cake.U8) return Cake.U8 is
   begin
      if C >= Character'Pos ('a') and then C <= Character'Pos ('z') then
         return C - 32;
      end if;
      case C is
         when Character'Pos ('1') => return Character'Pos ('!');
         when Character'Pos ('2') => return Character'Pos ('@');
         when Character'Pos ('3') => return Character'Pos ('#');
         when Character'Pos ('4') => return Character'Pos ('$');
         when Character'Pos ('5') => return Character'Pos ('%');
         when Character'Pos ('6') => return Character'Pos ('^');
         when Character'Pos ('7') => return Character'Pos ('&');
         when Character'Pos ('8') => return Character'Pos ('*');
         when Character'Pos ('9') => return Character'Pos ('(');
         when Character'Pos ('0') => return Character'Pos (')');
         when Character'Pos ('-') => return Character'Pos ('_');
         when Character'Pos ('=') => return Character'Pos ('+');
         when Character'Pos ('[') => return Character'Pos ('{');
         when Character'Pos (']') => return Character'Pos ('}');
         when Character'Pos (';') => return Character'Pos (':');
         when Character'Pos (''') => return Character'Pos ('"');
         when Character'Pos ('\') => return Character'Pos ('|');
         when Character'Pos (',') => return Character'Pos ('<');
         when Character'Pos ('.') => return Character'Pos ('>');
         when Character'Pos ('/') => return Character'Pos ('?');
         when others => return C;
      end case;
   end Shift_Char;

   procedure Pump is
      St : Cake.U8;
      Sc : Cake.U8;
      C  : Cake.U8;
   begin
      St := CPU.Inb (16#64#);
      if (St and 1) = 0 then
         return;
      end if;
      Sc := CPU.Inb (16#60#);
      if (St and 16#20#) /= 0 then
         return;
      end if;
      if Sc = 16#E0# then
         Ext := True;
         return;
      end if;
      if Sc = 16#2A# or else Sc = 16#36# then
         Shift_Down := True;
      elsif Sc = 16#AA# or else Sc = 16#B6# then
         Shift_Down := False;
      elsif Sc = 16#1D# then
         Ctrl_Down := True;
      elsif Sc = 16#9D# then
         Ctrl_Down := False;
      elsif (Sc and 16#80#) /= 0 then
            Ext := False;
            Key_Down (Natural (Sc and 16#7F#)) := False;
            Cake.Evdev.Push (0, U16 (Cake.Evdev.Ev_Key),
                             U16 (Sc and 16#7F#), 0);
      elsif Ext then
            Ext := False;
            case Sc is
               when 16#48# =>
                  if not Key_Down (16#48#) then
                     Key_Down (16#48#) := True;
                     Push (16#80#);
                  end if;
               when 16#50# =>
                  if not Key_Down (16#50#) then
                     Key_Down (16#50#) := True;
                     Push (16#81#);
                  end if;
               when 16#4B# =>
                  if not Key_Down (16#4B#) then
                     Key_Down (16#4B#) := True;
                     Push (16#82#);
                  end if;
               when 16#4D# =>
                  if not Key_Down (16#4D#) then
                     Key_Down (16#4D#) := True;
                     Push (16#83#);
                  end if;
               when others => null;
            end case;
      else
         if Ctrl_Down and then Sc = 16#2E# then
            declare
               J : constant Cake.U64 := Cake.Proc.Fg_Job_Pid;
            begin
               if J /= 0 then
                  Cake.Proc.Send_Sig (J, Cake.Proc.Sig_INT);
               end if;
            end;
         elsif Ctrl_Down and then Sc = 16#20# then
            Push (4);
         else
            declare
               Now    : constant Cake.U64 := Cake.Arch.Exceptions.Ticks;
               Is_Rep : constant Boolean :=
                 Last_Make (Natural (Sc)) /= 0
                 and then (Now - Last_Make (Natural (Sc))) < 20;
            begin
               Last_Make (Natural (Sc)) := Now;
               Key_Down (Natural (Sc)) := True;
               if Is_Rep then
                  Cake.Evdev.Push (0, U16 (Cake.Evdev.Ev_Key), U16 (Sc), 2);
               else
                  Cake.Evdev.Push (0, U16 (Cake.Evdev.Ev_Key), U16 (Sc), 1);
                  C := Map_Sc (Sc);
                  if C /= 0 then
                     if Shift_Down then
                        C := Shift_Char (C);
                     end if;
                     Push (C);
                  end if;
               end if;
            end;
         end if;
      end if;
   end Pump;

   procedure IRQ1_Handler is
   begin
      Pump;
   end IRQ1_Handler;

   procedure Init is
      C  : Cake.U8;
      St : Cake.U8;
   begin
      loop
         St := CPU.Inb (16#64#);
         exit when (St and 1) = 0;
         C := CPU.Inb (16#60#);
      end loop;
      CPU.Outb (16#64#, 16#AE#);
      loop
         exit when (CPU.Inb (16#64#) and 2) = 0;
      end loop;
      loop
         St := CPU.Inb (16#64#);
         exit when (St and 1) = 0;
         C := CPU.Inb (16#60#);
      end loop;
      CPU.Outb (16#64#, 16#20#);
      loop
         exit when (CPU.Inb (16#64#) and 1) /= 0;
      end loop;
      C := CPU.Inb (16#60#);
      C := C or 16#41#;
      C := C and not 16#10#;
      CPU.Outb (16#64#, 16#60#);
      loop
         exit when (CPU.Inb (16#64#) and 2) = 0;
      end loop;
      CPU.Outb (16#60#, C);
      loop
         exit when (CPU.Inb (16#64#) and 2) = 0;
      end loop;
   end Init;

   procedure Enable_Irq is
      St : Cake.U8;
      C  : Cake.U8;
   begin
      loop
         St := CPU.Inb (16#64#);
         exit when (St and 1) = 0;
         C := CPU.Inb (16#60#);
      end loop;
      CPU.Outb (16#21#, CPU.Inb (16#21#) and 16#FD#);
   end Enable_Irq;
end Cake.Arch.PS2;
