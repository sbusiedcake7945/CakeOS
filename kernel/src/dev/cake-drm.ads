with Cake; use Cake;
with Cake.Syscall;

package Cake.DRM is
   use Cake.Syscall;

   D_Version        : constant U32 := IOC (3, 16#64#, 16#00#, 40);
   D_Get_Cap        : constant U32 := IOC (3, 16#64#, 16#0C#, 16);
   D_Set_Client_Cap : constant U32 := IOC (3, 16#64#, 16#0D#, 16);
   D_Gem_Close      : constant U32 := IOC (3, 16#64#, 16#09#, 4);
   D_Auth_Magic     : constant U32 := IOC (3, 16#64#, 16#19#, 4);
   D_Set_Master     : constant U32 := IOC (0, 16#64#, 16#1E#, 0);
   D_Drop_Master    : constant U32 := IOC (0, 16#64#, 16#1F#, 0);
   D_Prime_H2F      : constant U32 := IOC (3, 16#64#, 16#2D#, 8);
   D_Prime_F2H      : constant U32 := IOC (3, 16#64#, 16#2E#, 12);
   D_Get_Resources  : constant U32 := IOC (3, 16#64#, 16#A0#, 64);
   D_Get_Crtc       : constant U32 := IOC (3, 16#64#, 16#A1#, 68);
   D_Set_Crtc       : constant U32 := IOC (3, 16#64#, 16#A2#, 68);
   D_Get_Connector  : constant U32 := IOC (3, 16#64#, 16#A7#, 80);
   D_Rm_Fb          : constant U32 := IOC (3, 16#64#, 16#AF#, 4);
   D_Page_Flip      : constant U32 := IOC (3, 16#64#, 16#B0#, 24);
   D_Create_Dumb    : constant U32 := IOC (3, 16#64#, 16#B2#, 32);
   D_Map_Dumb       : constant U32 := IOC (3, 16#64#, 16#B3#, 24);
   D_Destroy_Dumb   : constant U32 := IOC (3, 16#64#, 16#B4#, 4);
   D_Add_Fb2        : constant U32 := IOC (3, 16#64#, 16#B8#, 104);

   Max_Gem : constant := 256;

   procedure Init (FB_Phys : U64; Width, Height, Pitch : U32);
   function  Ioctl (Cmd : U32; Arg : U64) return I64;
   function  Mmap (Handle : U32; Length : Natural) return U64;
   procedure Flip (Fb_Id : U32);
end Cake.DRM;
