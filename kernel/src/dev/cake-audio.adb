with Cake.Arch.MMU;
with Cake.Arch.CPU;
with Cake.Sched;
with Cake.Sync;

package body Cake.Audio is

   type Voice is record
      Used     : Boolean := False;
      Rate     : U32 := 48000;
      Chans    : U32 := 2;
      Fmt      : U32 := AFMT_S16_LE;
      Head     : Natural := 0;
      Tail     : Natural := 0;
      Used_B   : Natural := 0;
      Vol_L    : U16 := 256;
      Vol_R    : U16 := 256;
      Nonblock : Boolean := False;
      Ring     : Bytes (0 .. Ring_Bytes - 1) := (others => 0);
   end record;

   V : array (0 .. Max_Voices - 1) of Voice;
   L : Sync.Spinlock;
   DMA_Frame : U32 := 0;
   Mix : Bytes (0 .. Period_Bytes - 1) := (others => 0);

   procedure Init is
   begin
      for I in V'Range loop
         V (I).Used := False;
         V (I).Used_B := 0;
      end loop;
      DMA_Frame := Physical.Alloc (4);
   end Init;

   function Open (Capture : Boolean) return Integer is
   begin
      Sync.Acquire (L);
      for I in V'Range loop
         if not V (I).Used then
            V (I).Used := True;
            V (I).Head := 0;
            V (I).Tail := 0;
            V (I).Used_B := 0;
            Sync.Release (L);
            return I;
         end if;
      end loop;
      Sync.Release (L);
      return -1;
   end Open;

   procedure Close (Vi : Integer) is
   begin
      if Vi in V'Range then
         Sync.Acquire (L);
         V (Vi).Used := False;
         Sync.Release (L);
      end if;
   end Close;

   function Write (Vi : Integer; Src : U64; N : Natural) return Integer is
      Chunk : Natural;
      Tmp : Bytes (0 .. Period_Bytes - 1);
      Off : Natural := 0;
   begin
      if Vi not in V'Range or else not V (Vi).Used then
         return -9;
      end if;
      while Off < N loop
         Sync.Acquire (L);
         if Ring_Bytes - V (Vi).Used_B >= Period_Bytes then
            Chunk := Natural'Min (N - Off, Period_Bytes);
            Sync.Release (L);
            if not MMU.Copy_From_User (Tmp'Address, Src + U64 (Off), Chunk) then
               return -14;
            end if;
            Sync.Acquire (L);
            for I in 0 .. Chunk - 1 loop
               V (Vi).Ring (V (Vi).Tail) := Tmp (I);
               V (Vi).Tail := (V (Vi).Tail + 1) mod Ring_Bytes;
            end loop;
            V (Vi).Used_B := V (Vi).Used_B + Chunk;
            Sync.Release (L);
            Off := Off + Chunk;
         else
            Sync.Release (L);
            if V (Vi).Nonblock then
               if Off = 0 then
                  return -11;
               end if;
               exit;
            end if;
            Sched.Sleep_On (16#4155_0000# + U64 (Vi));
         end if;
      end loop;
      return Integer (Off);
   end Write;

   function Saturate (X : Integer) return Integer is
   begin
      if X > 32767 then return 32767; end if;
      if X < -32768 then return -32768; end if;
      return X;
   end Saturate;

   procedure Irq_Complete is
      Acc : Integer;
      S   : Integer;
      Idx : Natural;
      Ns  : constant Natural := Period_Bytes / 2;
   begin
      Sync.Acquire (L);
      for I in 0 .. Ns - 1 loop
         Mix (I * 2) := 0;
         Mix (I * 2 + 1) := 0;
      end loop;
      for Vi in V'Range loop
         if V (Vi).Used and then V (Vi).Used_B >= Period_Bytes then
            for I in 0 .. Ns - 1 loop
               Idx := (V (Vi).Head + I * 2) mod Ring_Bytes;
               S := Integer (U16 (V (Vi).Ring (Idx))
                    or Shift_Left (U16 (V (Vi).Ring ((Idx + 1) mod Ring_Bytes)), 8));
               if S >= 32768 then
                  S := S - 65536;
               end if;
               if (I mod 2) = 0 then
                  S := (S * Integer (V (Vi).Vol_L)) / 256;
               else
                  S := (S * Integer (V (Vi).Vol_R)) / 256;
               end if;
               Acc := Integer (U16 (Mix (I * 2))
                      or Shift_Left (U16 (Mix (I * 2 + 1)), 8));
               if Acc >= 32768 then
                  Acc := Acc - 65536;
               end if;
               Acc := Saturate (Acc + S);
               Mix (I * 2) := U8 (U16 (Acc) and 16#FF#);
               Mix (I * 2 + 1) := U8 (Shift_Right (U16 (Acc), 8));
            end loop;
            V (Vi).Head := (V (Vi).Head + Period_Bytes) mod Ring_Bytes;
            V (Vi).Used_B := V (Vi).Used_B - Period_Bytes;
         end if;
      end loop;
      Sync.Release (L);
      for Vi in V'Range loop
         if V (Vi).Used then
            Sched.Wakeup_On (16#4155_0000# + U64 (Vi));
         end if;
      end loop;
   end Irq_Complete;

   function Ioctl (Vi : Integer; Cmd : U32; Arg : U64) return I64 is
      type U32_A is access all U32;
      for U32_A'Storage_Size use 0;
      function C is new Ada.Unchecked_Conversion (U64, U32_A);
      Free : Natural;
   begin
      if Vi not in V'Range or else not V (Vi).Used then
         return -9;
      end if;
      case Cmd is
         when DSP_Speed =>
            declare
               R : constant U32 := C (Arg).all;
            begin
               if R < 8000 or R > 192000 then
                  return -22;
               end if;
               V (Vi).Rate := R;
               C (Arg).all := R;
            end;
            return 0;
         when DSP_Channels =>
            declare
               Ch : constant U32 := C (Arg).all;
            begin
               if Ch = 0 or Ch > 2 then
                  return -22;
               end if;
               V (Vi).Chans := Ch;
               C (Arg).all := Ch;
            end;
            return 0;
         when DSP_Setfmt =>
            if C (Arg).all /= AFMT_S16_LE then
               C (Arg).all := AFMT_S16_LE;
            end if;
            V (Vi).Fmt := AFMT_S16_LE;
            return 0;
         when DSP_Getfmts =>
            C (Arg).all := AFMT_S16_LE;
            return 0;
         when DSP_Blksize =>
            C (Arg).all := Period_Bytes;
            return 0;
         when DSP_Getospace =>
            Free := Ring_Bytes - V (Vi).Used_B;
            C (Arg).all := Ring_Bytes;
            C (Arg + 4).all := U32 (Free / Period_Bytes);
            C (Arg + 8).all := U32 (Free / Period_Bytes);
            C (Arg + 12).all := Period_Bytes;
            return 0;
         when DSP_Nonblock =>
            V (Vi).Nonblock := True;
            return 0;
         when DSP_Getcaps =>
            C (Arg).all := 16#0000_0001#;
            return 0;
         when DSP_Reset | DSP_Sync =>
            return 0;
         when others =>
            return -22;
      end case;
   end Ioctl;

   procedure Set_Volume (Vi : Integer; Left, Right : U8) is
   begin
      if Vi in V'Range then
         V (Vi).Vol_L := U16 (Left);
         V (Vi).Vol_R := U16 (Right);
      end if;
   end Set_Volume;
end Cake.Audio;
