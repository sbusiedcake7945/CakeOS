with System;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;
with Cake.MM.Physical;
with Cake.Arch.MMU;
with Cake.Arch.GDT;
with Cake.Arch.CPU;
with Cake.Debug;

package body Cake.Proc is
   package Physical renames Cake.MM.Physical;
   package MMU renames Cake.Arch.MMU;
   package GDT renames Cake.Arch.GDT;
   package Debug renames Cake.Debug;
   package CPU renames Cake.Arch.CPU;

   Stack_Order : constant := 2;

   type Frame_A is access all Cake.Arch.Exceptions.Frame;
   for Frame_A'Storage_Size use 0;
   function As_Frame is new Ada.Unchecked_Conversion (System.Address, Frame_A);
   function To_Addr is new Ada.Unchecked_Conversion (Cake.U64, System.Address);
   function To_U64 is new Ada.Unchecked_Conversion (System.Address, Cake.U64);

   procedure Idle_Loop is
   begin
      loop
         Cake.Arch.CPU.Hlt;
      end loop;
   end Idle_Loop;

   Table    : array (0 .. Max_Procs - 1) of PCB;
   Stacks   : array (0 .. Max_Procs - 1) of Cake.U64;
   Cur      : Integer := -1;
   Next_Pid : Cake.U64 := 1;
   Started  : Boolean := False;
   Fg_Job : Cake.U64 := 0;
   
   procedure Clear (I : Integer) is
   begin
      Table (I).Pid := 0;
      Table (I).Parent := 0;
      Table (I).St := P_Free;
      Table (I).Cr3 := 0;
      Table (I).K_Stack_Top := 0;
      Table (I).K_SP := 0;
      Table (I).Has_Frame := False;
      Table (I).Exit_Code := 0;
      Table (I).Wait_Pid := 0;
      Table (I).Wake_Tick := 0;
      Table (I).Wait_Chan := 0;
      Table (I).Woken := False;
      Table (I).Sig_Pending := 0;
      Table (I).Sig_Blocked := 0;
      Table (I).Fg_Pid := 0;
      Table (I).Name := (others => ' ');
      Table (I).Uid := 0;
      Table (I).Gid := 0;
   end Clear;

   procedure Init is
      F   : Cake.U32;
      Top : Cake.U64;
      Fr  : Cake.Arch.Exceptions.Frame;
      L   : constant Integer := Max_Procs - 1;
   begin
      for I in 0 .. Max_Procs - 1 loop
         Clear (I);
         Stacks (I) := 0;
      end loop;
      Cur := -1;
      Fg_Job := 0;
      Next_Pid := 1;
      F := Physical.Alloc (Stack_Order);
      if F /= Physical.No_Frame then
         Top := Direct_Map + Physical.To_Phys (F)
                + Shift_Left (Cake.U64 (1), Stack_Order) * Page_Size;
         Stacks (L) := Top;
         Fr := (Rax => 0, Rcx => 0, Rdx => 0, Rbx => 0, Rbp => 0,
                Rsi => 0, Rdi => 0,
                R8 => 0, R9 => 0, R10 => 0, R11 => 0,
                R12 => 0, R13 => 0, R14 => 0, R15 => 0,
                Vector => 0, Err => 0,
                Rip => To_U64 (Idle_Loop'Address),
                Cs => 16#08#, Rflags => 16#202#,
                Rsp => Top, Ss => 16#10#);
         As_Frame (To_Addr (Top - 176)).all := Fr;
         Table (L).Pid := 0;
         Table (L).Parent := 0;
         Table (L).Cr3 := MMU.Kernel_Root_Phys;
         Table (L).K_Stack_Top := Top;
         Table (L).K_SP := Top - 176;
         Table (L).Has_Frame := True;
         Table (L).St := P_Ready;
         Table (L).Name (1 .. 4) := "idle";
      end if;
      Started := True;
   end Init;

   function Create (Parent : Cake.U64; Cr3 : Cake.U64) return Cake.U64 is
   begin
      for I in 0 .. Max_Procs - 2 loop
         if Table (I).St = P_Free then
            Clear (I);
            Table (I).Pid := Next_Pid;
            Table (I).Parent := Parent;
            Table (I).St := P_Block;
            Table (I).Cr3 := Cr3;
            Next_Pid := Next_Pid + 1;
            return Table (I).Pid;
         end if;
      end loop;
      return 0;
   end Create;

   function Find (Pid : Cake.U64) return Integer is
   begin
      for I in 0 .. Max_Procs - 1 loop
         if Table (I).St /= P_Free and then Table (I).Pid = Pid then
            return I;
         end if;
      end loop;
      return -1;
   end Find;

   function Parent_Of (Pid : Cake.U64) return Cake.U64 is
      I : constant Integer := Find (Pid);
   begin
      if I >= 0 then
         return Table (I).Parent;
      end if;
      return 0;
   end Parent_Of;

   function Current_Index return Integer is (Cur);

   procedure Set_Current (Idx : Integer) is
   begin
      if Cur >= 0 and then Cur < Max_Procs
        and then Table (Cur).St = P_Run
      then
         Table (Cur).St := P_Ready;
      end if;
      Cur := Idx;
      if Idx >= 0 and then Idx < Max_Procs then
         Table (Idx).St := P_Run;
      end if;
   end Set_Current;

   function Current_Pid return Cake.U64 is
   begin
      if Cur >= 0 and then Cur < Max_Procs then
         return Table (Cur).Pid;
      end if;
      return 0;
   end Current_Pid;

   function Alive_Count return Cake.U64 is
      N : Cake.U64 := 0;
   begin
      for I in 0 .. Max_Procs - 1 loop
         if Table (I).St /= P_Free then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Alive_Count;

   procedure Finish (Pid : Cake.U64; Code : Cake.U64) is
      I : constant Integer := Find (Pid);
   begin
      if Fg_Job = Pid then
         Fg_Job := 0;
      end if;
      if I >= 0 then
         Table (I).St := P_Zombie;
         Table (I).Exit_Code := Code;
      end if;
   end Finish;

   procedure Release (Pid : Cake.U64) is
      I : constant Integer := Find (Pid);
   begin
      if I >= 0 then
         Clear (I);
      end if;
   end Release;
   function Slot_Info (Idx : Integer;
                       Pid, Parent, Cr3 : out Cake.U64;
                       State : out Cake.U32) return Boolean
   is
   begin
      Pid := 0;
      Parent := 0;
      Cr3 := 0;
      State := 0;
      if Idx < 0 or else Idx >= Max_Procs then
         return False;
      end if;
      if Table (Idx).St = P_Free then
         return False;
      end if;
      Pid := Table (Idx).Pid;
      Parent := Table (Idx).Parent;
      Cr3 := Table (Idx).Cr3;
      State := Cake.U32 (Proc_State'Pos (Table (Idx).St));
      return True;
   end Slot_Info;
   
   procedure Prepare_User (Idx : Integer;
                           Cr3, Eip, User_Sp, Argc, Argv : Cake.U64)
   is
      F   : Cake.U32;
      Top : Cake.U64;
      Fr  : Cake.Arch.Exceptions.Frame;
   begin
      if Idx < 0 or else Idx >= Max_Procs then
         return;
      end if;
      if Stacks (Idx) = 0 then
         F := Physical.Alloc (Stack_Order);
         if F = Physical.No_Frame then
            return;
         end if;
         Stacks (Idx) := Direct_Map + Physical.To_Phys (F)
                         + Shift_Left (Cake.U64 (1), Stack_Order) * Page_Size;
      end if;
      Top := Stacks (Idx);
      Table (Idx).K_Stack_Top := Top;
      Table (Idx).Cr3 := Cr3;
      Fr := (Rax => 0, Rcx => 0, Rdx => 0, Rbx => 0, Rbp => 0,
             Rsi => Argv, Rdi => Argc,
             R8 => 0, R9 => 0, R10 => 0, R11 => 0,
             R12 => 0, R13 => 0, R14 => 0, R15 => 0,
             Vector => 0, Err => 0,
             Rip => Eip, Cs => 16#1B#, Rflags => 16#202#,
             Rsp => User_Sp, Ss => 16#23#);
      As_Frame (To_Addr (Top - 176)).all := Fr;
      Table (Idx).K_SP := Top - 176;
      Table (Idx).St := P_Ready;
      Table (Idx).Has_Frame := True;
      Table (Idx).St := P_Ready;
   end Prepare_User;

   function Kernel_Stack_Top (Idx : Integer) return Cake.U64 is
   begin
      if Idx < 0 or else Idx >= Max_Procs then
         return 0;
      end if;
      return Table (Idx).K_Stack_Top;
   end Kernel_Stack_Top;

   procedure Set_State (Idx : Integer; St : Proc_State) is
   begin
      if Idx in 0 .. Max_Procs - 1 then
         Table (Idx).St := St;
      end if;
   end Set_State;

   procedure Set_Wait (Idx : Integer; Wait_For : Cake.U64) is
   begin
      if Idx in 0 .. Max_Procs - 1 then
         Table (Idx).Wait_Pid := Wait_For;
      end if;
   end Set_Wait;

   procedure Wake_Parent (Child_Pid : Cake.U64) is
      P : constant Cake.U64 := Parent_Of (Child_Pid);
      I : constant Integer := Find (P);
   begin
      if I >= 0 and then (Table (I).Wait_Pid = Child_Pid
                          or else Table (I).Wait_Pid = Cake.U64'Last)
      then
         Table (I).Wait_Pid := 0;
         Table (I).St := P_Ready;
         Table (I).Fg_Pid := 0;
      end if;
   end Wake_Parent;

   function Schedule (F : access Cake.Arch.Exceptions.Frame;
                      SP : Cake.U64) return Cake.U64
   is
      C   : constant Integer := Cur;
      N   : Integer;
      Idx : Integer;
   begin
      if not Started then
         return SP;
      end if;

      Deliver (C);

      for I in 0 .. Max_Procs - 1 loop
         if Table (I).St = P_Block and then
            (Table (I).Sig_Pending and Sig_Fatal) /= 0
         then
            Deliver (I);
         elsif Table (I).St = P_Block and then Table (I).Wake_Tick /= 0
           and then Cake.Arch.Exceptions.Ticks >= Table (I).Wake_Tick
         then
            Table (I).Wake_Tick := 0;
            Table (I).St := P_Ready;
         end if;
      end loop;

      if C >= 0 and then C < Max_Procs then
         Table (C).U_Frame := F.all;
         Table (C).Has_Frame := True;
         Table (C).K_SP := SP;
         if Table (C).St = P_Run then
            Table (C).St := P_Ready;
         elsif Table (C).St = P_Zombie then
            Clear (C);
         end if;
      end if;

      N := -1;
      for K in 1 .. Max_Procs loop
         Idx := (C + K) mod Max_Procs;
         if Idx /= Max_Procs - 1
           and then Table (Idx).St = P_Ready
         then
            N := Idx;
            exit;
         end if;
      end loop;

      if N < 0 then
         if C >= 0 and then C < Max_Procs - 1
           and then Table (C).St = P_Ready
         then
            N := C;
         elsif Table (Max_Procs - 1).St = P_Ready then
            N := Max_Procs - 1;
         else
            return SP;
         end if;
         Deliver (C);
      end if;

      Table (N).St := P_Run;
      Cur := N;
      MMU.Activate (Table (N).Cr3);
      GDT.Set_Kernel_Stack (Table (N).K_Stack_Top);
      if Table (N).K_SP /= 0 then
         return Table (N).K_SP;
      end if;
      return SP;
   end Schedule;
   procedure Set_Wake_Tick (Idx : Integer; T : Cake.U64) is
   begin
      if Idx in 0 .. Max_Procs - 1 then
         Table (Idx).Wake_Tick := T;
      end if;
   end Set_Wake_Tick;

   function Child_Count (Pid : Cake.U64) return Cake.U64 is
      N : Cake.U64 := 0;
   begin
      if Pid = 0 then
         return 0;
      end if;
      for I in 0 .. Max_Procs - 1 loop
         if Table (I).St /= P_Free and then Table (I).Parent = Pid then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Child_Count;
   function Reap (Pid : Cake.U64) return Cake.U64 is
      N : Cake.U64 := 0;
   begin
      if Pid = 0 then
         return 0;
      end if;
      for I in 0 .. Max_Procs - 2 loop
         if Table (I).St = P_Zombie and then Table (I).Parent = Pid then
            Clear (I);
         end if;
      end loop;
      for I in 0 .. Max_Procs - 2 loop
         if Table (I).St /= P_Free and then Table (I).Parent = Pid then
            N := N + 1;
         end if;
      end loop;
      return N;
   end Reap;
   procedure Set_Name (Idx : Integer; Name : String) is
      N : Natural := 0;
   begin
      if Idx < 0 or else Idx >= Max_Procs then
         return;
      end if;
      Table (Idx).Name := (others => ' ');
      for J in Name'Range loop
         exit when N >= 16;
         N := N + 1;
         Table (Idx).Name (N) := Name (J);
      end loop;
   end Set_Name;

   function Name_Of (Idx : Integer) return Proc_Name is
   begin
      if Idx in 0 .. Max_Procs - 1 then
         return Table (Idx).Name;
      end if;
      return (others => ' ');
   end Name_Of;
   
   procedure Set_Creds (Idx : Integer; U, G : Cake.U32) is
   begin
      if Idx in 0 .. Max_Procs - 1 then
         Table (Idx).Uid := U;
         Table (Idx).Gid := G;
      end if;
   end Set_Creds;

   function Current_Uid return Cake.U32 is
   begin
      if Cur in 0 .. Max_Procs - 1 then
         return Table (Cur).Uid;
      end if;
      return 0;
   end Current_Uid;

   function Current_Gid return Cake.U32 is
   begin
      if Cur in 0 .. Max_Procs - 1 then
         return Table (Cur).Gid;
      end if;
      return 0;
   end Current_Gid;
   procedure Sleep_Chan (Chan : Cake.U64) is
      C : constant Integer := Cur;
   begin
      if C < 0 or else C >= Max_Procs then
         return;
      end if;
      Table (C).Wait_Chan := Chan;
      Table (C).Woken := False;
      Table (C).St := P_Block;
      CPU.Sti;
      while not Table (C).Woken loop
         CPU.Hlt;
      end loop;
      Table (C).Wait_Chan := 0;
   end Sleep_Chan;

   procedure Wake_Chan (Chan : Cake.U64) is
   begin
      for I in 0 .. Max_Procs - 1 loop
         if Table (I).St = P_Block and then Table (I).Wait_Chan = Chan then
            Table (I).Woken := True;
            Table (I).St := P_Ready;
         end if;
      end loop;
   end Wake_Chan;

   procedure Send_Sig (Pid : Cake.U64; Sig : Cake.U32) is
      Idx : constant Integer := Find (Pid);
   begin
      if Idx < 0 then
         return;
      end if;
      Table (Idx).Sig_Pending :=
        Table (Idx).Sig_Pending or Shift_Left (Cake.U32 (1), Natural (Sig));
   end Send_Sig;

   procedure Set_Fg (Idx : Integer; Pid : Cake.U64) is
   begin
      if Idx >= 0 and then Idx < Max_Procs then
         Table (Idx).Fg_Pid := Pid;
      end if;
   end Set_Fg;

   function Fg_Pid_Of (Idx : Integer) return Cake.U64 is
   begin
      if Idx < 0 or else Idx >= Max_Procs then
         return 0;
      end if;
      return Table (Idx).Fg_Pid;
   end Fg_Pid_Of;

   procedure Deliver (Idx : Integer) is
      A : Cake.U32;
   begin
      if Idx < 0 or else Idx >= Max_Procs then
         return;
      end if;
      A := Table (Idx).Sig_Pending and not Table (Idx).Sig_Blocked;
      if (A and Sig_Fatal) /= 0 then
         Table (Idx).Sig_Pending := 0;
         Finish (Table (Idx).Pid, 130);
         Wake_Parent (Table (Idx).Pid);
      end if;
   end Deliver;
   procedure Set_Fg_Job (Pid : Cake.U64) is
   begin
      Fg_Job := Pid;
   end Set_Fg_Job;

   function Fg_Job_Pid return Cake.U64 is (Fg_Job);
end Cake.Proc;
