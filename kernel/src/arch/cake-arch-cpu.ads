with Cake; use Cake;
with System;

package Cake.Arch.CPU is
   pragma Preelaborate;

   procedure Cli;
   procedure Sti;
   procedure Hlt;
   procedure Relax;
   procedure Lfence;

   function  Inb  (Port : U16) return U8;
   function  Inw  (Port : U16) return U16;
   function  Inl  (Port : U16) return U32;
   procedure Outb (Port : U16; V : U8);
   procedure Outw (Port : Cake.U16; V : Cake.U16);
   procedure Outl (Port : U16; V : U32);

   function  RdMSR (Index : U32) return U64;
   procedure WrMSR (Index : U32; V : U64);

   function  Get_Cr0 return U64;
   procedure Set_Cr0 (V : U64);
   function  Get_Cr3 return U64;
   procedure Set_Cr3 (V : U64);
   function  Get_Cr4 return U64;
   procedure Set_Cr4 (V : U64);
   procedure Invlpg (V : U64);

   function  Irq_Save return U64;
   procedure Irq_Restore (Flags : U64);
   function  TSC return U64;
   function  Random_Seed return U64;

   procedure Panic (Msg : String) with No_Return;
   procedure Cpuid (Leaf, Subleaf : U32; A, B, C, D : out U32);
   function Has_Smep return Boolean;
   function Has_Smap return Boolean;
   function Has_Nx return Boolean;
   function Rd_Cr2 return Cake.U64;
end Cake.Arch.CPU;
