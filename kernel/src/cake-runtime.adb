with System;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;
with Cake.Arch.CPU;

package body Cake.Runtime is
   package CPU renames Cake.Arch.CPU;

   type Byte_A is access all Cake.U8;
   for Byte_A'Storage_Size use 0;

   function As_Byte is new Ada.Unchecked_Conversion (System.Address, Byte_A);
   function To_Addr is new Ada.Unchecked_Conversion (Cake.U64, System.Address);
   function To_U64 is new Ada.Unchecked_Conversion (System.Address, Cake.U64);

   function Memcpy (D, S : System.Address; N : Size_T) return System.Address is
      DD : constant Cake.U64 := To_U64 (D);
      SS : constant Cake.U64 := To_U64 (S);
   begin
      for I in Size_T range 1 .. N loop
         As_Byte (To_Addr (DD + Cake.U64 (I - 1))).all :=
           As_Byte (To_Addr (SS + Cake.U64 (I - 1))).all;
      end loop;
      return D;
   end Memcpy;

   procedure Implicit_Return_Stub
     with Export => True, Convention => C,
          External_Name => "__gnat_rcheck_PE_Implicit_Return",
          No_Return => True;

   procedure Implicit_Return_Stub is
   begin
      loop
         null;
      end loop;
   end Implicit_Return_Stub;

   function Memmove (D, S : System.Address; N : Size_T) return System.Address is
      DD : constant Cake.U64 := To_U64 (D);
      SS : constant Cake.U64 := To_U64 (S);
   begin
      if DD < SS then
         for I in Size_T range 1 .. N loop
            As_Byte (To_Addr (DD + Cake.U64 (I - 1))).all :=
              As_Byte (To_Addr (SS + Cake.U64 (I - 1))).all;
         end loop;
      else
         for I in reverse Size_T range 1 .. N loop
            As_Byte (To_Addr (DD + Cake.U64 (I - 1))).all :=
              As_Byte (To_Addr (SS + Cake.U64 (I - 1))).all;
         end loop;
      end if;
      return D;
   end Memmove;

   function Memset (D : System.Address; C : Integer; N : Size_T) return System.Address is
      DD : constant Cake.U64 := To_U64 (D);
      V  : constant Cake.U8 := Cake.U8 (C mod 256);
   begin
      for I in Size_T range 1 .. N loop
         As_Byte (To_Addr (DD + Cake.U64 (I - 1))).all := V;
      end loop;
      return D;
   end Memset;

   function Memcmp (A, B : System.Address; N : Size_T) return Integer is
      AA : constant Cake.U64 := To_U64 (A);
      BB : constant Cake.U64 := To_U64 (B);
      X, Y : Cake.U8;
   begin
      for I in Size_T range 1 .. N loop
         X := As_Byte (To_Addr (AA + Cake.U64 (I - 1))).all;
         Y := As_Byte (To_Addr (BB + Cake.U64 (I - 1))).all;
         if X /= Y then
            return Integer (X) - Integer (Y);
         end if;
      end loop;
      return 0;
   end Memcmp;

   procedure Last_Chance (Src : System.Address; Line : Integer) is
   begin
      CPU.Panic ("ada check ihlali");
   end Last_Chance;

   procedure Rc_Overflow (Src : System.Address; Line : Integer) is
   begin
      CPU.Panic ("overflow check");
   end Rc_Overflow;

   procedure Rc_Range (Src : System.Address; Line : Integer) is
   begin
      CPU.Panic ("range check");
   end Rc_Range;

   procedure Rc_Index (Src : System.Address; Line : Integer) is
   begin
      CPU.Panic ("index check");
   end Rc_Index;

   procedure Rc_Access (Src : System.Address; Line : Integer) is
   begin
      CPU.Panic ("access check");
   end Rc_Access;

   procedure Rc_Length (Src : System.Address; Line : Integer) is
   begin
      CPU.Panic ("length check");
   end Rc_Length;

   procedure Rc_Divide (Src : System.Address; Line : Integer) is
   begin
      CPU.Panic ("divide check");
   end Rc_Divide;

   procedure Rc_Invalid (Src : System.Address; Line : Integer) is
   begin
      CPU.Panic ("invalid data");
   end Rc_Invalid;

   procedure Rc_Explicit (Src : System.Address; Line : Integer) is
   begin
      CPU.Panic ("explicit raise");
   end Rc_Explicit;

   procedure Rc_Discriminant (Src : System.Address; Line : Integer) is
   begin
      CPU.Panic ("discriminant check");
   end Rc_Discriminant;

   procedure Rc_Pe_Explicit (Src : System.Address; Line : Integer) is
   begin
      CPU.Panic ("precondition raise");
   end Rc_Pe_Explicit;

   procedure Rc_Se_Explicit (Src : System.Address; Line : Integer) is
   begin
      CPU.Panic ("storage error");
   end Rc_Se_Explicit;

   procedure Rc_Divide_By_Zero (Src : System.Address; Line : Integer) is
   begin
      CPU.Panic ("divide by zero");
   end Rc_Divide_By_Zero;
end Cake.Runtime;
