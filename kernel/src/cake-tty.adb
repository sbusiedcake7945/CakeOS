with System;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;
with Cake.Arch.CPU;
with Cake.Arch.MMU;
with Cake.Arch.PS2;
with Cake.Drivers.Vfb;
with Cake.Proc;

package body Cake.TTY is
   package CPU renames Cake.Arch.CPU;
   package MMU renames Cake.Arch.MMU;
   package PS2 renames Cake.Arch.PS2;
   package Vfb renames Cake.Drivers.Vfb;

   type Byte_A is access all Cake.U8;
   for Byte_A'Storage_Size use 0;
   function As_Byte is new Ada.Unchecked_Conversion (System.Address, Byte_A);
   function To_Addr is new Ada.Unchecked_Conversion (Cake.U64, System.Address);

   Raw  : Boolean := False;
   Echo : Boolean := True;

   procedure Store (P2 : Cake.U64; B : Cake.U8) is
   begin
      As_Byte (To_Addr (Cake.Direct_Map + P2)).all := B;
   end Store;

   function Load (P2 : Cake.U64) return Cake.U8 is
   begin
      return As_Byte (To_Addr (Cake.Direct_Map + P2)).all;
   end Load;

   procedure Put (C : Character) is
   begin
      Vfb.Put (C);
      CPU.Outb (16#3F8#, Character'Pos (C));
   end Put;

   procedure Put_Byte (B : Cake.U8) is
   begin
      Put (Character'Val (Natural (B)));
   end Put_Byte;

Owner : Cake.U64 := 0;
   Own_Chan : constant Cake.U64 := 16#7777_0001#;

   function Read (User_VA : Cake.U64; Max : Cake.U64) return Cake.U64 is
      Count : Cake.U64 := 0;
      Ch    : Cake.U8;
      P2    : Cake.U64;
      Res   : Cake.U64 := 0;
   begin
      while Owner /= 0 and then Owner /= Cake.Proc.Current_Pid loop
         Cake.Proc.Sleep_Chan (Own_Chan);
      end loop;
      Owner := Cake.Proc.Current_Pid;
      if Max = 0 then
         Res := 0;
      elsif Raw then
         loop
            exit when PS2.Pop (Ch);
            Cake.Proc.Sleep_Chan (PS2.Kbd_Chan);
         end loop;
         P2 := MMU.Translate (CPU.Get_Cr3, User_VA);
         if P2 = 0 then
            Res := 0;
         else
            Store (P2, Ch);
            Res := 1;
         end if;
      else
         loop
            loop
               exit when PS2.Pop (Ch);
               Cake.Proc.Sleep_Chan (PS2.Kbd_Chan);
            end loop;
            if Ch = 13 then
               Ch := 10;
            end if;
            if Ch = 10 then
               Put (ASCII.LF);
               P2 := MMU.Translate (CPU.Get_Cr3, User_VA + Count);
               if P2 = 0 then
                  Res := Count;
                  exit;
               end if;
               Store (P2, Ch);
               Count := Count + 1;
               Res := Count;
               exit;
            elsif Ch = 4 then
               if Count = 0 then
                  Res := 0;
                  exit;
               end if;
            elsif Ch = 8 then
               if Count > 0 then
                  Count := Count - 1;
                  if Echo then
                     Put (ASCII.BS);
                     Put (' ');
                     Put (ASCII.BS);
                  end if;
               end if;
            elsif Ch >= 32 and then Ch < 127 and then Count < Max then
               P2 := MMU.Translate (CPU.Get_Cr3, User_VA + Count);
               if P2 = 0 then
                  Res := Count;
                  exit;
               end if;
               Store (P2, Ch);
               Count := Count + 1;
               if Echo then
                  Put_Byte (Ch);
               end if;
            end if;
         end loop;
      end if;
      Owner := 0;
      Cake.Proc.Wake_Chan (Own_Chan);
      return Res;
   end Read;

   function Write (User_VA : Cake.U64; Len : Cake.U64) return Cake.U64 is
      Off : Cake.U64 := 0;
      P2  : Cake.U64;
   begin
      while Off < Len loop
         P2 := MMU.Translate (CPU.Get_Cr3, User_VA + Off);
         exit when P2 = 0;
         Put_Byte (Load (P2));
         Off := Off + 1;
      end loop;
      return Off;
   end Write;

   procedure Set_Raw (On : Boolean) is
   begin
      Raw := On;
   end Set_Raw;

   procedure Set_Echo (On : Boolean) is
   begin
      Echo := On;
   end Set_Echo;

   function Raw_Mode return Boolean is (Raw);
   function Echo_Mode return Boolean is (Echo);
end Cake.TTY;
