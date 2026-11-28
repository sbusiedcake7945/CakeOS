with System;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;
with Cake.Arch.CPU;

package body Cake.MM.Physical is
   use Cake;

   package CPU renames Cake.Arch.CPU;

   function To_Addr is new Ada.Unchecked_Conversion (U64, System.Address);
   function To_U64 is new Ada.Unchecked_Conversion (System.Address, U64);

   Free_Head  : array (0 .. Max_Order) of U32 := (others => No_Frame);
   Total_Free : U64 := 0;
   Top_Frame  : U32 := 0;

   type Meta_Array is array (U32 range 0 .. Max_Frames - 1) of U8;
   type Meta_Access is access all Meta_Array;
   for Meta_Access'Storage_Size use 0;
   function As_Meta is new Ada.Unchecked_Conversion (System.Address, Meta_Access);
   Meta : Meta_Access := null;

   type Node is record
      Next : U32;
      Prev : U32;
   end record with Pack, Size => 64;

   type Node_Access is access all Node;
   for Node_Access'Storage_Size use 0;
   function As_Node is new Ada.Unchecked_Conversion (System.Address, Node_Access);

   Free_Mark : constant U8 := 16#80#;

   function To_Phys (F : U32) return U64 is
     (U64 (F) * Page_Size);

   function To_Virt (F : U32) return System.Address is
     (To_Addr (Direct_Map + To_Phys (F)));

   function Frame_Of (Phys : U64) return U32 is
     (U32 (Phys / Page_Size));

   function Order_Of (F : U32) return Natural is
     (Natural (Meta (F) and 16#1F#));

   function N (F : U32) return Node_Access is
     (As_Node (To_Virt (F)));

   procedure Push (F : U32; O : Natural) is
      H : constant U32 := Free_Head (O);
   begin
      N (F).Next := H;
      N (F).Prev := No_Frame;
      if H /= No_Frame then
         N (H).Prev := F;
      end if;
      Free_Head (O) := F;
      Meta (F) := Free_Mark or U8 (O);
   end Push;

   procedure Pull (F : U32; O : Natural) is
      P : constant U32 := N (F).Prev;
      Q : constant U32 := N (F).Next;
   begin
      if P = No_Frame then
         Free_Head (O) := Q;
      else
         N (P).Next := Q;
      end if;
      if Q /= No_Frame then
         N (Q).Prev := P;
      end if;
      Meta (F) := 0;
   end Pull;

   procedure Init (Meta_Base : U64; Highest_Frame : U32) is
   begin
      Meta := As_Meta (To_Addr (Meta_Base));
      Top_Frame := Highest_Frame;
      Total_Bytes := (U64 (Highest_Frame) + 1) * Page_Size;
      for I in U32 range 0 .. Highest_Frame loop
         Meta (I) := 0;
      end loop;
      Free_Head := (others => No_Frame);
      Total_Free := 0;
   end Init;

   procedure Free (F : U32; Order : Natural) is
      B     : U32 := F;
      O     : Natural := Order;
      Buddy : U32;
   begin
      if F = No_Frame or else F > Top_Frame then
         CPU.Panic ("buddy: gecersiz serbest birakma");
      end if;
      while O < Max_Order loop
         Buddy := B xor U32 (Shift_Left (U64 (1), O));
         exit when Buddy > Top_Frame;
         exit when Meta (Buddy) /= (Free_Mark or U8 (O));
         Pull (Buddy, O);
         B := U32'Min (B, Buddy);
         O := O + 1;
      end loop;
      Push (B, O);
      Total_Free := Total_Free + Shift_Left (U64 (1), Order);
   end Free;

   procedure Offer (First : U32; Count : U32) is
      I : U32;
   begin
      for K in U32 range 0 .. Count - 1 loop
         I := First + K;
         exit when I > Top_Frame;
         Free (I, 0);
      end loop;
   end Offer;

   function Alloc (Order : Natural) return U32 is
      O    : Natural := Order;
      F    : U32;
      Half : U32;
   begin
      if Order > Max_Order then
         return No_Frame;
      end if;
      while O <= Max_Order and then Free_Head (O) = No_Frame loop
         O := O + 1;
      end loop;
      if O > Max_Order then
         return No_Frame;
      end if;
      F := Free_Head (O);
      Pull (F, O);
      while O > Order loop
         O := O - 1;
         Half := F + U32 (Shift_Left (U64 (1), O));
         Push (Half, O);
      end loop;
      Meta (F) := U8 (Order);
      Total_Free := Total_Free - Shift_Left (U64 (1), Order);
      return F;
   end Alloc;

   function Alloc_One return U32 is
     (Alloc (0));

   procedure Free_One (F : U32) is
   begin
      Free (F, 0);
   end Free_One;

   function Available return U64 is
     (Total_Free);
end Cake.MM.Physical;
