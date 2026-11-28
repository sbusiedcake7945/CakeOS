with Interfaces; use Interfaces;

package body Cake.Crypto is

   K : constant array (0 .. 63) of Cake.U32 := (
      16#428a2f98#, 16#71374491#, 16#b5c0fbcf#, 16#e9b5dba5#,
      16#3956c25b#, 16#59f111f1#, 16#923f82a4#, 16#ab1c5ed5#,
      16#d807aa98#, 16#12835b01#, 16#243185be#, 16#550c7dc3#,
      16#72be5d74#, 16#80deb1fe#, 16#9bdc06a7#, 16#c19bf174#,
      16#e49b69c1#, 16#efbe4786#, 16#0fc19dc6#, 16#240ca1cc#,
      16#2de92c6f#, 16#4a7484aa#, 16#5cb0a9dc#, 16#76f988da#,
      16#983e5152#, 16#a831c66d#, 16#b00327c8#, 16#bf597fc7#,
      16#c6e00bf3#, 16#d5a79147#, 16#06ca6351#, 16#14292967#,
      16#27b70a85#, 16#2e1b2138#, 16#4d2c6dfc#, 16#53380d13#,
      16#650a7354#, 16#766a0abb#, 16#81c2c92e#, 16#92722c85#,
      16#a2bfe8a1#, 16#a81a664b#, 16#c24b8b70#, 16#c76c51a3#,
      16#d192e819#, 16#d6990624#, 16#f40e3585#, 16#106aa070#,
      16#19a4c116#, 16#1e376c08#, 16#2748774c#, 16#34b0bcb5#,
      16#391c0cb3#, 16#4ed8aa4a#, 16#5b9cca4f#, 16#682e6ff3#,
      16#748f82ee#, 16#78a5636f#, 16#84c87814#, 16#8cc70208#,
      16#90befffa#, 16#a4506ceb#, 16#bef9a3f7#, 16#c67178f2#);

   function Rotr (X : Cake.U32; N : Natural) return Cake.U32 is
   begin
      return Shift_Right (X, N) or Shift_Left (X, 32 - N);
   end Rotr;

   function Ch (X, Y, Z : Cake.U32) return Cake.U32 is
   begin
      return (X and Y) xor ((not X) and Z);
   end Ch;

   function Maj (X, Y, Z : Cake.U32) return Cake.U32 is
   begin
      return (X and Y) xor (X and Z) xor (Y and Z);
   end Maj;

   function Sig0 (X : Cake.U32) return Cake.U32 is
   begin
      return Rotr (X, 2) xor Rotr (X, 13) xor Rotr (X, 22);
   end Sig0;

   function Sig1 (X : Cake.U32) return Cake.U32 is
   begin
      return Rotr (X, 6) xor Rotr (X, 11) xor Rotr (X, 25);
   end Sig1;

   function Gam0 (X : Cake.U32) return Cake.U32 is
   begin
      return Rotr (X, 7) xor Rotr (X, 18) xor Shift_Right (X, 3);
   end Gam0;

   function Gam1 (X : Cake.U32) return Cake.U32 is
   begin
      return Rotr (X, 17) xor Rotr (X, 19) xor Shift_Right (X, 10);
   end Gam1;

   procedure Transform (State : in out Hash_State; Block : Byte_Array) is
      W : array (0 .. 63) of Cake.U32;
      A, B, C, D, E, F, G, H : Cake.U32;
      T1, T2 : Cake.U32;
   begin
      for I in 0 .. 15 loop
         W (I) := Shift_Left (Cake.U32 (Block (I * 4)), 24)
                or Shift_Left (Cake.U32 (Block (I * 4 + 1)), 16)
                or Shift_Left (Cake.U32 (Block (I * 4 + 2)), 8)
                or Cake.U32 (Block (I * 4 + 3));
      end loop;
      for I in 16 .. 63 loop
         W (I) := Gam1 (W (I - 2)) + W (I - 7) + Gam0 (W (I - 15)) + W (I - 16);
      end loop;
      A := State (0); B := State (1); C := State (2); D := State (3);
      E := State (4); F := State (5); G := State (6); H := State (7);
      for I in 0 .. 63 loop
         T1 := H + Sig1 (E) + Ch (E, F, G) + K (I) + W (I);
         T2 := Sig0 (A) + Maj (A, B, C);
         H := G; G := F; F := E; E := D + T1;
         D := C; C := B; B := A; A := T1 + T2;
      end loop;
      State (0) := State (0) + A; State (1) := State (1) + B;
      State (2) := State (2) + C; State (3) := State (3) + D;
      State (4) := State (4) + E; State (5) := State (5) + F;
      State (6) := State (6) + G; State (7) := State (7) + H;
   end Transform;

   procedure Sha256_Init (C : out Sha256_Ctx) is
   begin
      C.H := (16#6a09e667#, 16#bb67ae85#, 16#3c6ef372#, 16#a54ff53a#,
              16#510e527f#, 16#9b05688c#, 16#1f83d9ab#, 16#5be0cd19#);
      C.Buf_Len := 0;
      C.Total := 0;
   end Sha256_Init;

   procedure Sha256_Update (C : in out Sha256_Ctx; Data : Byte_Array) is
   begin
      for I in Data'Range loop
         C.Buf (C.Buf_Len) := Data (I);
         C.Buf_Len := C.Buf_Len + 1;
         C.Total := C.Total + 1;
         if C.Buf_Len = 64 then
            Transform (C.H, C.Buf);
            C.Buf_Len := 0;
         end if;
      end loop;
   end Sha256_Update;

   procedure Sha256_Final (C : in out Sha256_Ctx; D : out Sha256_Digest) is
      Bit_Len : constant Cake.U64 := C.Total * 8;
   begin
      C.Buf (C.Buf_Len) := 16#80#;
      C.Buf_Len := C.Buf_Len + 1;
      if C.Buf_Len > 56 then
         while C.Buf_Len < 64 loop
            C.Buf (C.Buf_Len) := 0;
            C.Buf_Len := C.Buf_Len + 1;
         end loop;
         Transform (C.H, C.Buf);
         C.Buf_Len := 0;
      end if;
      while C.Buf_Len < 56 loop
         C.Buf (C.Buf_Len) := 0;
         C.Buf_Len := C.Buf_Len + 1;
      end loop;
      C.Buf (56) := Cake.U8 (Shift_Right (Bit_Len, 56) and 16#FF#);
      C.Buf (57) := Cake.U8 (Shift_Right (Bit_Len, 48) and 16#FF#);
      C.Buf (58) := Cake.U8 (Shift_Right (Bit_Len, 40) and 16#FF#);
      C.Buf (59) := Cake.U8 (Shift_Right (Bit_Len, 32) and 16#FF#);
      C.Buf (60) := Cake.U8 (Shift_Right (Bit_Len, 24) and 16#FF#);
      C.Buf (61) := Cake.U8 (Shift_Right (Bit_Len, 16) and 16#FF#);
      C.Buf (62) := Cake.U8 (Shift_Right (Bit_Len, 8) and 16#FF#);
      C.Buf (63) := Cake.U8 (Bit_Len and 16#FF#);
      Transform (C.H, C.Buf);
      for I in 0 .. 7 loop
         D (I * 4)     := Cake.U8 (Shift_Right (C.H (I), 24) and 16#FF#);
         D (I * 4 + 1) := Cake.U8 (Shift_Right (C.H (I), 16) and 16#FF#);
         D (I * 4 + 2) := Cake.U8 (Shift_Right (C.H (I), 8) and 16#FF#);
         D (I * 4 + 3) := Cake.U8 (C.H (I) and 16#FF#);
      end loop;
   end Sha256_Final;

   procedure Sha256 (Data : Byte_Array; D : out Sha256_Digest) is
      C : Sha256_Ctx;
   begin
      Sha256_Init (C);
      Sha256_Update (C, Data);
      Sha256_Final (C, D);
   end Sha256;

   procedure Pw_Hash (Password : Byte_Array; Salt : Byte_Array;
                      Rounds : Cake.U64; D : out Sha256_Digest) is
      C : Sha256_Ctx;
      Tmp : Sha256_Digest;
      R : Cake.U64;
   begin
      Sha256_Init (C);
      Sha256_Update (C, Salt);
      Sha256_Update (C, Password);
      Sha256_Final (C, D);
      R := Rounds;
      while R > 0 loop
         Sha256 (D, Tmp);
         D := Tmp;
         R := R - 1;
      end loop;
   end Pw_Hash;

   function Hex_Val (C : Character) return Integer is
      V : constant Integer := Character'Pos (C);
   begin
      if V >= 48 and then V <= 57 then return V - 48;
      elsif V >= 97 and then V <= 102 then return V - 87;
      elsif V >= 65 and then V <= 70 then return V - 55;
      else return -1;
      end if;
   end Hex_Val;

   function Verify_Password (Password : Byte_Array; Setting : String) return Boolean is
      I      : Natural;
      Rounds : Natural := 0;
      Salt   : Byte_Array (0 .. 63);
      Slen   : Natural := 0;
      Exp    : Sha256_Digest;
      Comp   : Sha256_Digest;
      Hlen   : Natural := 0;
      Hi, Lo : Integer;
   begin
      if Setting'Length < 6
        or else Setting (Setting'First .. Setting'First + 5) /= "$cake$"
      then
         return False;
      end if;
      I := Setting'First + 6;
      while I <= Setting'Last and then Setting (I) /= '$' loop
         if Setting (I) < '0' or else Setting (I) > '9' then return False; end if;
         Rounds := Rounds * 10 + (Character'Pos (Setting (I)) - 48);
         I := I + 1;
      end loop;
      if I > Setting'Last then return False; end if;
      I := I + 1;
      while I + 1 <= Setting'Last and then Setting (I) /= '$' loop
         Hi := Hex_Val (Setting (I));
         Lo := Hex_Val (Setting (I + 1));
         if Hi < 0 or else Lo < 0 then return False; end if;
         if Slen > 63 then return False; end if;
         Salt (Slen) := Cake.U8 (Hi * 16 + Lo);
         Slen := Slen + 1;
         I := I + 2;
      end loop;
      if I > Setting'Last then return False; end if;
      I := I + 1;
      while I + 1 <= Setting'Last loop
         Hi := Hex_Val (Setting (I));
         Lo := Hex_Val (Setting (I + 1));
         if Hi < 0 or else Lo < 0 then return False; end if;
         if Hlen > 31 then return False; end if;
         Exp (Hlen) := Cake.U8 (Hi * 16 + Lo);
         Hlen := Hlen + 1;
         I := I + 2;
      end loop;
      if Hlen /= 32 then return False; end if;
      Pw_Hash (Password, Salt (0 .. Slen - 1), Cake.U64 (Rounds), Comp);
      for J in 0 .. 31 loop
         if Comp (J) /= Exp (J) then return False; end if;
      end loop;
      return True;
   end Verify_Password;

   function Self_Test return Boolean is
      Msg : constant Byte_Array (0 .. 2) := (97, 98, 99);
      Exp : constant Sha256_Digest := (
         16#ba#, 16#78#, 16#16#, 16#bf#, 16#8f#, 16#01#, 16#cf#, 16#ea#,
         16#41#, 16#41#, 16#40#, 16#de#, 16#5d#, 16#ae#, 16#22#, 16#23#,
         16#b0#, 16#03#, 16#61#, 16#a3#, 16#96#, 16#17#, 16#7a#, 16#9c#,
         16#b4#, 16#10#, 16#ff#, 16#61#, 16#f2#, 16#00#, 16#15#, 16#ad#);
      D : Sha256_Digest;
   begin
      Sha256 (Msg, D);
      return D = Exp;
   end Self_Test;

end Cake.Crypto;
