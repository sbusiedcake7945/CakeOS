#!/bin/sh
set -eu

img=${1:-/tmp/cake.img}
size=${2:-2G}
mnt=${3:-/tmp/cakemnt}
loop=

cleanup() {
    if [ -n "$loop" ]; then
        doas umount "$mnt" 2>/dev/null || true
        doas losetup -d "$loop" 2>/dev/null || true
    fi
}

trap cleanup EXIT INT TERM

rm -f "$img"
qemu-img create -f raw "$img" "$size"

loop=$(doas losetup -fP --show "$img")

doas fdisk "$loop" <<-FDISK
o
n
p
1


a
1
w
FDISK

doas partprobe "$loop" 2>/dev/null || true
sleep 1

part="${loop}p1"
if [ ! -b "$part" ]; then
    part="${loop}1"
fi

doas mkfs.ext4 -L CAKE "$part"
doas mkdir -p "$mnt"
doas mount "$part" "$mnt"

doas mkdir -p "$mnt/boot/limine"
doas cp kernel/cake.elf "$mnt/boot/cake.elf"
doas cp iso_root/boot/limine/limine-bios.sys "$mnt/boot/limine/limine-bios.sys"
doas cp iso_root/boot/limine/limine.conf "$mnt/boot/limine/limine.conf"

doas sync
doas umount "$mnt"
doas losetup -d "$loop"
loop=

doas limine bios-install "$img"

doas fdisk -l "$img"
