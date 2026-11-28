with Ada.Command_Line; use Ada.Command_Line;
with Ada.Text_IO; use Ada.Text_IO;
with Ada.Streams.Stream_IO;
with Interfaces; use Interfaces;

procedure Bin2ada is
   package SIO renames Ada.Streams.Stream_IO;

   Fi : SIO.File_Type;
   Fo : File_Type;
   B  : Unsigned_8;
   I  : Natural := 0;
   N  : Natural := 0;
   Pkg : constant String :=
     (if Argument_Count > 2 then Argument (3) else "Cake.User_Blob");

   function Hex (V : Unsigned_8) return String is
      D : constant String := "0123456789ABCDEF";
   begin
      return "16#" & D (Natural (V / 16) + 1) & D (Natural (V mod 16) + 1) & "#";
   end Hex;
begin
   SIO.Open (Fi, SIO.In_File, Argument (1));
   Create (Fo, Out_File, Argument (2));
   Put_Line (Fo, "package " & Pkg & " is");
   Put_Line (Fo, "   Data : constant Cake.Bytes := (");
   while not SIO.End_Of_File (Fi) loop
      Unsigned_8'Read (SIO.Stream (Fi), B);
      if I mod 12 = 0 then
         Put (Fo, "     ");
      end if;
      Put (Fo, Hex (B));
      N := N + 1;
      I := I + 1;
      if not SIO.End_Of_File (Fi) then
         Put (Fo, ",");
         if I mod 12 = 0 then
            New_Line (Fo);
         end if;
      end if;
   end loop;
   New_Line (Fo);
   Put_Line (Fo, "   );");
   Put_Line (Fo, "   Size : constant Cake.U64 := " & Natural'Image (N) & ";");
   Put_Line (Fo, "end " & Pkg & ";");
   SIO.Close (Fi);
   Close (Fo);
end Bin2ada;
