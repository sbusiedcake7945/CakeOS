package Cake.Crypto is
   type Byte_Array is array (Natural range <>) of Cake.U8;

   Sha256_Len : constant := 32;
   subtype Sha256_Digest is Byte_Array (0 .. Sha256_Len - 1);

   type Sha256_Ctx is private;

   procedure Sha256_Init (C : out Sha256_Ctx);
   procedure Sha256_Update (C : in out Sha256_Ctx; Data : Byte_Array);
   procedure Sha256_Final (C : in out Sha256_Ctx; D : out Sha256_Digest);
   procedure Sha256 (Data : Byte_Array; D : out Sha256_Digest);

   procedure Pw_Hash (Password : Byte_Array; Salt : Byte_Array;
                      Rounds : Cake.U64; D : out Sha256_Digest);
   function Verify_Password (Password : Byte_Array; Setting : String) return Boolean;
   function Self_Test return Boolean;

private
   type Hash_State is array (0 .. 7) of Cake.U32;
   type Sha256_Ctx is record
      H       : Hash_State;
      Buf     : Byte_Array (0 .. 63);
      Buf_Len : Natural;
      Total   : Cake.U64;
   end record;
end Cake.Crypto;
