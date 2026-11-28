with Cake; use Cake;
with Cake.Syscall;

package Cake.Audio is
   use Cake.Syscall;

   DSP_Reset      : constant U32 := IOC (0, 16#50#, 0, 0);
   DSP_Sync       : constant U32 := IOC (0, 16#50#, 1, 0);
   DSP_Speed      : constant U32 := IOC (3, 16#50#, 2, 4);
   DSP_Stereo     : constant U32 := IOC (3, 16#50#, 3, 4);
   DSP_Blksize    : constant U32 := IOC (3, 16#50#, 4, 4);
   DSP_Setfmt     : constant U32 := IOC (3, 16#50#, 5, 4);
   DSP_Channels   : constant U32 := IOC (3, 16#50#, 6, 4);
   DSP_Getfmts    : constant U32 := IOC (2, 16#50#, 11, 4);
   DSP_Getospace  : constant U32 := IOC (2, 16#50#, 12, 16);
   DSP_Getispace  : constant U32 := IOC (2, 16#50#, 13, 16);
   DSP_Nonblock   : constant U32 := IOC (0, 16#50#, 14, 0);
   DSP_Getcaps    : constant U32 := IOC (2, 16#50#, 15, 4);

   AFMT_S16_LE : constant := 16#0000_0010#;
   Ring_Bytes  : constant := 65536;
   Period_Bytes: constant := 4096;
   Max_Voices  : constant := 16;

   procedure Init;
   function  Open (Capture : Boolean) return Integer;
   procedure Close (V : Integer);
   function  Write (V : Integer; Src : U64; N : Natural) return Integer;
   function  Ioctl (V : Integer; Cmd : U32; Arg : U64) return I64;
   procedure Irq_Complete;
   procedure Set_Volume (V : Integer; Left, Right : U8);
end Cake.Audio;
