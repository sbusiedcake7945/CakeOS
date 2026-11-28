TOOLS=$(pwd)/tools
USERLAND=$(pwd)
prog=$1
ld -T "$USERLAND/userland/user.ld" -nostdlib -o "$USERLAND/userland/obj/$prog" \
        "$USERLAND/userland/obj/crt0.o" "$USERLAND/userland/obj/$prog"
objcopy -O binary "$USERLAND/$prog" "$USERLAND/obj/$prog.bin"
"$TOOLS/mkcake" "$USERLAND/obj/$prog.bin" "$USERLAND/obj/$prog.cx" 0 16384
