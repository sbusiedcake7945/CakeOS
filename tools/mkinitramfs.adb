with Ada.Command_Line; use Ada.Command_Line;
with Ada.Directories; use Ada.Directories;
with Ada.Text_IO; use Ada.Text_IO;
with Ada.Streams.Stream_IO;
with Interfaces; use Interfaces;

procedure Mkinitramfs is
   package SIO renames Ada.Streams.Stream_IO;

   Max_Files : constant := 512;
   Name_Len  : constant := 56;
   Path_Len  : constant := 512;
   Entry_Len : constant := 72;
   Hdr_Len   : constant := 16;

   type Ent is record
      Virt   : String (1 .. Path_Len);
      Vlen   : Natural;
      Host   : String (1 .. Path_Len);
      Hlen   : Natural;
      Size   : Unsigned_64;
      Off    : Unsigned_64;
      Is_Dir : Boolean;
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

   procedure Wname (Str : String; L : Natural) is
   begin
      for I in 1 .. Name_Len loop
         if I <= L then
            W8 (Character'Pos (Str (I)));
         else
            W8 (0);
         end if;
      end loop;
   end Wname;

   procedure Copy_Str (Dst : out String; Dl : out Natural; Src : String) is
   begin
      Dl := Natural'Min (Src'Length, Dst'Length);
      for I in 1 .. Dl loop
         Dst (I) := Src (Src'First + I - 1);
      end loop;
   end Copy_Str;

   function File_Size (Path : String) return Unsigned_64 is
      Fi : SIO.File_Type;
      N  : Unsigned_64;
   begin
      SIO.Open (Fi, SIO.In_File, Path);
      N := Unsigned_64 (SIO.Size (Fi));
      SIO.Close (Fi);
      return N;
   end File_Size;

   function Excluded (Virt : String; Vl : Natural) return Boolean is
   begin
      if Vl >= 5 and then Virt (1 .. 5) = "/home" then
         return True;
      end if;
      return False;
   end Excluded;

   procedure Add_Entry (Virt : String; Vl : Natural; Host : String; Hl : Natural; Size : Unsigned_64; Is_Dir : Boolean) is
   begin
      if Count >= Max_Files then
         raise Program_Error with "mkinitramfs: too many entries";
      end if;
      Count := Count + 1;
      if Vl > 0 then
         Copy_Str (Files (Count).Virt, Files (Count).Vlen, Virt (1 .. Vl));
      else
         Files (Count).Vlen := 0;
      end if;
      if Hl > 0 then
         Copy_Str (Files (Count).Host, Files (Count).Hlen, Host (1 .. Hl));
      else
         Files (Count).Hlen := 0;
      end if;
      Files (Count).Size := Size;
      Files (Count).Is_Dir := Is_Dir;
   end Add_Entry;

   procedure Scan (Dir : String; Dl : Natural; Prefix : String; Pl : Natural) is
      Search : Search_Type;
      Item   : Directory_Entry_Type;
      Full   : String (1 .. Path_Len);
      Fl     : Natural;
      Base   : String (1 .. Path_Len);
      Bl     : Natural;
      Virt   : String (1 .. Path_Len);
      Vl     : Natural;
      VirtD  : String (1 .. Path_Len);
      VlD    : Natural;
      Skip   : Boolean;
   begin
      Start_Search (Search, Dir (1 .. Dl), "");
      while More_Entries (Search) loop
         Get_Next_Entry (Search, Item);
         Copy_Str (Full, Fl, Full_Name (Item));
         Copy_Str (Base, Bl, Simple_Name (Item));

         Skip := False;
         if Bl = 1 and then Base (1) = '.' then
            Skip := True;
         end if;
         if Bl = 2 and then Base (1) = '.' and then Base (2) = '.' then
            Skip := True;
         end if;

         if not Skip then
            Vl := 0;
            for I in 1 .. Pl loop
               Vl := Vl + 1;
               Virt (Vl) := Prefix (I);
            end loop;
            Vl := Vl + 1;
            Virt (Vl) := '/';
            for I in 1 .. Bl loop
               Vl := Vl + 1;
               Virt (Vl) := Base (I);
            end loop;

            if Excluded (Virt, Vl) then
               null;
            elsif Kind (Item) = Directory then
               VlD := Vl + 1;
               if VlD <= Path_Len then
                  for I in 1 .. Vl loop
                     VirtD (I) := Virt (I);
                  end loop;
                  VirtD (VlD) := '/';
                  Add_Entry (VirtD, VlD, Full, Fl, 0, True);
                  Scan (Full, Fl, Virt, Vl);
               end if;
            elsif Kind (Item) = Ordinary_File then
               Add_Entry (Virt, Vl, Full, Fl, File_Size (Full (1 .. Fl)), False);
            end if;
         end if;
      end loop;
      End_Search (Search);
   end Scan;
   
   Running : Unsigned_64;
   Root    : String (1 .. Path_Len);
   Rl      : Natural;
begin
   if Argument_Count < 2 then
      Put_Line ("mkinitramfs <out.cxfs> <source_dir>");
      return;
   end if;

   Add_Entry ("/", 1, "", 0, 0, True);
   Copy_Str (Root, Rl, Argument (2));
   Scan (Root, Rl, "", 0);

   Running := Unsigned_64 (Hdr_Len + Count * Entry_Len);
   for I in 1 .. Count loop
      if Files (I).Is_Dir then
         Files (I).Off := Unsigned_64 (Hdr_Len + (I - 1) * Entry_Len);
      else
         Files (I).Off := Running;
         Running := Running + Files (I).Size;
      end if;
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
      Wname (Files (I).Virt, Files (I).Vlen);
      W64 (Files (I).Off);
      W64 (Files (I).Size);
   end loop;

   for I in 1 .. Count loop
      if not Files (I).Is_Dir and then Files (I).Size > 0 then
         declare
            Fi : SIO.File_Type;
            B  : Unsigned_8;
         begin
            SIO.Open (Fi, SIO.In_File, Files (I).Host (1 .. Files (I).Hlen));
            while not SIO.End_Of_File (Fi) loop
               Unsigned_8'Read (SIO.Stream (Fi), B);
               W8 (B);
            end loop;
            SIO.Close (Fi);
         end;
      end if;
   end loop;

   SIO.Close (Fo);
   Put_Line ("mkinitramfs:" & Natural'Image (Count) & " girdi," &
             Unsigned_64'Image (Running) & " bayt");
end Mkinitramfs;
