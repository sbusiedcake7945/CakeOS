with Ada.Command_Line; use Ada.Command_Line;
with Ada.Directories; use Ada.Directories;
with Ada.Text_IO; use Ada.Text_IO;
with Ada.Streams.Stream_IO;
with Interfaces; use Interfaces;

procedure Mkinitrd is
   package SIO renames Ada.Streams.Stream_IO;

   Max_Files : constant := 64;
   Name_Len  : constant := 56;
   Entry_Len : constant := 72;
   Hdr_Len   : constant := 16;

   type Ent is record
      Name : String (1 .. Name_Len) := (others => ASCII.NUL);
      Size : Unsigned_64 := 0;
      Off  : Unsigned_64 := 0;
   end record;

   Files : array (1 .. Max_Files) of Ent;
   Count : Natural := 0;

   Fo : SIO.File_Type;
   S  : SIO.Stream_Access;

   procedure W8 (V : Unsigned_8) is
   begin
      Unsigned_8'Write (S, V);
   end W8;

   procedure W32 (V : Unsigned_32) is
      X : Unsigned_32 := V;
   begin
      for I in 1 .. 4 loop
         W8 (Unsigned_8 (X and 16#FF#));
         X := Shift_Right (X, 8);
      end loop;
   end W32;

   procedure W64 (V : Unsigned_64) is
      X : Unsigned_64 := V;
   begin
      for I in 1 .. 8 loop
         W8 (Unsigned_8 (X and 16#FF#));
         X := Shift_Right (X, 8);
      end loop;
   end W64;

   procedure Wname (Str : String) is
   begin
      for I in 1 .. Name_Len loop
         if I <= Str'Length then
            W8 (Character'Pos (Str (Str'First + I - 1)));
         else
            W8 (0);
         end if;
      end loop;
   end Wname;

   function File_Size (Path : String) return Unsigned_64 is
      Fi : SIO.File_Type;
      B  : Unsigned_8;
      N  : Unsigned_64 := 0;
   begin
      SIO.Open (Fi, SIO.In_File, Path);
      while not SIO.End_Of_File (Fi) loop
         Unsigned_8'Read (SIO.Stream (Fi), B);
         N := N + 1;
      end loop;
      SIO.Close (Fi);
      return N;
   end File_Size;

   Running : Unsigned_64;
begin
   if Argument_Count < 2 then
      Put_Line ("mkinitrd <out.cxfs> <dosya...>");
      return;
   end if;

   for I in 2 .. Argument_Count loop
      Count := Count + 1;
      declare
         Nm : constant String := Base_Name (Argument (I));
      begin
         Files (Count).Name (1 .. Natural'Min (Nm'Length, Name_Len)) :=
           Nm (Nm'First .. Nm'First + Natural'Min (Nm'Length, Name_Len) - 1);
      end;
      Files (Count).Size := File_Size (Argument (I));
   end loop;

   Running := Unsigned_64 (Hdr_Len + Count * Entry_Len);
   for I in 1 .. Count loop
      Files (I).Off := Running;
      Running := Running + Files (I).Size;
   end loop;

   SIO.Create (Fo, SIO.Out_File, Argument (1));
   S := SIO.Stream (Fo);

   W8 (16#43#);
   W8 (16#41#);
   W8 (16#4B#);
   W8 (16#45#);
   W8 (16#46#);
   W8 (16#53#);
   W8 (16#30#);
   W8 (16#31#);
   W32 (Unsigned_32 (Count));
   W32 (0);

   for I in 1 .. Count loop
      Wname (Files (I).Name);
      W64 (Files (I).Off);
      W64 (Files (I).Size);
   end loop;

   for I in 2 .. Argument_Count loop
      declare
         Fi : SIO.File_Type;
         B  : Unsigned_8;
      begin
         SIO.Open (Fi, SIO.In_File, Argument (I));
         while not SIO.End_Of_File (Fi) loop
            Unsigned_8'Read (SIO.Stream (Fi), B);
            W8 (B);
         end loop;
         SIO.Close (Fi);
      end;
   end loop;

   SIO.Close (Fo);
   Put_Line ("mkinitrd:" & Natural'Image (Count) & " dosya," &
             Unsigned_64'Image (Running) & " bayt");
end Mkinitrd;
