with System.Machine_Code; use System.Machine_Code;
with System.Storage_Elements; use System.Storage_Elements;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;

package body Cake.Arch.CPU is
   LF : constant Character := ASCII.LF;

   procedure Cli is begin Asm ("cli", Volatile => True); end Cli;
   procedure Sti is begin Asm ("sti", Volatile => True); end Sti;
   procedure Hlt is begin Asm ("hlt", Volatile => True); end Hlt;
   procedure Relax is begin Asm ("pause", Volatile => True); end Relax;

   procedure Lfence is
   begin
      Asm ("lfence", Volatile => True, Clobber => "memory");
   end Lfence;

   function Inb (Port : U16) return U8 is
      R : U8;
   begin
      Asm ("inb %%dx, %%al",
           Outputs  => U8'Asm_Output ("=a", R),
           Inputs   => U16'Asm_Input ("d", Port),
           Volatile => True);
      return R;
   end Inb;

   function Inw (Port : U16) return U16 is
      R : U16;
   begin
      Asm ("inw %%dx, %%ax",
           Outputs => U16'Asm_Output ("=a", R),
           Inputs  => U16'Asm_Input ("d", Port), Volatile => True);
      return R;
   end Inw;

   function Rd_Cr2 return Cake.U64 is
      R : Cake.U64;
   begin
      System.Machine_Code.Asm ("mov %%cr2, %0",
        Outputs => (Cake.U64'Asm_Output ("=r", R)), Volatile => True);
      return R;
   end Rd_Cr2;

   function Inl (Port : U16) return U32 is
      R : U32;
   begin
      Asm ("inl %%dx, %%eax",
           Outputs => U32'Asm_Output ("=a", R),
           Inputs  => U16'Asm_Input ("d", Port), Volatile => True);
      return R;
   end Inl;

   procedure Outb (Port : U16; V : U8) is
   begin
      Asm ("outb %%al, %%dx",
           Inputs => (U8'Asm_Input ("a", V), U16'Asm_Input ("d", Port)),
           Volatile => True);
   end Outb;

   procedure Outw (Port : U16; V : U16) is
   begin
      Asm ("outw %%ax, %%dx",
           Inputs => (U16'Asm_Input ("a", V), U16'Asm_Input ("d", Port)),
           Volatile => True);
   end Outw;

   procedure Outl (Port : U16; V : U32) is
   begin
      Asm ("outl %%eax, %%dx",
           Inputs => (U32'Asm_Input ("a", V), U16'Asm_Input ("d", Port)),
           Volatile => True);
   end Outl;

   function RdMSR (Index : U32) return U64 is
      Lo, Hi : U32;
   begin
      Asm ("rdmsr",
           Outputs  => (U32'Asm_Output ("=a", Lo), U32'Asm_Output ("=d", Hi)),
           Inputs   => U32'Asm_Input ("c", Index),
           Volatile => True);
      return Shift_Left (U64 (Hi), 32) or U64 (Lo);
   end RdMSR;

   procedure WrMSR (Index : U32; V : U64) is
   begin
      Asm ("wrmsr",
           Inputs => (U32'Asm_Input ("a", U32 (V and 16#FFFF_FFFF#)),
                      U32'Asm_Input ("d", U32 (Shift_Right (V, 32))),
                      U32'Asm_Input ("c", Index)),
           Volatile => True);
   end WrMSR;

   function Get_Cr0 return U64 is
      R : U64;
   begin
      Asm ("movq %%cr0, %0", Outputs => U64'Asm_Output ("=r", R), Volatile => True);
      return R;
   end Get_Cr0;

   procedure Set_Cr0 (V : U64) is
   begin
      Asm ("movq %0, %%cr0", Inputs => U64'Asm_Input ("r", V),
           Volatile => True, Clobber => "memory");
   end Set_Cr0;

   function Get_Cr3 return U64 is
      R : U64;
   begin
      Asm ("movq %%cr3, %0", Outputs => U64'Asm_Output ("=r", R), Volatile => True);
      return R;
   end Get_Cr3;

   procedure Set_Cr3 (V : U64) is
   begin
      Asm ("movq %0, %%cr3", Inputs => U64'Asm_Input ("r", V),
           Volatile => True, Clobber => "memory");
   end Set_Cr3;

   function Get_Cr4 return U64 is
      R : U64;
   begin
      Asm ("movq %%cr4, %0", Outputs => U64'Asm_Output ("=r", R), Volatile => True);
      return R;
   end Get_Cr4;

   procedure Set_Cr4 (V : U64) is
   begin
      Asm ("movq %0, %%cr4", Inputs => U64'Asm_Input ("r", V),
           Volatile => True, Clobber => "memory");
   end Set_Cr4;

   procedure Invlpg (V : U64) is
   begin
      Asm ("invlpg (%0)", Inputs => U64'Asm_Input ("r", V),
           Volatile => True, Clobber => "memory");
   end Invlpg;

   function Irq_Save return U64 is
      R : U64;
   begin
      Asm ("pushfq" & LF & "popq %0" & LF & "cli",
           Outputs => U64'Asm_Output ("=r", R),
           Volatile => True, Clobber => "memory");
      return R;
   end Irq_Save;

   procedure Irq_Restore (Flags : U64) is
   begin
      Asm ("pushq %0" & LF & "popfq",
           Inputs => U64'Asm_Input ("r", Flags),
           Volatile => True, Clobber => "memory");
   end Irq_Restore;

   function TSC return U64 is
      Lo, Hi : U32;
   begin
      Asm ("rdtsc",
           Outputs => (U32'Asm_Output ("=a", Lo), U32'Asm_Output ("=d", Hi)),
           Volatile => True);
      return Shift_Left (U64 (Hi), 32) or U64 (Lo);
   end TSC;

   function Random_Seed return U64 is
      R  : U64;
      Ok : U8;
   begin
      Asm ("rdrand %0" & LF & "setc %1",
           Outputs => (U64'Asm_Output ("=r", R), U8'Asm_Output ("=qm", Ok)),
           Volatile => True);
      if Ok = 0 then
         return TSC xor 16#9E37_79B9_7F4A_7C15#;
      end if;
      return R;
   end Random_Seed;

   procedure Panic (Msg : String) is
      type Vid is array (0 .. 1999) of U16;
      type Vid_A is access all Vid;
      for Vid_A'Storage_Size use 0;
      function Cvt is new Ada.Unchecked_Conversion (System.Address, Vid_A);
      S : constant Vid_A := Cvt (To_Address (16#B8000#));
   begin
      Cli;
      for I in 0 .. 1999 loop
         S (I) := 16#4F20#;
      end loop;
      for I in Msg'Range loop
         while (Inb (16#3FD#) and 16#20#) = 0 loop
            null;
         end loop;
         Outb (16#3F8#, U8 (Character'Pos (Msg (I))));
         if I - Msg'First < 80 then
            S (I - Msg'First) :=
              16#4F00# or U16 (Character'Pos (Msg (I)));
         end if;
      end loop;
      while (Inb (16#3FD#) and 16#20#) = 0 loop
         null;
      end loop;
      Outb (16#3F8#, 10);
      loop
         Hlt;
      end loop;
   end Panic;
   procedure Cpuid (Leaf, Subleaf : U32; A, B, C, D : out U32) is
   begin
      A := Leaf;
      C := Subleaf;
      Asm ("cpuid",
           Outputs => (U32'Asm_Output ("+a", A),
                       U32'Asm_Output ("=b", B),
                       U32'Asm_Output ("+c", C),
                       U32'Asm_Output ("=d", D)),
           Volatile => True);
   end Cpuid;

   function Max_Basic return U32 is
      A, B, C, D : U32;
   begin
      Cpuid (0, 0, A, B, C, D);
      return A;
   end Max_Basic;

   function Max_Extended return U32 is
      A, B, C, D : U32;
   begin
      Cpuid (16#8000_0000#, 0, A, B, C, D);
      return A;
   end Max_Extended;

   function Has_Smep return Boolean is
      A, B, C, D : U32;
   begin
      if Max_Basic < 7 then
         return False;
      end if;
      Cpuid (7, 0, A, B, C, D);
      return (B and 16#0000_0080#) /= 0;
   end Has_Smep;

   function Has_Smap return Boolean is
      A, B, C, D : U32;
   begin
      if Max_Basic < 7 then
         return False;
      end if;
      Cpuid (7, 0, A, B, C, D);
      return (B and 16#0010_0000#) /= 0;
   end Has_Smap;

   function Has_Nx return Boolean is
      A, B, C, D : U32;
   begin
      if Max_Extended < 16#8000_0001# then
         return False;
      end if;
      Cpuid (16#8000_0001#, 0, A, B, C, D);
      return (D and 16#0010_0000#) /= 0;
   end Has_Nx;
end Cake.Arch.CPU;
