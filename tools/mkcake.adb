with Ada.Command_Line; use Ada.Command_Line;
with Ada.Streams.Stream_IO; use Ada.Streams.Stream_IO;
with Interfaces; use Interfaces;

procedure Mkcake is
   Fi, Fo : File_Type;
   S      : Stream_Access;
   N      : constant Unsigned_64 := Unsigned_64'Value (Argument (3));
   Stk    : constant Unsigned_64 :=
     (if Argument_Count > 3 then Unsigned_64'Value (Argument (4)) else 16384);
   Len    : Unsigned_64;
   B      : Unsigned_8;

   procedure W64 (V : Unsigned_64) is
      X : Unsigned_64 := V;
   begin
      for I in 1 .. 8 loop
         Unsigned_8'Write (S, Unsigned_8 (X and 16#FF#));
         X := Shift_Right (X, 8);
      end loop;
   end W64;
begin
   Open (Fi, In_File, Argument (1));
   Len := Unsigned_64 (Size (Fi));
   Create (Fo, Out_File, Argument (2));
   S := Stream (Fo);

   W64 (16#3130_4558_454B_4143#);
   W64 (N);
   W64 (Len);
   W64 (0);
   W64 (Stk);
   W64 (0);
   W64 (64);
   W64 (0);

   while not End_Of_File (Fi) loop
      Unsigned_8'Read (Stream (Fi), B);
      Unsigned_8'Write (S, B);
   end loop;

   Close (Fi);
   Close (Fo);
end Mkcake;
