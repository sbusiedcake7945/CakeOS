with Cake; use Cake;

package Cake.Sync is
   type Spinlock is record
      Ticket  : U32 := 0 with Atomic;
      Serving : U32 := 0 with Atomic;
      Flags   : U64 := 0;
   end record;

   procedure Acquire (L : in out Spinlock);
   procedure Release (L : in out Spinlock);
   function  Held (L : Spinlock) return Boolean;
end Cake.Sync;
