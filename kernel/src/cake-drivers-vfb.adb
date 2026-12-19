with System;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;

package body Cake.Drivers.Vfb is

   type U32_A is access all Cake.U32;
   for U32_A'Storage_Size use 0;
   function As_U32 is new Ada.Unchecked_Conversion (System.Address, U32_A);
   function To_Addr is new Ada.Unchecked_Conversion (Cake.U64, System.Address);
   function To_U64 is new Ada.Unchecked_Conversion (System.Address, Cake.U64);
   type U8_A is access all Cake.U8;
   for U8_A'Storage_Size use 0;
   function As_Byte is new Ada.Unchecked_Conversion (System.Address, U8_A);

   Ok      : Boolean := False;
   Bpp_V   : Cake.U8 := 32;
   Base    : Cake.U64 := 0;
   Pitch_V : Cake.U64 := 0;
   W_V     : Cake.U64 := 0;
   H_V     : Cake.U64 := 0;
   Cx      : Cake.U64 := 0;
   Cy      : Cake.U64 := 0;
   Cols    : Cake.U64 := 0;
   Rows    : Cake.U64 := 0;
   Esc_St  : Natural := 0;
   Esc_P   : Natural := 0;

   FG : Cake.U32 := 16#00CC_CCCC#;
   BG : Cake.U32 := 16#0000_0000#;
   Blink_On  : Boolean := True;
   Blink_Cnt : Natural := 0;
   FG_Def : constant Cake.U32 := 16#00CC_CCCC#;
   BG_Def : constant Cake.U32 := 16#0000_0000#;
   Scale  : constant Cake.U64 := 2;
   Cell_W : constant Cake.U64 := 8 * Scale;
   Cell_H : constant Cake.U64 := 8 * Scale;

   type Glyph is array (0 .. 7) of Cake.U8;
   Font : constant array (32 .. 126) of Glyph :=
     ((0,0,0,0,0,0,0,0),
      (16#18#,16#3C#,16#3C#,16#18#,16#18#,0,16#18#,0),
      (16#36#,16#36#,0,0,0,0,0,0),
      (16#36#,16#36#,16#7F#,16#36#,16#7F#,16#36#,16#36#,0),
      (16#0C#,16#3E#,3,16#1E#,16#30#,16#1F#,16#0C#,0),
      (0,16#63#,16#33#,16#18#,16#0C#,16#66#,16#63#,0),
      (16#1C#,16#36#,16#1C#,16#6E#,16#3B#,16#33#,16#6E#,0),
      (6,6,3,0,0,0,0,0),
      (16#18#,16#0C#,6,6,6,16#0C#,16#18#,0),
      (6,16#0C#,16#18#,16#18#,16#18#,16#0C#,6,0),
      (0,16#66#,16#3C#,16#FF#,16#3C#,16#66#,0,0),
      (0,16#0C#,16#0C#,16#3F#,16#0C#,16#0C#,0,0),
      (0,0,0,0,0,16#0C#,16#0C#,6),
      (0,0,0,16#3F#,0,0,0,0),
      (0,0,0,0,0,16#0C#,16#0C#,0),
      (16#60#,16#30#,16#18#,16#0C#,6,3,1,0),
      (16#3E#,16#63#,16#73#,16#7B#,16#6F#,16#67#,16#3E#,0),
      (16#0C#,16#0E#,16#0C#,16#0C#,16#0C#,16#0C#,16#3F#,0),
      (16#1E#,16#33#,16#30#,16#1C#,6,16#33#,16#3F#,0),
      (16#1E#,16#33#,16#30#,16#1C#,16#30#,16#33#,16#1E#,0),
      (16#38#,16#3C#,16#36#,16#33#,16#7F#,16#30#,16#78#,0),
      (16#3F#,3,16#1F#,16#30#,16#30#,16#33#,16#1E#,0),
      (16#1C#,6,3,16#1F#,16#33#,16#33#,16#1E#,0),
      (16#3F#,16#33#,16#30#,16#18#,16#0C#,16#0C#,16#0C#,0),
      (16#1E#,16#33#,16#33#,16#1E#,16#33#,16#33#,16#1E#,0),
      (16#1E#,16#33#,16#33#,16#3E#,16#30#,16#18#,16#0E#,0),
      (0,16#0C#,16#0C#,0,0,16#0C#,16#0C#,0),
      (0,16#0C#,16#0C#,0,0,16#0C#,16#0C#,6),
      (16#18#,16#0C#,6,3,6,16#0C#,16#18#,0),
      (0,0,16#3F#,0,0,16#3F#,0,0),
      (6,16#0C#,16#18#,16#30#,16#18#,16#0C#,6,0),
      (16#1E#,16#33#,16#30#,16#18#,16#0C#,0,16#0C#,0),
      (16#3E#,16#63#,16#7B#,16#7B#,16#7B#,3,16#1E#,0),
      (16#0C#,16#1E#,16#33#,16#33#,16#3F#,16#33#,16#33#,0),
      (16#3F#,16#66#,16#66#,16#3E#,16#66#,16#66#,16#3F#,0),
      (16#3C#,16#66#,3,3,3,16#66#,16#3C#,0),
      (16#1F#,16#36#,16#66#,16#66#,16#66#,16#36#,16#1F#,0),
      (16#7F#,16#46#,16#16#,16#1E#,16#16#,16#46#,16#7F#,0),
      (16#7F#,16#46#,16#16#,16#1E#,16#16#,6,15,0),
      (16#3C#,16#66#,3,3,16#73#,16#66#,16#7C#,0),
      (16#33#,16#33#,16#33#,16#3F#,16#33#,16#33#,16#33#,0),
      (16#1E#,16#0C#,16#0C#,16#0C#,16#0C#,16#0C#,16#1E#,0),
      (16#78#,16#30#,16#30#,16#30#,16#33#,16#33#,16#1E#,0),
      (16#67#,16#66#,16#36#,16#1E#,16#36#,16#66#,16#67#,0),
      (15,6,6,6,16#46#,16#66#,16#7F#,0),
      (16#63#,16#77#,16#7F#,16#7F#,16#6B#,16#63#,16#63#,0),
      (16#63#,16#67#,16#6F#,16#7B#,16#73#,16#63#,16#63#,0),
      (16#1C#,16#36#,16#63#,16#63#,16#63#,16#36#,16#1C#,0),
      (16#3F#,16#66#,16#66#,16#3E#,6,6,15,0),
      (16#1E#,16#33#,16#33#,16#33#,16#3B#,16#1E#,16#38#,0),
      (16#3F#,16#66#,16#66#,16#3E#,16#36#,16#66#,16#67#,0),
      (16#1E#,16#33#,7,16#0E#,16#38#,16#33#,16#1E#,0),
      (16#3F#,16#2D#,16#0C#,16#0C#,16#0C#,16#0C#,16#1E#,0),
      (16#33#,16#33#,16#33#,16#33#,16#33#,16#33#,16#3F#,0),
      (16#33#,16#33#,16#33#,16#33#,16#33#,16#1E#,16#0C#,0),
      (16#63#,16#63#,16#63#,16#6B#,16#7F#,16#77#,16#63#,0),
      (16#63#,16#63#,16#36#,16#1C#,16#36#,16#63#,16#63#,0),
      (16#33#,16#33#,16#33#,16#1E#,16#0C#,16#0C#,16#1E#,0),
      (16#7F#,16#63#,16#31#,16#18#,16#4C#,16#66#,16#7F#,0),
      (16#1E#,6,6,6,6,6,16#1E#,0),
      (3,6,16#0C#,16#18#,16#30#,16#60#,16#40#,0),
      (16#1E#,16#18#,16#18#,16#18#,16#18#,16#18#,16#1E#,0),
      (8,16#1C#,16#36#,16#63#,0,0,0,0),
      (0,0,0,0,0,0,0,16#FF#),
      (16#0C#,16#0C#,16#18#,0,0,0,0,0),
      (0,0,16#1E#,16#30#,16#3E#,16#33#,16#6E#,0),
      (7,6,6,16#3E#,16#66#,16#66#,16#3B#,0),
      (0,0,16#1E#,16#33#,3,16#33#,16#1E#,0),
      (16#38#,16#30#,16#30#,16#3E#,16#33#,16#33#,16#6E#,0),
      (0,0,16#1E#,16#33#,16#3F#,3,16#1E#,0),
      (16#1C#,16#36#,6,15,6,6,15,0),
      (0,0,16#6E#,16#33#,16#33#,16#3E#,16#30#,16#1F#),
      (7,6,16#36#,16#6E#,16#66#,16#66#,16#67#,0),
      (16#0C#,0,16#0E#,16#0C#,16#0C#,16#0C#,16#1E#,0),
      (16#30#,0,16#30#,16#30#,16#30#,16#33#,16#33#,16#1E#),
      (7,6,16#66#,16#36#,16#1E#,16#36#,16#67#,0),
      (16#0E#,16#0C#,16#0C#,16#0C#,16#0C#,16#0C#,16#1E#,0),
      (0,0,16#33#,16#7F#,16#7F#,16#6B#,16#63#,0),
      (0,0,16#1F#,16#33#,16#33#,16#33#,16#33#,0),
      (0,0,16#1E#,16#33#,16#33#,16#33#,16#1E#,0),
      (0,0,16#3B#,16#66#,16#66#,16#3E#,6,15),
      (0,0,16#6E#,16#33#,16#33#,16#3E#,16#30#,16#78#),
      (0,0,16#3B#,16#6E#,16#66#,6,15,0),
      (0,0,16#3E#,3,16#1E#,16#30#,16#1F#,0),
      (8,16#0C#,16#3E#,16#0C#,16#0C#,16#2C#,16#18#,0),
      (0,0,16#33#,16#33#,16#33#,16#33#,16#6E#,0),
      (0,0,16#33#,16#33#,16#33#,16#1E#,16#0C#,0),
      (0,0,16#63#,16#6B#,16#7F#,16#7F#,16#36#,0),
      (0,0,16#63#,16#36#,16#1C#,16#36#,16#63#,0),
      (0,0,16#33#,16#33#,16#33#,16#3E#,16#30#,16#1F#),
      (0,0,16#3F#,16#19#,16#0C#,16#26#,16#3F#,0),
      (16#38#,16#0C#,16#0C#,7,16#0C#,16#0C#,16#38#,0),
      (16#18#,16#18#,16#18#,0,16#18#,16#18#,16#18#,0),
      (7,16#0C#,16#0C#,16#38#,16#0C#,16#0C#,7,0),
      (16#6E#,16#3B#,0,0,0,0,0,0));


   function Pack (C : RGB) return Cake.U32 is
     (Shift_Left (Cake.U32 (C.R), 16) or Shift_Left (Cake.U32 (C.G), 8)
      or Cake.U32 (C.B));

   procedure Plot_RGB (X, Y : Cake.U64; C : RGB) is
   begin
      Plot (X, Y, Pack (C));
   end Plot_RGB;

   function SGR (N : Cake.U64) return RGB is
   begin
      case Natural (N) is
         when 0 => return (0, 0, 0);
         when 1 => return (255, 0, 0);
         when 2 => return (0, 255, 0);
         when 3 => return (255, 255, 0);
         when 4 => return (0, 0, 255);
         when 5 => return (255, 0, 255);
         when 6 => return (0, 255, 255);
         when 7 => return (255, 255, 255);
         when others => return (204, 204, 204);
      end case;
   end SGR;

   procedure Plot (X, Y : Cake.U64; C : Cake.U32) is
      A : constant Cake.U64 := Base + Y * Pitch_V + X * Cake.U64 (Bpp_V) / 8;
   begin
      if Y >= H_V or else X >= W_V then
         return;
      end if;
      if Bpp_V = 32 then
         As_U32 (To_Addr (A)).all := C;
      else
         As_Byte (To_Addr (A)).all     := Cake.U8 (C and 16#FF#);
         As_Byte (To_Addr (A + 1)).all := Cake.U8 (Shift_Right (C, 8) and 16#FF#);
         As_Byte (To_Addr (A + 2)).all := Cake.U8 (Shift_Right (C, 16) and 16#FF#);
      end if;
   end Plot;

procedure Glyph_At (Ch : Character; Gx, Gy : Cake.U64) is
      G : constant Glyph := Font (Character'Pos (Ch));
      R : Natural;
      B : Cake.U8;
      X : Natural;
      DY : Cake.U64;
      DX : Cake.U64;
   begin
      R := 0;
      while R < 8 loop
         B := G (R);
         X := 0;
         while X < 8 loop
            DY := 0;
            while DY < Scale loop
               DX := 0;
               while DX < Scale loop
                  if (B and Shift_Left (Cake.U8 (1), X)) /= 0 then
                     Plot (Gx + Cake.U64 (X) * Scale + DX,
                           Gy + Cake.U64 (R) * Scale + DY, FG);
                  else
                     Plot (Gx + Cake.U64 (X) * Scale + DX,
                           Gy + Cake.U64 (R) * Scale + DY, BG);
                  end if;
                  DX := DX + 1;
               end loop;
               DY := DY + 1;
            end loop;
            X := X + 1;
         end loop;
         R := R + 1;
      end loop;
   end Glyph_At;

   procedure Erase_Cursor is
   begin
         Blink_On := False;
      for Q in Cake.U64 range 0 .. Cell_W - 1 loop
         Plot (Cx * Cell_W + Q, Cy * Cell_H + Cell_H - 1, BG);
         Plot (Cx * Cell_W + Q, Cy * Cell_H + Cell_H - 2, BG);
      end loop;
   end Erase_Cursor;

   procedure Draw_Cursor is
   begin
      Blink_On := True;
      Blink_Cnt := 0;
      for Q in Cake.U64 range 0 .. Cell_W - 1 loop
         Plot (Cx * Cell_W + Q, Cy * Cell_H + Cell_H - 1, FG);
         Plot (Cx * Cell_W + Q, Cy * Cell_H + Cell_H - 2, FG);
      end loop;
   end Draw_Cursor;

   
   procedure Blink_Tick is
   begin
      if not Ok then
         return;
      end if;
      Blink_Cnt := Blink_Cnt + 1;
      if Blink_Cnt < 50 then
         return;
      end if;
      Blink_Cnt := 0;
      if Blink_On then
         Erase_Cursor;
      else
         Draw_Cursor;
      end if;
   end Blink_Tick;

   procedure Scroll is
      Ch        : constant Cake.U64 := Cell_H;
      Bpp_Bytes : constant Cake.U64 := Cake.U64 (Bpp_V) / 8;
      Y         : Cake.U64 := 0;
      X         : Cake.U64;
      A1        : Cake.U64;
      A2        : Cake.U64;
   begin
      while Y + Ch < H_V loop
         X := 0;
         while X < W_V loop
            A1 := Base + Y * Pitch_V + X * Bpp_Bytes;
            A2 := Base + (Y + Ch) * Pitch_V + X * Bpp_Bytes;
            if Bpp_V = 32 then
               As_U32 (To_Addr (A1)).all := As_U32 (To_Addr (A2)).all;
            else
               As_Byte (To_Addr (A1)).all     := As_Byte (To_Addr (A2)).all;
               As_Byte (To_Addr (A1 + 1)).all := As_Byte (To_Addr (A2 + 1)).all;
               As_Byte (To_Addr (A1 + 2)).all := As_Byte (To_Addr (A2 + 2)).all;
            end if;
            X := X + 1;
         end loop;
         Y := Y + 1;
      end loop;
      while Y < H_V loop
         X := 0;
         while X < W_V loop
            Plot (X, Y, BG);
            X := X + 1;
         end loop;
         Y := Y + 1;
      end loop;
   end Scroll;
   
   procedure Clear is
   begin
      if not Ok then
         return;
      end if;
      for Y in Cake.U64 range 0 .. H_V - 1 loop
         for X in Cake.U64 range 0 .. W_V - 1 loop
            Plot (X, Y, BG);
         end loop;
      end loop;
      Cx := 0;
      Cy := 0;
      Draw_Cursor;
   end Clear;

   procedure Put (C : Character) is
      P : constant Natural := Character'Pos (C);
   begin
      if not Ok then
         return;
      end if;
      if Esc_St = 1 then
         if C = '[' then
            Esc_St := 2;
            Esc_P  := 0;
         else
            Esc_St := 0;
         end if;
         return;
      elsif Esc_St = 2 then
         if P >= 48 and then P <= 57 then
            Esc_P := Esc_P * 10 + (P - 48);
            return;
         end if;
         Esc_St := 0;
         Erase_Cursor;
         case C is
            when 'A' =>
               for I in 1 .. (if Esc_P = 0 then 1 else Esc_P) loop
                  if Cy > 0 then
                     Cy := Cy - 1;
                  end if;
               end loop;
            when 'B' =>
               for I in 1 .. (if Esc_P = 0 then 1 else Esc_P) loop
                  if Cy < Rows - 1 then
                     Cy := Cy + 1;
                  end if;
               end loop;
            when 'C' =>
               for I in 1 .. (if Esc_P = 0 then 1 else Esc_P) loop
                  if Cx < Cols - 1 then
                     Cx := Cx + 1;
                  end if;
               end loop;
            when 'D' =>
               for I in 1 .. (if Esc_P = 0 then 1 else Esc_P) loop
                  if Cx > 0 then
                     Cx := Cx - 1;
                  end if;
               end loop;
            when 'J' =>
               Clear;
               return;
            when 'K' =>
               for X in Cx .. Cols - 1 loop
                  Glyph_At (' ', X * 16, Cy * 16);
               end loop;
            when 'm' =>
               if Esc_P = 0 or else Esc_P = 39 or else Esc_P = 49 then
                  FG := FG_Def;
                  BG := BG_Def;
               elsif Esc_P >= 30 and then Esc_P <= 37 then
                  FG := Pack (SGR (Cake.U64 (Esc_P) - 30));
               elsif Esc_P >= 40 and then Esc_P <= 47 then
                  BG := Pack (SGR (Cake.U64 (Esc_P) - 40));
               end if;
            when others =>
               null;
         end case;
         Draw_Cursor;
         return;
      end if;
      if C = ASCII.ESC then
         Esc_St := 1;
         return;
      end if;
      if C = ASCII.LF then
         Erase_Cursor;
         Cx := 0;
         Cy := Cy + 1;
         if Cy >= Rows then
            Scroll;
            Cy := Rows - 1;
         end if;
         Draw_Cursor;
      elsif C = ASCII.CR then
         Erase_Cursor;
         Cx := 0;
         Draw_Cursor;
      elsif C = ASCII.BS then
         Erase_Cursor;
         if Cx > 0 then
            Cx := Cx - 1;
         end if;
         Glyph_At (' ', Cx * Cell_W, Cy * Cell_H);
         Draw_Cursor;
      elsif P >= 32 and then P <= 126 then
         Erase_Cursor;
         Glyph_At (C, Cx * Cell_W, Cy * Cell_H);
         Cx := Cx + 1;
         if Cx >= Cols then
            Cx := 0;
            Cy := Cy + 1;
            if Cy >= Rows then
               Scroll;
               Cy := Rows - 1;
            end if;
         end if;
         Draw_Cursor;
      end if;
   end Put;

   function Active return Boolean is (Ok);

   procedure Init (Addr, Pitch, Width, Height : Cake.U64; Bpp : Cake.U8) is
   begin
      if (Bpp /= 32 and then Bpp /= 24) or else Width = 0 or else Height = 0 then
         return;
      end if;
      Base    := Cake.Direct_Map + Addr;
      Pitch_V := Pitch;
      W_V     := Width;
      H_V     := Height;
      Bpp_V   := Bpp;
      Cols    := W_V / 16;
      Rows    := H_V / 16;
      Cx      := 0;
      Cy      := 0;
      Ok      := True;
      for Y in Cake.U64 range 0 .. H_V - 1 loop
         for X in Cake.U64 range 0 .. W_V - 1 loop
            Plot (X, Y, BG);
         end loop;
      end loop;
      Draw_Cursor;
   end Init;
   function Width return Cake.U64 is (W_V);
   function Height return Cake.U64 is (H_V);
   function Pitch return Cake.U64 is (Pitch_V);
   function Bpp return Cake.U8 is (Bpp_V);
   function Row_Count return Cake.U64 is (Rows);
   function Col_Count return Cake.U64 is (Cols);

   function Read_Raw (Offset : Cake.U64; Buffer : System.Address;
                      Max : Cake.U64) return Cake.U64
   is
      Total : constant Cake.U64 := H_V * Pitch_V;
      Dst   : constant Cake.U64 := To_U64 (Buffer);
      N     : Cake.U64;
   begin
      if not Ok or else Offset >= Total then
         return 0;
      end if;
      N := Cake.U64'Min (Max, Total - Offset);
      for K in 0 .. N - 1 loop
         As_Byte (To_Addr (Dst + K)).all :=
           As_Byte (To_Addr (Base + Offset + K)).all;
      end loop;
      return N;
   end Read_Raw;

   function Write_Raw (Offset : Cake.U64; Buffer : System.Address;
                       Len : Cake.U64) return Cake.U64
   is
      Total : constant Cake.U64 := H_V * Pitch_V;
      Src   : constant Cake.U64 := To_U64 (Buffer);
      N     : Cake.U64;
   begin
      if not Ok or else Offset >= Total then
         return 0;
      end if;
      N := Cake.U64'Min (Len, Total - Offset);
      for K in 0 .. N - 1 loop
         As_Byte (To_Addr (Base + Offset + K)).all :=
           As_Byte (To_Addr (Src + K)).all;
      end loop;
      return N;
   end Write_Raw;
   function Phys_Base return Cake.U64 is (Base - Cake.Direct_Map);
   function Size return Cake.U64 is (H_V * Pitch_V);
end Cake.Drivers.Vfb;
