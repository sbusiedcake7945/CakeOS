with Cake.Arch.Exceptions;

package Cake.Syscall is
   Sys_Open    : constant := 2;
   Sys_Read    : constant := 3;
   Sys_Close   : constant := 4;
   Sys_Stat    : constant := 5;
   Sys_Exec    : constant := 7;
   Sys_Readdir : constant := 8;
   Sys_Getcwd  : constant := 9;

   procedure Handle (F  : access Cake.Arch.Exceptions.Frame;
                     SP : in out Cake.U64);
end Cake.Syscall;
