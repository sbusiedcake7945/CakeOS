with Cake.Proc;
with Cake.Sync;
with Cake.Arch.MMU;
with Interfaces; use Interfaces;
with Ada.Unchecked_Conversion;
with Cake.Debug;
with system;

package body Cake.Evdev is
   package MMU renames Cake.Arch.MMU;
   type Byte_A is access all Cake.U8;
   for Byte_A'Storage_Size use 0;
   function As_Byte is new Ada.Unchecked_Conversion (System.Address, Byte_A);
   function To_Addr is new Ada.Unchecked_Conversion (Cake.U64, System.Address);

   type Event is record
      Sec   : U64;
      Usec  : U64;
      Typ   : U16;
      Code  : U16;
      Value : I32;
   end record with Pack, Size => 192;

   type Queue is array (0 .. Queue_Depth - 1) of Event;

   type Dev is record
      Q     : Queue;
      Head  : Natural;
      Tail  : Natural;
      Count : Natural;
      Grab  : Boolean;
      Name  : String (1 .. 24);
   end record;

   D : array (0 .. Max_Devices - 1) of Dev;
   L : Sync.Spinlock;
   Clock_Sec : U64 := 0;

   procedure Init is
   begin
      for I in D'Range loop
         D (I).Head := 0;
         D (I).Tail := 0;
         D (I).Count := 0;
         D (I).Grab := False;
      end loop;
      D (0).Name (1 .. 12) := "cake-kbd-at0";
      D (1).Name (1 .. 13) := "cake-mouse-ps";
   end Init;

   procedure Push (Dev : Natural; Typ, Code : U16; Value : I32) is
      E : Event;
   begin
      if Dev not in D'Range then
         return;
      end if;
      E := (Clock_Sec, 0, Typ, Code, Value);
      Sync.Acquire (L);
      if D (Dev).Count = Queue_Depth then
         D (Dev).Head := (D (Dev).Head + 1) mod Queue_Depth;
         D (Dev).Count := D (Dev).Count - 1;
      end if;
      D (Dev).Q (D (Dev).Tail) := E;
      D (Dev).Tail := (D (Dev).Tail + 1) mod Queue_Depth;
      D (Dev).Count := D (Dev).Count + 1;
      Sync.Release (L);
      Cake.Proc.Wake_Chan (16#4556_0000# + U64 (Dev));
   end Push;

   function Read (Dev : Natural; Out_Buf : U64; N : Natural) return Integer is
      Cnt : constant Natural := N / 24;
      Got : Natural := 0;
      E   : Event;
   begin
      if Dev not in D'Range or else Cnt = 0 then
         return -22;
      end if;
      loop
         Sync.Acquire (L);
         while D (Dev).Count > 0 and Got < Cnt loop
            E := D (Dev).Q (D (Dev).Head);
            D (Dev).Head := (D (Dev).Head + 1) mod Queue_Depth;
            D (Dev).Count := D (Dev).Count - 1;
            Sync.Release (L);
            declare
               Raw : Bytes (0 .. 23);
               for Raw'Address use E'Address;
            begin
               for K in Cake.U64 range 0 .. 23 loop
                  As_Byte (To_Addr (Out_Buf + U64 (Got) * 24 + K)).all :=
                    Raw (Natural (K));
               end loop;
            end;
            Got := Got + 1;
            Sync.Acquire (L);
         end loop;
         Sync.Release (L);
         exit when Got > 0;
         Cake.Proc.Sleep_Chan (16#4556_0000# + U64 (Dev));
      end loop;
      return Integer (Got * 24);
   end Read;

   function Ioctl (Dev : Natural; Cmd : U32; Arg : U64) return I64 is
      type U32_A is access all U32;
      for U32_A'Storage_Size use 0;
      function C is new Ada.Unchecked_Conversion (U64, U32_A);
   begin
      if Dev not in D'Range then
         return -22;
      end if;
      if Cmd = EV_Version then
         C (Arg).all := 16#0001_0001#;
         return 0;
      elsif Cmd = EV_Grab then
         D (Dev).Grab := C (Arg).all /= 0;
         return 0;
      elsif Cmd = EV_Id then
         return 0;
      elsif (Cmd and 16#FFFF_0000#) = (EV_Bit (0, 0) and 16#FFFF_0000#) then
         C (Arg).all := 16#0000_000B#;
         return 4;
      end if;
      return -22;
   end Ioctl;

   function Poll (Dev : Natural) return U32 is
   begin
      if Dev in D'Range and then D (Dev).Count > 0 then
         return 1;
      end if;
      return 0;
   end Poll;
end Cake.Evdev;
