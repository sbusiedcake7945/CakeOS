#include "cake/syscall.h"

#define ARGV_MAX 16
#define CHAIN_MAX 8
#define MAX_LINES 16

static char conf_buf[2048];
static char srv_buf[1024];
static char path_buf[96];
static const char *argv[ARGV_MAX + 1];

static char done_names[16][32];
static int done_n = 0;

static void put(const char *s) { cake_puts(s); }

static void putnum(long v)
{
    char b[24];
    int i = 0;
    if (v < 0) { put("-"); v = -v; }
    if (v == 0) { put("0"); return; }
    while (v > 0 && i < 23) { b[i++] = (char)('0' + (v % 10)); v /= 10; }
    while (i > 0) { char t[2]; t[0] = b[--i]; t[1] = 0; put(t); }
}

static char *trim(char *s)
{
    int n = 0;
    while (*s==' '||*s=='\t'||*s=='\r'||*s=='\n') s++;
    while (s[n]) n++;
    while (n > 0 && (s[n-1]==' '||s[n-1]=='\t'||s[n-1]=='\r'||s[n-1]=='\n')) s[--n] = 0;
    return s;
}

static int starts(const char *s, const char *p)
{
    int i = 0;
    while (p[i]) { if (s[i] != p[i]) return 0; i++; }
    return 1;
}

static void strip_comma(char *t)
{
    int n = 0;
    while (t[n]) n++;
    while (n > 0 && t[n-1] == ',') t[--n] = 0;
}

static int name_done(const char *n)
{
    for (int i = 0; i < done_n; i++) {
        int j = 0;
        while (done_names[i][j] && done_names[i][j] == n[j]) j++;
        if (done_names[i][j] == 0 && n[j] == 0) return 1;
    }
    return 0;
}

static void mark_done(const char *n)
{
    int j = 0;
    if (done_n >= 16) return;
    while (n[j] && j < 31) { done_names[done_n][j] = n[j]; j++; }
    done_names[done_n][j] = 0;
    done_n++;
}

static int tok_line(char *src, char **out, int max)
{
    int n = 0, i = 0;
    while (src[i] && n < max) {
        while (src[i]==' '||src[i]=='\t'||src[i]=='\n'||src[i]=='\r') i++;
        if (!src[i]) break;
        out[n++] = &src[i];
        while (src[i] && src[i]!=' ' && src[i]!='\t' && src[i]!='\n' && src[i]!='\r') i++;
        if (src[i]) src[i++] = 0;
        strip_comma(out[n-1]);
    }
    return n;
}

static int split_lines(char *s, char **out, int max)
{
    int n = 0, i = 0, start = 0;
    while (s[i] && n < max) {
        if (s[i] == '\n') {
            s[i] = 0;
            if (s[start]) out[n++] = &s[start];
            i++; start = i;
        } else i++;
    }
    if (n < max && s[start]) out[n++] = &s[start];
    return n;
}

static int split_comma(char *s, char **out, int max)
{
    int n = 0, i = 0, start = 0;
    while (s[i] && n < max) {
        if (s[i] == ',') {
            s[i] = 0;
            if (s[start]) out[n++] = &s[start];
            i++; start = i;
        } else i++;
    }
    if (n < max && s[start]) out[n++] = &s[start];
    return n;
}

static int split_chain(char *s, char **out, int max)
{
    int n = 0, i = 0, start = 0;
    while (s[i] && n < max) {
        if (s[i] == '&' && s[i+1] == '&') {
            s[i] = 0; s[i+1] = 0;
            if (s[start]) out[n++] = &s[start];
            i += 2; start = i;
        } else i++;
    }
    if (n < max && s[start]) out[n++] = &s[start];
    return n;
}

static long read_file(const char *path, char *buf, long max)
{
    long fd = cake_open(path, (unsigned long)cake_strlen(path));
    long n;
    if (fd < 0) return -1;
    n = cake_read(fd, buf, (unsigned long)(max - 1));
    cake_close(fd);
    if (n < 0) return -1;
    buf[n] = 0;
    return n;
}

static int run_one(char *seg)
{
    char *words[ARGV_MAX];
    int wn = tok_line(seg, words, ARGV_MAX);
    int i;
    if (wn == 0) return 0;
    for (i = 0; i < ARGV_MAX; i++) argv[i] = (i < wn) ? words[i] : 0;
    argv[wn] = 0;
    return (int)cake_exec(argv[0], (unsigned long)cake_strlen(argv[0]), argv);
}

static void run_service(const char *name, int depth)
{
    long n;
    char *lines[MAX_LINES];
    int ln, i, j, k;
    if (depth > 4 || name_done(name)) return;
    mark_done(name);
    j = 0; k = 0;
    {
        const char *pre = "/etc/init.d/";
        const char *suf = ".srv";
        while (pre[j] && k < 90) path_buf[k++] = pre[j++];
        j = 0;
        while (name[j] && k < 90) path_buf[k++] = name[j++];
        j = 0;
        while (suf[j] && k < 90) path_buf[k++] = suf[j++];
        path_buf[k] = 0;
    }
    n = read_file(path_buf, srv_buf, (long)sizeof srv_buf);
    if (n < 0) { put("init: cannot read srv: "); put(name); put("\n"); return; }
    ln = split_lines(srv_buf, lines, MAX_LINES);
    for (i = 0; i < ln; i++) {
        char *l = trim(lines[i]);
        if (!l[0] || l[0] == '#') continue;
        if (starts(l, "depends-on:")) {
            char *dlist[8];
            int dn = split_comma(l + 11, dlist, 8);
            for (k = 0; k < dn; k++) {
                char *d = trim(dlist[k]);
                strip_comma(d);
                if (d[0]) run_service(d, depth + 1);
            }
            continue;
        }
        if (starts(l, "run:")) {
            char *cmd = trim(l + 4);
            char *chain[CHAIN_MAX];
            int cn, ok = 1;
            cn = split_chain(cmd, chain, CHAIN_MAX);
            for (k = 0; k < cn && ok; k++) {
            	put("\e[32m[OK] \e[0m"); put(name); put("\n");
                int rc = run_one(chain[k]);
                if (rc != 0) {
                    ok = 0;
                    put("init: chain broken at command "); putnum(k + 1);
                    put(" code "); putnum(rc); put("\n");
                }
            }
            if (!ok) { put("init: service failed: "); put(name); put("\n"); return; }
            continue;
        }
    }
}

static int streq(const char *a, const char *b)
{
    while (*a && *b) { if (*a != *b) return 0; a++; b++; }
    return *a == *b;
}

static int split_colon(char *s, char **out, int max)
{
    int n = 0, i = 0, start = 0;
    while (s[i] && n < max) {
        if (s[i] == ':') {
            s[i] = 0;
            out[n++] = &s[start];
            i++; start = i;
        } else i++;
    }
    if (n < max) out[n++] = &s[start];
    return n;
}

int main(void)
{
    const char *login_path = "/bin/login.cx";
    const char *login_argv[] = {login_path, 0};
    long cn;
    long r;
    int i;

    put("\033[2J\033[H");
    put("init: reading /etc/init.conf\n");
    cn = read_file("/etc/init.conf", conf_buf, (long)sizeof conf_buf);
    if (cn < 0) {
        put("init: init.conf not found, skipping\n");
    } else {
        char *lines[MAX_LINES];
        int ln = split_lines(conf_buf, lines, MAX_LINES);
        put("init: "); putnum(ln); put(" service found\n");
        for (i = 0; i < ln; i++) {
            char *f[3];
            int fn;
            char *l = trim(lines[i]);
            if (!l[0] || l[0] == '#') continue;
            fn = split_colon(l, f, 3);
            if (fn < 1) continue;
            if (fn >= 2 && !(streq(f[1], "active") || streq(f[1], "yes") || streq(f[1], "1")))
                continue;
            if (fn >= 3 && !(streq(f[2], "*") || streq(f[2], "3")))
                continue;
            run_service(trim(f[0]), 0);
        }
    }
    for (;;) {
        if (run_one((char *)login_path) != 0) {
            cake_sys3(27, 100, 0, 0);
        }
    }
}
