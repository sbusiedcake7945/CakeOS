with Cake.Arch.Exceptions;
with System;
with System.Machine_Code; use System.Machine_Code;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;
with Cake.Arch.CPU;
with Cake.Arch.MMU;
with Cake.Arch.IDT;
with Cake.Arch.Timer;
with Cake.Arch.GDT;
with Cake.MM.Physical;
with Cake.Debug;
with Cake.Userland.Hello;
with Cake.Exec;
with Cake.User_Blob;
with Cake.FS;
with Cake.Arch.ATA;
with Cake.Proc;
with Cake.Crypto;
with Cake.Arch.VGA;
with Cake.Arch.PS2;
with Cake.Drivers.Vfb;

package body Cake.Boot is
   package CPU renames Cake.Arch.CPU;
   package MMU renames Cake.Arch.MMU;
   package Physical renames Cake.MM.Physical;
   package Debug renames Cake.Debug;
   package IDT renames Cake.Arch.IDT;
   package Exc renames Cake.Arch.Exceptions;
   package Timer renames Cake.Arch.Timer;

   function To_U64 is new Ada.Unchecked_Conversion (System.Address, U64);
   function To_Addr is new Ada.Unchecked_Conversion (U64, System.Address);

   LF : constant Character := ASCII.LF;

   Hdr_Sum : constant U32 := 16#E852_50D6# + 48;

   type MB2_Header is record
      Magic    : U32;
      Arch     : U32;
      Length   : U32;
      Checksum : U32;
      Fb_Type  : U16;
      Fb_Flag  : U16;
      Fb_Size  : U32;
      Fb_W     : U32;
      Fb_H     : U32;
      Fb_D     : U32;
      Fb_Pad   : U32;
      Tag_Type : U16;
      Tag_Flag : U16;
      Tag_Size : U32;
   end record with Pack, Size => 384;

   Header : constant MB2_Header :=
     (16#E852_50D6#, 0, 48, 0 - Hdr_Sum, 5, 0, 24, 0, 0, 0, 0, 0, 0, 8)
     with Export => True, Convention => Assembler,
          External_Name => "cake_mb2_header", Linker_Section => ".mb2";

   type Gdt_Array is array (0 .. 4) of U64;

   Boot_GDT : constant Gdt_Array :=
     (0,
      16#0020_9A00_0000_0000#,
      16#0000_9200_0000_0000#,
      16#0020_FA00_0000_0000#,
      16#0000_F200_0000_0000#)
     with Export => True, Convention => Assembler,
          External_Name => "cake_gdt", Linker_Section => ".boot.rodata";

   MB2_Info : aliased U32 := 0
     with Export => True, Convention => Assembler,
          External_Name => "cake_mb2_info", Linker_Section => ".boot.data";

   Boot_Stack : array (0 .. 16383) of U8 := (others => 0)
     with Export => True, Convention => Assembler,
          External_Name => "cake_boot_stack",
          Linker_Section => ".boot.bss", Alignment => 16;

   type U32_A is access all U32;
   for U32_A'Storage_Size use 0;
   function As_U32 is new Ada.Unchecked_Conversion (System.Address, U32_A);

   function Detect_Mem return U64 is
      Info : constant U64 := U64 (MB2_Info);
      Base : U64;
      P    : U64;
      Last : U64;
      Tt   : U32;
      Ts   : U32;
      Up   : U32;
   begin
      if Info = 0 then
         return 536870912;
      end if;
      Base := Direct_Map + Info;
      Last := Base + U64 (As_U32 (To_Addr (Base)).all);
      P := Base + 8;
      while P + 8 <= Last loop
         Tt := As_U32 (To_Addr (P)).all;
         Ts := As_U32 (To_Addr (P + 4)).all;
         exit when Tt = 0;
         if Tt = 4 then
            Up := As_U32 (To_Addr (P + 12)).all;
            return U64 (Up + 1024) * 1024;
         end if;
         P := P + U64 ((Ts + 7) and not 7);
      end loop;
      return 536870912;
   end Detect_Mem;

   Fb_Addr  : U64 := 0;
   Fb_Pitch : U64 := 0;
   Fb_W     : U64 := 0;
   Fb_H     : U64 := 0;
   Fb_Bpp   : U8 := 0;
   Fb_Ok    : Boolean := False;

   procedure Find_Fb is
      Info : constant U64 := U64 (MB2_Info);
      Base : U64;
      Last : U64;
      P    : U64;
      Tt   : U32;
      Ts   : U32;
   begin
      if Info = 0 then
         return;
      end if;
      Base := Direct_Map + Info;
      Last := Base + U64 (As_U32 (To_Addr (Base)).all);
      P := Base + 8;
      while P + 8 <= Last loop
         Tt := As_U32 (To_Addr (P)).all;
         Ts := As_U32 (To_Addr (P + 4)).all;
         exit when Tt = 0;
         if Tt = 8 and then Ts >= 34 then
            Fb_Addr := U64 (As_U32 (To_Addr (P + 8)).all)
              or Shift_Left (U64 (As_U32 (To_Addr (P + 12)).all), 32);
            Fb_Pitch := U64 (As_U32 (To_Addr (P + 16)).all);
            Fb_W := U64 (As_U32 (To_Addr (P + 20)).all);
            Fb_H := U64 (As_U32 (To_Addr (P + 24)).all);
            Fb_Bpp := U8 (As_U32 (To_Addr (P + 28)).all and 16#FF#);
            Fb_Ok := True;
            exit;
         end if;
         P := P + U64 ((Ts + 7) and not 7);
      end loop;
   end Find_Fb;
   
   Kernel_End_Sym : U8 with Import, Convention => Assembler,
     External_Name => "cake_kernel_end";

   procedure Thread_A is
      Counter : U64 := 0;
   begin
      loop
         Counter := Counter + 1;
         if Counter mod 100 = 0 then
            Debug.Put ("A:");
            Debug.Dec (Counter);
            Debug.Line ("");
         end if;
         CPU.Hlt;
      end loop;
   end Thread_A;

   procedure Thread_B is
      Counter : U64 := 0;
   begin
      loop
         Counter := Counter + 1;
         if Counter mod 100 = 0 then
            Debug.Put ("B:");
            Debug.Dec (Counter);
            Debug.Line ("");
         end if;
         CPU.Hlt;
      end loop;
   end Thread_B;

   procedure Trampoline is
   begin
      Asm (
        ".globl cake_entry" & LF &
        "cake_entry:" & LF &
        ".code32" & LF &
        "cli" & LF &
        "cld" & LF &
        "movl %%ebx, cake_mb2_info" & LF &
        "movl $0x70000, %%edi" & LF &
        "xorl %%eax, %%eax" & LF &
        "movl $0x1400, %%ecx" & LF &
        "rep stosl" & LF &
        "movl $0x71003, 0x70000" & LF &
        "movl $0x74003, 0x70800" & LF &
        "movl $0x73003, 0x70ff8" & LF &
        "movl $0x72003, 0x71000" & LF &
        "movl $0x72003, 0x73ff0" & LF &
        "movl $0x72003, 0x74000" & LF &
        "movl $0x72000, %%edi" & LF &
        "movl $0x83, %%eax" & LF &
        "movl $512, %%ecx" & LF &
        "1:" & LF &
        "movl %%eax, (%%edi)" & LF &
        "movl $0, 4(%%edi)" & LF &
        "addl $0x200000, %%eax" & LF &
        "addl $8, %%edi" & LF &
        "decl %%ecx" & LF &
        "jnz 1b" & LF &
        "movl $0x70000, %%eax" & LF &
        "movl %%eax, %%cr3" & LF &
        "movl %%cr4, %%eax" & LF &
        "orl $0x20, %%eax" & LF &
        "movl %%eax, %%cr4" & LF &
        "movl $0xc0000080, %%ecx" & LF &
        "rdmsr" & LF &
        "orl $0x900, %%eax" & LF &
        "wrmsr" & LF &
        "movl %%cr0, %%eax" & LF &
        "orl $0x80010001, %%eax" & LF &
        "movl %%eax, %%cr0" & LF &
        "movw $39, 0x76000" & LF &
        "movl $cake_gdt, 0x76002" & LF &
        "lgdt 0x76000" & LF &
        "ljmp $0x08, $cake_lm64" & LF &
        "cake_lm64:" & LF &
        ".code64" & LF &
        "movw $0x10, %%ax" & LF &
        "movw %%ax, %%ds" & LF &
        "movw %%ax, %%es" & LF &
        "movw %%ax, %%ss" & LF &
        "xorw %%ax, %%ax" & LF &
        "movw %%ax, %%fs" & LF &
        "movw %%ax, %%gs" & LF &
        "movabsq $cake_boot_stack+16384, %%rsp" & LF &
        "xorq %%rbp, %%rbp" & LF &
        "movabsq $cake_main, %%rax" & LF &
        "jmp *%%rax" & LF,
        Volatile => True, Clobber => "memory");
   end Trampoline;

   procedure Enter_User is
   begin
      Asm ("movl $0x23, %%eax" & LF &
           "movw %%ax, %%ds" & LF &
           "movw %%ax, %%es" & LF &
           "xorw %%ax, %%ax" & LF &
           "movw %%ax, %%fs" & LF &
           "movw %%ax, %%gs" & LF &
           "movq $0x23, %%rax" & LF &
           "pushq %%rax" & LF &
           "movq $0x104000, %%rax" & LF &
           "pushq %%rax" & LF &
           "pushq $0x202" & LF &
           "pushq $0x1B" & LF &
           "movq $0x100000, %%rax" & LF &
           "pushq %%rax" & LF &
           "iretq",
           Volatile => True);
      loop
         CPU.Hlt;
      end loop;
   end Enter_User;

   procedure Main is
      Total : constant U64 := Detect_Mem;
      Top   : constant U32 := U32 (Total / Page_Size) - 1;
   begin
      Debug.Init;
      Cake.Arch.VGA.Init;
      Debug.Line ("cakeOS 0.1 x86_64");

      declare
         Cr4 : U64 := CPU.Get_Cr4;
      begin
         if CPU.Has_Smep then
            Cr4 := Cr4 or 16#0010_0000#;
         end if;
         if CPU.Has_Smap then
            Cr4 := Cr4 and not 16#0020_0000#;
         end if;
         CPU.Set_Cr4 (Cr4);
      end;
      if CPU.Has_Nx then
         CPU.WrMSR (16#C000_0080#, CPU.RdMSR (16#C000_0080#) or 16#800#);
      end if;
      Debug.Line ("cpu settings loaded");
      if Cake.Crypto.Self_Test then
         Debug.Line ("crypto: sha256 ok");
      else
         Debug.Line ("crypto: sha256 error");
      end if;

      declare
         Kend : constant U64 := To_U64 (Kernel_End_Sym'Address)
           - 16#FFFF_FFFF_8000_0000#;
         Mb   : constant U64 := (Kend + 16#0FFF#) and not 16#0FFF#;
         Ff   : constant U32 := U32 ((Mb + 16#4_0000#) / Page_Size);
      begin
         Physical.Init (Direct_Map + Mb, Top);
         Physical.Offer (Ff, Top - Ff + 1);
      end;
      Debug.Put ("buddy: empty frames: ");
      Debug.Dec (Physical.Available);
      Debug.Line ("");

      MMU.Init (Total);
      Debug.Put ("cr3: ");
      Debug.Hex (CPU.Get_Cr3);
      Debug.Line ("");

      Find_Fb;
      if Fb_Ok then
         declare
            Page_Base : constant U64 := Fb_Addr and not 4095;
            Pages     : constant U64 :=
              ((Fb_Addr - Page_Base) + Fb_Pitch * Fb_H + 4095) / 4096;
         begin
            for I in U64 range 0 .. Pages - 1 loop
               MMU.Map (CPU.Get_Cr3,
                        Direct_Map + Page_Base + I * 4096,
                        Page_Base + I * 4096,
                        MMU.Kernel_RW);
            end loop;
            Cake.Drivers.Vfb.Init (Fb_Addr, Fb_Pitch, Fb_W, Fb_H, Fb_Bpp);
         end;
         if Cake.Drivers.Vfb.Active then
            Debug.Line ("vfb: framebuffer active");
         end if;
      end if;

      Debug.Put ("alloc test: ");
      Debug.Hex (To_U64 (Physical.To_Virt (Physical.Alloc_One)));

      Cake.Arch.ATA.Init;
      if Cake.Arch.ATA.Present then
         declare
            Sectors : constant U32 := Cake.Arch.ATA.Identify_Sectors;
            Pages   : constant U64 := U64 (Sectors) / 8;
            Ord     : Natural := 0;
            Done    : U32 := 0;
            Chunk   : U32;
            Ks      : U32;
            Base    : U64;
            Buf     : System.Address;
            Dst     : System.Address;
         begin
            if Sectors = 0 then
               CPU.Panic ("boot: disk identify failed");
            end if;
            while Shift_Left (U64 (1), Ord) < Pages loop
               Ord := Ord + 1;
            end loop;
            Ks := Physical.Alloc (Ord);
            if Ks = Physical.No_Frame then
               CPU.Panic ("boot: no room for sysroot");
            end if;
            Base := Physical.To_Phys (Ks);
            Buf := To_Addr (Direct_Map + Base);
            while Done < Sectors loop
               if Sectors - Done < 255 then
                  Chunk := Sectors - Done;
               else
                  Chunk := 255;
               end if;
               Dst := To_Addr (Direct_Map + Base + U64 (Done) * 512);
               Cake.Arch.ATA.Read_Sectors (Done, U8 (Chunk), Dst);
               Done := Done + Chunk;
            end loop;
            Cake.FS.Set_Sysroot (Buf, U64 (Sectors) * 512);
            Debug.Put ("ata: sysroot loaded, sectors=");
            Debug.Dec (U64 (Sectors));
            Debug.Line ("");
         end;
      end if;

      IDT.Init;
      Debug.Line ("idt active");

      System.Machine_Code.Asm ("int3", Volatile => True);

      Timer.Init (100);
      Debug.Line ("pic remap + pit 100hz");
      -- Debug.Line ("pit off (test)");
      Cake.Arch.PS2.Init;
      declare
         Ks2 : constant U32 := Physical.Alloc (3);
      begin
         Cake.Arch.GDT.Init (Direct_Map + Physical.To_Phys (Ks2) + 4 * Page_Size);
      end;
      CPU.WrMSR (16#C000_0100#, 0);
      CPU.WrMSR (16#C000_0101#, 0);
      CPU.WrMSR (16#C000_0102#, 0);
      CPU.WrMSR (16#C000_0103#, 0);
      Debug.Line ("gdt + tss active");
      Cake.Arch.PS2.Enable_Irq;

      IDT.Set_Syscall_Gate;
      Debug.Line ("int 0x80 gate active");
      Cake.Proc.Init;

      declare
         Img : constant Cake.Exec.Image :=
           Cake.Exec.Load (Cake.User_Blob.Data'Address, Cake.User_Blob.Size);
         P1  : Cake.U64;
         I1  : Integer;
         Ks  : Cake.U64;
      begin
         if not Img.Ok then
            CPU.Panic ("exec: unable to load cake image");
         end if;
         Debug.Line ("cake image loaded, ring3");
         P1 := Cake.Proc.Create (0, Img.Root);
         I1 := Cake.Proc.Find (P1);
         Debug.Put ("proc: pid=");
         Debug.Dec (P1);
         Debug.Put (" idx=");
         Debug.Dec (U64 (I1));
         Debug.Line ("");
         Cake.Proc.Prepare_User (I1, Img.Root, Img.Entry_Point, Img.Sp, 0, 0);
         Cake.Proc.Set_Name (I1, "init");
         Ks := Cake.Proc.Kernel_Stack_Top (I1);
         Debug.Put ("proc: kstack=");
         Debug.Hex (Ks);
         Debug.Line ("");
         if I1 < 0 or else Ks = 0 then
            CPU.Panic ("proc: unable to modify kernel stack");
         end if;
         Cake.Proc.Set_Current (I1);
         Cake.Arch.GDT.Set_Kernel_Stack (Ks);
         Cake.Exec.Enter (Img);
      end;

      loop
         CPU.Hlt;
      end loop;
   end Main;
end Cake.Boot;
