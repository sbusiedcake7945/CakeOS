with System;

package Cake.Runtime is
   pragma Preelaborate;

   type Size_T is mod 2 ** 64;

   function Memcpy (D, S : System.Address; N : Size_T) return System.Address
     with Export => True, Convention => C, External_Name => "memcpy";

   function Memmove (D, S : System.Address; N : Size_T) return System.Address
     with Export => True, Convention => C, External_Name => "memmove";

   function Memset (D : System.Address; C : Integer; N : Size_T) return System.Address
     with Export => True, Convention => C, External_Name => "memset";

   function Memcmp (A, B : System.Address; N : Size_T) return Integer
     with Export => True, Convention => C, External_Name => "memcmp";

   procedure Last_Chance (Src : System.Address; Line : Integer)
     with Export => True, Convention => C,
          External_Name => "__gnat_last_chance_handler", No_Return => True;

   procedure Rc_Overflow (Src : System.Address; Line : Integer)
     with Export => True, Convention => C,
          External_Name => "__gnat_rcheck_CE_Overflow_Check", No_Return => True;

   procedure Rc_Range (Src : System.Address; Line : Integer)
     with Export => True, Convention => C,
          External_Name => "__gnat_rcheck_CE_Range_Check", No_Return => True;

   procedure Rc_Index (Src : System.Address; Line : Integer)
     with Export => True, Convention => C,
          External_Name => "__gnat_rcheck_CE_Index_Check", No_Return => True;

   procedure Rc_Access (Src : System.Address; Line : Integer)
     with Export => True, Convention => C,
          External_Name => "__gnat_rcheck_CE_Access_Check", No_Return => True;

   procedure Rc_Length (Src : System.Address; Line : Integer)
     with Export => True, Convention => C,
          External_Name => "__gnat_rcheck_CE_Length_Check", No_Return => True;

   procedure Rc_Divide (Src : System.Address; Line : Integer)
     with Export => True, Convention => C,
          External_Name => "__gnat_rcheck_CE_Divide_Check", No_Return => True;

   procedure Rc_Invalid (Src : System.Address; Line : Integer)
     with Export => True, Convention => C,
          External_Name => "__gnat_rcheck_CE_Invalid_Data", No_Return => True;

   procedure Rc_Explicit (Src : System.Address; Line : Integer)
     with Export => True, Convention => C,
          External_Name => "__gnat_rcheck_CE_Explicit_Raise", No_Return => True;

   procedure Rc_Discriminant (Src : System.Address; Line : Integer)
     with Export => True, Convention => C,
          External_Name => "__gnat_rcheck_CE_Discriminant_Check", No_Return => True;

   procedure Rc_Pe_Explicit (Src : System.Address; Line : Integer)
     with Export => True, Convention => C,
          External_Name => "__gnat_rcheck_PE_Explicit_Raise", No_Return => True;

   procedure Rc_Se_Explicit (Src : System.Address; Line : Integer)
     with Export => True, Convention => C,
          External_Name => "__gnat_rcheck_SE_Explicit_Raise", No_Return => True;
          
   procedure Rc_Divide_By_Zero (Src : System.Address; Line : Integer)
     with Export => True, Convention => C,
          External_Name => "__gnat_rcheck_CE_Divide_By_Zero", No_Return => True;
end Cake.Runtime;
