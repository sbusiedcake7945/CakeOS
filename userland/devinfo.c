#include "cake/syscall.h"

static inline long cake_ioctl(long fd, long cmd, void *arg)
{
    return cake_sys3(16, fd, cmd, (long)arg);
}

static void putstr(const char *s) { cake_write(1, s, cake_strlen(s)); }

static void dec(unsigned long v)
{
    char b[24];
    int n = 0;
    if (v == 0) { putstr("0"); return; }
    while (v) { b[n++] = '0' + (v % 10); v /= 10; }
    while (n) { char c[2] = { b[--n], 0 }; putstr(c); }
}

int main(void)
{
    unsigned short ws[4];
    unsigned int fb[4];
    long fd;
    fd = cake_open("/dev/tty", 8);
    if (fd < 0) { putstr("devinfo: cannot open /dev/tty\n"); return 1; }
    if (cake_ioctl(fd, 0x5413, ws) < 0) { putstr("devinfo: TIOCGWINSZ failed\n"); return 1; }
    putstr("tty rows="); dec(ws[0]); putstr(" cols="); dec(ws[1]); putstr("\n");
    cake_close(fd);
    fd = cake_open("/dev/fb0", 8);
    if (fd < 0) { putstr("devinfo: cannot open /dev/fb0\n"); return 1; }
    if (cake_ioctl(fd, 0x4600, fb) < 0) { putstr("devinfo: FBIOGET_VSCREENINFO failed\n"); return 1; }
    putstr("fb xres="); dec(fb[0]); putstr(" yres="); dec(fb[1]);
    putstr(" bpp="); dec(fb[2]); putstr(" pitch="); dec(fb[3]); putstr("\n");
    cake_close(fd);
    return 0;
}
