package Cake.Debug is
   procedure Init;
   procedure Put (S : String);
   procedure Line (S : String);
   procedure Hex (V : Cake.U64);
   procedure Dec (V : Cake.U64);
   procedure Con (C : Character);
   procedure Cls;
end Cake.Debug;
