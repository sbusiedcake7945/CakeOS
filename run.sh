#!/bin/sh
qemu-system-x86_64 \
    -cdrom cake.iso \
    -drive file=ext4.img,format=raw,if=ide,index=0 \
    -boot d \
    -serial file:serial.log \
    -monitor unix:/tmp/qemu-mon,server,nowait \
    -m 512M \
    -no-reboot \
    -no-shutdown \
    -k en-us

echo -e "\n\n" >> serial.log
