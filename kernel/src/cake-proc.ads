with Cake.Arch.Exceptions;

package Cake.Proc is
   Max_Procs : constant := 64;
   subtype Proc_Name is String (1 .. 16);

   type Proc_State is (P_Free, P_Run, P_Ready, P_Block, P_Zombie);

   type PCB is record
      Pid         : Cake.U64;
      Parent      : Cake.U64;
      St          : Proc_State;
      Cr3         : Cake.U64;
      K_Stack_Top : Cake.U64;
      K_SP        : Cake.U64;
      U_Frame     : Cake.Arch.Exceptions.Frame;
      Has_Frame   : Boolean;
      Exit_Code   : Cake.U64;
      Wait_Pid    : Cake.U64;
      Wake_Tick   : Cake.U64;
      Wait_Chan   : Cake.U64;
      Woken       : Boolean;
      Name        : Proc_Name;
      Uid         : Cake.U32;
      Gid         : Cake.U32;
   end record;

   procedure Init;
   function Create (Parent : Cake.U64; Cr3 : Cake.U64) return Cake.U64;
   function Find (Pid : Cake.U64) return Integer;
   function Parent_Of (Pid : Cake.U64) return Cake.U64;
   function Current_Index return Integer;
   procedure Set_Current (Idx : Integer);
   function Current_Pid return Cake.U64;
   function Alive_Count return Cake.U64;
   procedure Finish (Pid : Cake.U64; Code : Cake.U64);
   procedure Release (Pid : Cake.U64);
   function Slot_Info (Idx : Integer;
                       Pid, Parent, Cr3 : out Cake.U64;
                       State : out Cake.U32) return Boolean;
   procedure Prepare_User (Idx : Integer;
                      Cr3, Eip, User_Sp, Argc, Argv : Cake.U64);
   function Kernel_Stack_Top (Idx : Integer) return Cake.U64;
   procedure Set_State (Idx : Integer; St : Proc_State);
   procedure Set_Wait (Idx : Integer; Wait_For : Cake.U64);
   procedure Wake_Parent (Child_Pid : Cake.U64);
   function Schedule (F : access Cake.Arch.Exceptions.Frame;
                      SP : Cake.U64) return Cake.U64;
   procedure Set_Wake_Tick (Idx : Integer; T : Cake.U64);
   procedure Sleep_Chan (Chan : Cake.U64);
   procedure Wake_Chan (Chan : Cake.U64);
   function Child_Count (Pid : Cake.U64) return Cake.U64;
   function Reap (Pid : Cake.U64) return Cake.U64;
   procedure Set_Name (Idx : Integer; Name : String);
   function Name_Of (Idx : Integer) return Proc_Name;
   procedure Set_Creds (Idx : Integer; U, G : Cake.U32);
   function Current_Uid return Cake.U32;
   function Current_Gid return Cake.U32;
end Cake.Proc;
