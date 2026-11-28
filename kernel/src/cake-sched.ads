with System;

package Cake.Sched is
   type Tid is range 0 .. 1024;
   No_Tid : constant Tid := 1024;

   subtype Valid_Tid is Tid range 0 .. 1023;

   type State is (Free, Ready, Running);

   type TCB is record
      SP      : Cake.U64;
      Stack   : Cake.U64;
      St      : State;
      Prio    : Cake.U8;
      Quantum : Cake.U8;
      Next    : Tid;
   end record;

   type Pool_Array is array (Valid_Tid) of TCB;
   type Pool_Access is access all Pool_Array;
   for Pool_Access'Storage_Size use 0;

   procedure Init;
   function  Spawn (Entry_Point : System.Address; Prio : Cake.U8) return Tid;
   procedure Yield;
   function  On_Interrupt (Current_SP : Cake.U64) return Cake.U64;
   function  Current return Tid;
end Cake.Sched;
