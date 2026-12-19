#include "cake/syscall.h"

static inline long cake_setuid(long u) { return cake_sys3(36, u, 0, 0); }
static inline long cake_setgid(long g) { return cake_sys3(37, g, 0, 0); }
static inline long cake_chdir(const char *p, long l) { return cake_sys3(17, (long)p, (long)l, 0); }
static inline long cake_pw_verify(const char *pw, const char *setting) { return cake_sys3(41, (long)pw, (long)setting, 0); }
static inline long cake_setecho(long on) { return cake_sys3(42, on, 0, 0); }

static long str_len(const char *s) { long n = 0; while (s[n]) n++; return n; }
static void copy_str(char *d, const char *s) { long i = 0; while (s[i]) { d[i] = s[i]; i++; } d[i] = 0; }
static long parse_num(const char *s) { long v = 0; while (*s >= '0' && *s <= '9') { v = v * 10 + (*s - '0'); s++; } return v; }
static inline long cake_setraw(long on) { return cake_sys3(43, on, 0, 0); }
static void put_dec(unsigned long v)
{
    char b[24];
    int n = 0;
    if (v == 0) { cake_puts("0"); return; }
    while (v) { b[n++] = '0' + (v % 10); v /= 10; }
    while (n) { char c[2] = { b[--n], 0 }; cake_puts(c); }
}

static char pwbuf[2048];
static char home[64];
static char shellp[64];
static char hashbuf[160];

static int find_user(const char *name, long namelen, long *uid, long *gid)
{
    long fd = cake_open("/etc/passwd", 11);
    if (fd < 0) return 0;
    long n = cake_read(fd, pwbuf, 2047);
    cake_close(fd);
    if (n <= 0) return 0;
    pwbuf[n] = 0;
    long i = 0;
    while (i < n) {
        long start = i;
        while (i < n && pwbuf[i] != '\n') i++;
        long end = i;
        if (i < n) i++;
        if (end == start) continue;
        pwbuf[end] = 0;
        char *f[6];
        long fi = 0;
        f[fi++] = &pwbuf[start];
        long j = start;
        while (j < end && fi < 6) {
            if (pwbuf[j] == ':') { pwbuf[j] = 0; f[fi++] = &pwbuf[j + 1]; }
            j++;
        }
        if (fi >= 4) {
            long fl = str_len(f[0]);
            int match = (fl == namelen);
            if (match) {
                for (long k = 0; k < namelen; k++)
                    if (f[0][k] != name[k]) { match = 0; break; }
            }
            if (match) {
                *uid = parse_num(f[2]);
                *gid = parse_num(f[3]);
                if (fi > 4) copy_str(home, f[4]); else copy_str(home, "/");
                if (fi > 5) copy_str(shellp, f[5]); else copy_str(shellp, "/bin/sh.cx");
                return 1;
            }
        }
    }
    return 0;
}

static void find_shadow(const char *name, long namelen)
{
    hashbuf[0] = 0;
    long fd = cake_open("/etc/shadow", 11);
    if (fd < 0) return;
    long n = cake_read(fd, pwbuf, 2047);
    cake_close(fd);
    if (n <= 0) return;
    pwbuf[n] = 0;
    long i = 0;
    while (i < n) {
        long start = i;
        while (i < n && pwbuf[i] != '\n') i++;
        long end = i;
        if (i < n) i++;
        if (end == start) continue;
        pwbuf[end] = 0;
        char *uname = &pwbuf[start];
        char *colon = uname;
        while (*colon && *colon != ':') colon++;
        if (*colon != ':') continue;
        *colon = 0;
        char *hash = colon + 1;
        long ul = str_len(uname);
        if (ul == namelen) {
            int match = 1;
            for (long k = 0; k < namelen; k++)
                if (uname[k] != name[k]) { match = 0; break; }
            if (match) { copy_str(hashbuf, hash); return; }
        }
    }
}

int main(void)
{
    char name[64];
    cake_setraw(0);
    cake_setecho(1);
    for (;;) {
        cake_puts("cakeOS login: ");
        long n = cake_read(0, name, 63);
        if (n <= 0) continue;
        while (n > 0 && (name[n-1] == '\n' || name[n-1] == '\r')) n--;
        name[n] = 0;
        if (n == 0) continue;

        long uid = 0, gid = 0;
        if (find_user(name, n, &uid, &gid)) {
            find_shadow(name, n);
            if (hashbuf[0] != 0) {
                char pinput[128];
                cake_puts("Password: ");
                cake_setecho(0);
                long pn = cake_read(0, pinput, 127);
                cake_setecho(1);
                while (pn > 0 && (pinput[pn-1] == '\n' || pinput[pn-1] == '\r')) pn--;
                pinput[pn] = 0;
                if (cake_pw_verify(pinput, hashbuf) != 1) {
                    cake_puts("wrong password\n");
                    continue;
                }
            }
            cake_setgid(gid);
            cake_setuid(uid);
            cake_chdir(home, str_len(home));
            cake_puts("welcome ");
            cake_puts(name);
            cake_puts("\n");
            const char *argv[2];
            argv[0] = shellp;
            argv[1] = 0;
            cake_exec(shellp, str_len(shellp), argv);
            cake_puts("session closed\n");
            return 0;
        } else {
            cake_puts("no such user: ");
            cake_puts(name);
            cake_puts("\n");
        }
    }
    return 0;
}
