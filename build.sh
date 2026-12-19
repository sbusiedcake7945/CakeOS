#!/bin/sh
set -e

cd "$(dirname "$0")"

TOP=$(pwd)
KERNEL=$TOP/kernel
SYSROOT=$TOP/sysroot
TOOLS=$TOP/tools
USERLAND=$TOP/userland

(cd "$TOOLS" && gnatmake -O2 genstubs.adb mkcake.adb bin2ada.adb mkinitrd.adb >/dev/null)

(cd "$KERNEL" && "$TOOLS/genstubs")

mkdir -p "$USERLAND/obj" "$KERNEL/obj"

CFLAGS="-O2 -ffreestanding -fno-pie -fno-stack-protector -mcmodel=large \
-mgeneral-regs-only -mno-red-zone -fno-asynchronous-unwind-tables -I$USERLAND"

clang -c $CFLAGS -o "$USERLAND/obj/crt0.o" "$USERLAND/crt0.S"

for prog in init sh cat echo pwd hello ls cakefetch mkdir touch rm edit ps tick kill free cp mv wc head tail uptime id chmod chown permtest whoami login uname clear du evtest devinfo fbtest reboot shutdown; do
    clang -c $CFLAGS -o "$USERLAND/obj/$prog.o" "$USERLAND/$prog.c"
    ld -T "$USERLAND/user.ld" -nostdlib -o "$USERLAND/obj/$prog.elf" \
        "$USERLAND/obj/crt0.o" "$USERLAND/obj/$prog.o"
    objcopy -O binary "$USERLAND/obj/$prog.elf" "$USERLAND/obj/$prog.bin"
    "$TOOLS/mkcake" "$USERLAND/obj/$prog.bin" "$USERLAND/obj/$prog.cx" 0 16384
done

mkdir -p "$SYSROOT/bin" "$SYSROOT/sbin" "$SYSROOT/etc" "$SYSROOT/lib" "$SYSROOT/dev" "$SYSROOT/tmp" "$SYSROOT/var" "$SYSROOT/home/cake"
cp $USERLAND/obj/*.cx sysroot/bin
chmod 755 "$SYSROOT"/bin/*.cx
echo "cakeOS 0.1" > "$SYSROOT/etc/motd"
echo "cakeos" > "$SYSROOT/etc/hostname"
printf 'root:x:0:0:/:/bin/sh.cx\ncake:x:1000:1000:/home/cake:/bin/sh.cx\n' > "$SYSROOT/etc/passwd"
chmod 644 "$SYSROOT/etc/passwd" "$SYSROOT/etc/motd"
python3 - "$SYSROOT/etc/shadow" <<'PYEOF'
import hashlib, os, sys
def cake_hash(pw, salt, rounds):
    h = hashlib.sha256(salt + pw).digest()
    for _ in range(rounds):
        h = hashlib.sha256(h).digest()
    return h.hex()
rounds = 5000
salt = os.urandom(16)
cake_h = cake_hash(b"1234", salt, rounds)
with open(sys.argv[1], "w") as f:
    f.write("root:\n")
    f.write("cake:$cake$" + str(rounds) + "$" + salt.hex() + "$" + cake_h + "\n")
PYEOF
chmod 600 "$SYSROOT/etc/shadow"
chmod 1777 "$SYSROOT/tmp"
chown 1000:1000 "$SYSROOT/home/cake"
chmod 755 "$SYSROOT/home/cake"
make_ext4() {
    kb=$(du -sk "$SYSROOT" | cut -f1)
    mb=$(( kb / 1024 + 2 ))
    if [ "$mb" -lt 4 ]; then mb=4; fi
    dd if=/dev/zero of=ext4.img bs=1M count=$mb status=none
    mke2fs -q -t ext4 -b 4096 -O ^has_journal,^metadata_csum,^dir_index,^64bit -d "$SYSROOT" ext4.img
}

if [ ! -f ext4.img ]; then
    make_ext4
elif command -v debugfs >/dev/null 2>&1; then
    for f in "$SYSROOT"/bin/*.cx; do
        b=${f##*/}
        debugfs -w -R "rm /bin/$b" ext4.img >/dev/null 2>&1 || true
        debugfs -w -R "write $f /bin/$b" ext4.img >/dev/null
    done
    debugfs -w -R "mkdir /etc/init.d" ext4.img >/dev/null 2>&1 || true
    debugfs -w -R "rm /etc/init.conf" ext4.img >/dev/null 2>&1 || true
    debugfs -w -R "write $SYSROOT/etc/init.conf /etc/init.conf" ext4.img >/dev/null 2>&1 || true
    for f in "$SYSROOT"/etc/init.d/*.srv; do
        [ -e "$f" ] || continue
        b=${f##*/}
        debugfs -w -R "rm /etc/init.d/$b" ext4.img >/dev/null 2>&1 || true
        debugfs -w -R "write $f /etc/init.d/$b" ext4.img >/dev/null
    done
else
    make_ext4
fi
if [ -f ext4.img ] && command -v debugfs >/dev/null 2>&1; then
    for spec in "/etc/passwd 0 0 0100644" "/etc/shadow 0 0 0100600"; do
        set -- $spec
        debugfs -w -R "set_inode_field $1 uid $2" ext4.img >/dev/null 2>&1 || true
        debugfs -w -R "set_inode_field $1 gid $3" ext4.img >/dev/null 2>&1 || true
        debugfs -w -R "set_inode_field $1 mode $4" ext4.img >/dev/null 2>&1 || true
    done
fi

"$TOOLS/bin2ada" "$USERLAND/obj/init.cx" "$KERNEL/src/cake-user_blob.ads" Cake.User_Blob

rm -rf "$KERNEL/obj" "$KERNEL/cake.elf"
mkdir -p "$KERNEL/obj"
(cd "$KERNEL" && gprbuild -P cake_kernel.gpr -c -p)
(cd "$KERNEL" && gcc -c -mno-red-zone -mcmodel=kernel -ffreestanding -fno-pie -o obj/stubs.o stubs.S)
(cd "$KERNEL" && ld -T cake.ld -static -no-pie --gc-sections -z max-page-size=0x1000 -o cake.elf obj/*.o)

cp "$KERNEL/cake.elf" iso_root/boot/cake.elf
mkdir -p iso_root/EFI/BOOT
cp /usr/share/limine/BOOTX64.EFI iso_root/EFI/BOOT/BOOTX64.EFI

xorriso -as mkisofs -b boot/limine/limine-bios-cd.bin \
  -no-emul-boot -boot-load-size 4 -boot-info-table \
  --efi-boot boot/limine/limine-uefi-cd.bin \
  -efi-boot-part --efi-boot-image --protective-msdos-label \
  iso_root -o cake.iso >xorriso.log 2>&1

limine bios-install cake.iso >/dev/null
echo "OK: cake.iso hazir"
