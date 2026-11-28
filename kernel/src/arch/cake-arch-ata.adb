with System;
with Interfaces; use Interfaces;
with System.Machine_Code; use System.Machine_Code;
with Ada.Unchecked_Conversion;

package body Cake.Arch.ATA is
   type Byte_A is access all Cake.U8;
   for Byte_A'Storage_Size use 0;
   function As_Byte is new Ada.Unchecked_Conversion (System.Address, Byte_A);

   function To_U64 is new Ada.Unchecked_Conversion (System.Address, Cake.U64);
   function To_Addr is new Ada.Unchecked_Conversion (Cake.U64, System.Address);

   Ok : Boolean := False;

   function Present return Boolean is
   begin
      return Ok;
   end Present;

   function Inb (P : Cake.U16) return Cake.U8 is
      V : Cake.U8;
   begin
      Asm ("inb %w1, %b0",
           Outputs => Cake.U8'Asm_Output ("=a", V),
           Inputs => Cake.U16'Asm_Input ("Nd", P),
           Volatile => True);
      return V;
   end Inb;

   procedure Outb (P : Cake.U16; V : Cake.U8) is
   begin
      Asm ("outb %b0, %w1",
           Inputs => (Cake.U8'Asm_Input ("a", V),
                      Cake.U16'Asm_Input ("Nd", P)),
           Volatile => True);
   end Outb;

   function Inw (P : Cake.U16) return Cake.U16 is
      V : Cake.U16;
   begin
      Asm ("inw %w1, %w0",
           Outputs => Cake.U16'Asm_Output ("=a", V),
           Inputs => Cake.U16'Asm_Input ("Nd", P),
           Volatile => True);
      return V;
   end Inw;

   procedure Outw (P : Cake.U16; V : Cake.U16) is
   begin
      Asm ("outw %w0, %w1",
           Inputs => (Cake.U16'Asm_Input ("a", V),
                      Cake.U16'Asm_Input ("Nd", P)),
           Volatile => True);
   end Outw;

   procedure Wait_Bsy is
      S : Cake.U8;
   begin
      for I in 1 .. 200000 loop
         S := Inb (16#1F7#);
         exit when (S and 16#80#) = 0;
      end loop;
   end Wait_Bsy;

   procedure Wait_Drq is
      S : Cake.U8;
   begin
      for I in 1 .. 200000 loop
         S := Inb (16#1F7#);
         exit when (S and 16#08#) /= 0 or else (S and 16#01#) /= 0;
      end loop;
   end Wait_Drq;

   procedure Init is
      S : Cake.U8 := 0;
   begin
      Outb (16#1F6#, 16#E0#);
      for I in 1 .. 10 loop
         S := Inb (16#1F7#);
      end loop;
      if S = 16#FF# then
         Ok := False;
      else
         Ok := True;
      end if;
   end Init;

   function Identify_Sectors return Cake.U32 is
      St : U8;
      W  : U16;
      Lo : U32 := 0;
      Hi : U32 := 0;
   begin
      if not Ok then
         return 0;
      end if;
      Wait_Bsy;
      Outb (16#1F6#, 16#E0#);
      Outb (16#1F7#, 16#EC#);
      for I in 1 .. 200000 loop
         St := Inb (16#1F7#);
         exit when (St and 16#80#) = 0;
      end loop;
      if St = 0 or else St = 16#FF# then
         return 0;
      end if;
      Wait_Drq;
      for I in 0 .. 255 loop
         W := Inw (16#1F0#);
         if I = 60 then
            Lo := U32 (W);
         end if;
         if I = 61 then
            Hi := U32 (W);
         end if;
      end loop;
      return Lo or Shift_Left (Hi and 16#0FFF#, 16);
   end Identify_Sectors;

   procedure Read_Sectors (LBA : Cake.U32; Count : Cake.U8; Dst : System.Address) is
      Base : Cake.U64 := To_U64 (Dst);
      V    : Cake.U16;
   begin
      if not Ok or else Count = 0 then
         return;
      end if;
      Wait_Bsy;
      Outb (16#1F6#, 16#E0# or Cake.U8 (Shift_Right (LBA, 24) and 16#0F#));
      Outb (16#1F2#, Count);
      Outb (16#1F3#, Cake.U8 (LBA and 16#FF#));
      Outb (16#1F4#, Cake.U8 (Shift_Right (LBA, 8) and 16#FF#));
      Outb (16#1F5#, Cake.U8 (Shift_Right (LBA, 16) and 16#FF#));
      Outb (16#1F7#, 16#20#);
      for S in 1 .. Cake.U32 (Count) loop
         Wait_Bsy;
         Wait_Drq;
         for W in 0 .. 255 loop
            V := Inw (16#1F0#);
            As_Byte (To_Addr (Base)).all := Cake.U8 (V and 16#FF#);
            As_Byte (To_Addr (Base + 1)).all := Cake.U8 (Shift_Right (V, 8));
            Base := Base + 2;
         end loop;
      end loop;
   end Read_Sectors;

   procedure Write_Sectors (LBA : Cake.U32; Count : Cake.U8; Src : System.Address) is
      Base : Cake.U64 := To_U64 (Src);
      Lo   : Cake.U8;
      Hi   : Cake.U8;
   begin
      if not Ok or else Count = 0 then
         return;
      end if;
      Wait_Bsy;
      Outb (16#1F6#, 16#E0# or Cake.U8 (Shift_Right (LBA, 24) and 16#0F#));
      Outb (16#1F2#, Count);
      Outb (16#1F3#, Cake.U8 (LBA and 16#FF#));
      Outb (16#1F4#, Cake.U8 (Shift_Right (LBA, 8) and 16#FF#));
      Outb (16#1F5#, Cake.U8 (Shift_Right (LBA, 16) and 16#FF#));
      Outb (16#1F7#, 16#30#);
      for S in 1 .. Cake.U32 (Count) loop
         Wait_Bsy;
         Wait_Drq;
         for W in 0 .. 255 loop
            Lo := As_Byte (To_Addr (Base)).all;
            Hi := As_Byte (To_Addr (Base + 1)).all;
            Outw (16#1F0#, Cake.U16 (Lo) or Shift_Left (Cake.U16 (Hi), 8));
            Base := Base + 2;
         end loop;
      end loop;
      Outb (16#1F7#, 16#E7#);
      Wait_Bsy;
   end Write_Sectors;
end Cake.Arch.ATA;
