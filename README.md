# CakeOS

![logo](images/logo.png)

## whats CakeOS?

CakeOS is an Operating System that's written in ada. CakeOS's userspace is written in C but the kernel is fully written in ada
CakeOS uses .cx(Cake eXecutable) as executable file extension
CakeOS doesn't uses ELF format it uses CAKE format which uses `CAKEXE01` magic byte

## kernel panic/exception

we don't call it **kernel panic** actually we call it **exception**

Q: what is **exception**?
A: **exception** is CakeOS version of **kernel panic**.
Q: how can I know when I got **exception**?
A: your screen turns red and it says `exception` it means theres an error.

## recommended specs

I recommend 512MiB RAM, 8MiB disk and thats it

## minimum specs

minimum is 12MiB RAM and 8MiB disk

it only runs on 8MiB disk thats the requirement I didnt test it on lower or higher disk spaces

# how to compile it

## requirements
**gprbuild**, **gnat**, **clang**, **qemu**, **qemu-system-x86_64**, **xorriso**, **limine**, **e2fsprogs**, **e2fsprogs-extra**, **gcc**, **python**

## compile and run

```sh
cd cakeos && ./build.sh && ./run.sh
```

thats it just that yeah its easy to compile it tooks around 6 seconds to compile

# images
## cakefetch

![cakefetch](images/cakefetch.png)

a tool that looks like fastfetch

## free

![free](images/free.png)
