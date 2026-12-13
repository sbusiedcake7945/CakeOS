#include "cake/syscall.h"

static char ob[64];
static int op = 0;
static unsigned char mbr[512];

static void flush(void)
{
    ob[op] = 0;
    cake_puts(ob);
    op = 0;
}

static void putc_(char c)
{
    if (op < 63) ob[op++] = c;
}

static void putu(unsigned long v)
{
    char t[32];
    int n = 0;
    if (v == 0) {
        putc_('0');
        return;
    }
    while (v) {
        t[n++] = '0' + (int)(v % 10);
        v /= 10;
    }
    while (n) putc_(t[--n]);
}

static int slen(const char *s)
{
    int n = 0;
    while (s[n]) n++;
    return n;
}

static unsigned long ld32(const unsigned char *p)
{
    return (unsigned long)p[0] | ((unsigned long)p[1] << 8)
         | ((unsigned long)p[2] << 16) | ((unsigned long)p[3] << 24);
}

static void st32(unsigned char *p, unsigned long v)
{
    p[0] = (unsigned char)(v & 0xFF);
    p[1] = (unsigned char)((v >> 8) & 0xFF);
    p[2] = (unsigned char)((v >> 16) & 0xFF);
    p[3] = (unsigned char)((v >> 24) & 0xFF);
}

static unsigned long unum(const char *s)
{
    unsigned long v = 0;
    int hex = 0;
    if (s[0] == '0' && (s[1] == 'x' || s[1] == 'X')) {
        hex = 1;
        s += 2;
    }
    while (*s) {
        if (*s >= '0' && *s <= '9') v = v * (hex ? 16 : 10) + (unsigned long)(*s - '0');
        else if (hex && *s >= 'a' && *s <= 'f') v = v * 16 + (unsigned long)(*s - 'a' + 10);
        else if (hex && *s >= 'A' && *s <= 'F') v = v * 16 + (unsigned long)(*s - 'A' + 10);
        else break;
        s++;
    }
    return v;
}

static long load_mbr(const char *dev)
{
    long fd, r;
    fd = cake_open(dev, slen(dev));
    if (fd < 0) return -1;
    r = cake_read(fd, mbr, 512);
    cake_close(fd);
    if (r < 512) return -1;
    return 0;
}

static long save_mbr(const char *dev)
{
    long fd, r;
    fd = cake_open_w(dev, slen(dev));
    if (fd < 0) return -1;
    r = cake_write(fd, mbr, 512);
    cake_close(fd);
    if (r != 512) return -1;
    return 0;
}

static void type_name(unsigned char id)
{
    if (id == 0) cake_puts("Empty");
    else if (id == 0x83) cake_puts("Linux");
    else if (id == 0x0b) cake_puts("W95 FAT32");
    else if (id == 0x0c) cake_puts("W95 FAT32 LBA");
    else if (id == 0x07) cake_puts("HPFS/NTFS/exFAT");
    else if (id == 0x05) cake_puts("Extended");
    else cake_puts("Unknown");
}

static void print_table(void)
{
    int i;
    cake_puts("Number Boot Start Sector  Num Sectors  Id System\n");
    for (i = 0; i < 4; i++) {
        unsigned char *e = mbr + 446 + i * 16;
        if (e[4] == 0 && ld32(e + 8) == 0 && ld32(e + 12) == 0) continue;
        putc_(' ');
        putc_((char)('0' + i));
        putc_(' ');
        putc_((e[0] & 0x80) ? '*' : ' ');
        putc_(' ');
        putu(ld32(e + 8));
        putc_(' ');
        putu(ld32(e + 12));
        putc_(' ');
        putu((unsigned long)e[4]);
        putc_(' ');
        flush();
        type_name(e[4]);
        cake_puts("\n");
    }
}

static void err(const char *m, const char *d)
{
    cake_puts("fdisk: ");
    cake_puts(m);
    if (d) {
        cake_puts(" ");
        cake_puts(d);
    }
    cake_puts("\n");
}

int main(int argc, char **argv)
{
    const char *dev = 0;
    const char *mode = 0;
    long i;
    int num;
    unsigned long start, size, id;

    for (i = 1; i < argc; i++) {
        if (argv[i][0] == '-') {
            mode = argv[i] + 1;
        } else if (!dev) {
            dev = argv[i];
        }
    }

    if (!dev || !mode) {
        cake_puts("Usage: fdisk -l dev | -o dev | -a dev N START SIZE ID | -d dev N | -p dev\n");
        return 1;
    }

    if (mode[0] == 'l' || mode[0] == 'p') {
        if (load_mbr(dev) < 0) {
            err("cannot read", dev);
            return 1;
        }
        cake_puts("Disk ");
        cake_puts(dev);
        cake_puts(": ");
        if (mbr[510] == 0x55 && mbr[511] == 0xAA) {
            cake_puts("MBR signature ok\n");
            print_table();
        } else {
            cake_puts("no valid partition table (raw filesystem image?)\n");
        }
        return 0;
    }

    if (mode[0] == 'o') {
        int k;
        for (k = 0; k < 512; k++) mbr[k] = 0;
        mbr[510] = 0x55;
        mbr[511] = 0xAA;
        if (save_mbr(dev) < 0) {
            err("cannot write", dev);
            return 1;
        }
        cake_puts("Created new empty DOS partition table on ");
        cake_puts(dev);
        cake_puts("\n");
        return 0;
    }

    if (mode[0] == 'a') {
        unsigned char *e;
        if (argc < 7) {
            err("need N START SIZE ID", 0);
            return 1;
        }
        if (load_mbr(dev) < 0) {
            err("cannot read", dev);
            return 1;
        }
        num = (int)unum(argv[3]);
        start = unum(argv[4]);
        size = unum(argv[5]);
        id = unum(argv[6]);
        if (num < 1 || num > 4) {
            err("bad partition number", 0);
            return 1;
        }
        e = mbr + 446 + (num - 1) * 16;
        e[0] = 0x00;
        e[1] = 0xFE;
        e[2] = 0xFF;
        e[3] = 0xFF;
        e[4] = (unsigned char)id;
        e[5] = 0xFE;
        e[6] = 0xFF;
        e[7] = 0xFF;
        st32(e + 8, start);
        st32(e + 12, size);
        if (save_mbr(dev) < 0) {
            err("cannot write", dev);
            return 1;
        }
        cake_puts("Partition ");
        putu((unsigned long)num);
        flush();
        cake_puts(" added on ");
        cake_puts(dev);
        cake_puts("\n");
        return 0;
    }

    if (mode[0] == 'd') {
        unsigned char *e;
        int k;
        if (argc < 4) {
            err("need N", 0);
            return 1;
        }
        if (load_mbr(dev) < 0) {
            err("cannot read", dev);
            return 1;
        }
        num = (int)unum(argv[3]);
        if (num < 1 || num > 4) {
            err("bad partition number", 0);
            return 1;
        }
        e = mbr + 446 + (num - 1) * 16;
        for (k = 0; k < 16; k++) e[k] = 0;
        if (save_mbr(dev) < 0) {
            err("cannot write", dev);
            return 1;
        }
        cake_puts("Partition ");
        putu((unsigned long)num);
        cake_puts(" deleted on ");
        cake_puts(dev);
        cake_puts("\n");
        return 0;
    }

    err("unknown mode", mode);
    return 1;
}
