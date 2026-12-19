#include "cake/syscall.h"

static inline long sh_pipe(long *f) { return cake_sys3(22, (long)f, 0, 0); }
static inline long sh_dup2(long o, long n) { return cake_sys3(33, o, n, 0); }
static inline long sh_lseek(long f, long o, long w) { return cake_sys3(23, f, o, w); }
static inline long sh_chdir(const char *p, unsigned long l) { return cake_sys3(17, (long)p, (long)l, 0); }
static inline long sh_unlink(const char *p, unsigned long l) { return cake_sys3(14, (long)p, (long)l, 0); }
static inline long sh_create(const char *p, unsigned long l) { return cake_sys3(13, (long)p, (long)l, 0); }

#define MAXARGS 16
#define MAXCMDS 8

static char hist[16][256];
static int hist_n = 0;

static void putstr(const char *s) { cake_write(1, s, cake_strlen(s)); }
static void pch(char c){ char s[2]; s[0]=c; s[1]=0; putstr(s); }

static void erase_line(int len)
{
    for (int i = 0; i < len; i++) putstr("\b \b");
}

static void rl_paint(char *buf, long len, long cur, const char *prompt, long *shown)
{
    long sh = *shown;
    long occ = sh > len ? sh : len;
    long i;
    putstr("\r");
    putstr(prompt);
    cake_write(1, buf, len);
    for (i = len; i < sh; i++) pch(' ');
    for (i = 0; i < occ - cur; i++) putstr("\033[D");
    *shown = len;
}

static long read_line(char *buf, long max, const char *prompt)
{
    long len = 0, cur = 0, shown = 0;
    long nlen, ncur;
    int hidx = hist_n;
    char saved[256];
    long saved_len = 0;

    putstr(prompt);

    for (;;) {
        unsigned char c;
        long rr = cake_read(0, &c, 1);
        if (rr == 0) return -1;
        if (rr != 1) continue;

        nlen = len; ncur = cur;

        if (c == 13 || c == 10) {
            rl_paint(buf, nlen, nlen, prompt, &shown);
            putstr("\n");
            buf[nlen] = 0;
            if (nlen > 0) {
                for (long i = 0; i < nlen; i++) hist[hist_n % 16][i] = buf[i];
                hist[hist_n % 16][nlen] = 0;
                hist_n++;
            }
            return nlen;
        }
        if (c == 4) return -1;

        if (c == 8) {
            if (cur > 0) {
                for (long i = cur; i < len; i++) buf[i - 1] = buf[i];
                nlen = len - 1; ncur = cur - 1;
            }
        } else if (c == 0x80 || c == 0x81) {
            if (hidx == hist_n) {
                saved_len = len;
                for (long i = 0; i < len; i++) saved[i] = buf[i];
            }
            int nh = hidx;
            if (c == 0x80) { if (nh > 0 && nh > hist_n - 16) nh--; }
            else { if (nh < hist_n) nh++; }
            if (nh != hidx) {
                hidx = nh;
                if (hidx == hist_n) {
                    nlen = saved_len;
                    for (long i = 0; i < nlen; i++) buf[i] = saved[i];
                } else {
                    nlen = (long)cake_strlen(hist[hidx % 16]);
                    for (long i = 0; i < nlen; i++) buf[i] = hist[hidx % 16][i];
                }
                ncur = nlen;
            }
        } else if (c == 0x82) {
            if (cur > 0) ncur = cur - 1;
        } else if (c == 0x83) {
            if (cur < len) ncur = cur + 1;
        } else if (c >= 32 && c < 127 && len < max - 1) {
            for (long i = len; i > cur; i--) buf[i] = buf[i - 1];
            buf[cur] = (char)c;
            nlen = len + 1; ncur = cur + 1;
        } else {
            continue;
        }

        rl_paint(buf, nlen, ncur, prompt, &shown);
        len = nlen; cur = ncur;
    }
}

struct cmd {
    char *argv[MAXARGS];
    int argc;
    char *infile;
    char *outfile;
    int append;
    char path[64];
};

static void init_cmd(struct cmd *c)
{
    for (int i = 0; i < MAXARGS; i++) c->argv[i] = 0;
    c->argc = 0; c->infile = 0; c->outfile = 0; c->append = 0; c->path[0] = 0;
}

static void trim(char *s)
{
    int i = 0, j = 0;
    while (s[i]==' '||s[i]=='\t') i++;
    while (s[i]) s[j++] = s[i++];
    s[j] = 0;
    while (j > 0 && (s[j-1]==' '||s[j-1]=='\t'||s[j-1]=='\n'||s[j-1]=='\r'))
        s[--j] = 0;
}

static int streq(const char *a, const char *b)
{
    while (*a && *b) { if (*a != *b) return 0; a++; b++; }
    return *a == *b;
}

static void build_path(char *out, const char *cmd)
{
    int i = 0, j = 0;
    const char *p = "/bin/", *s = ".cx";
    while (p[j]) out[i++] = p[j++];
    j = 0; while (cmd[j]) out[i++] = cmd[j++];
    j = 0; while (s[j]) out[i++] = s[j++];
    out[i] = 0;
}

static void add_spaces(char *src, char *dst)
{
    int i = 0, j = 0;
    while (src[i]) {
        if (src[i]=='|' || src[i]=='<' || src[i]=='>' || src[i]=='&') {
            dst[j++] = ' ';
            dst[j++] = src[i];
            if (src[i]=='>' && src[i+1]=='>') { dst[j++] = '>'; i++; }
            dst[j++] = ' ';
            i++;
        } else {
            dst[j++] = src[i++];
        }
    }
    dst[j] = 0;
}

static int split_words(char *line, char **words, int max)
{
    int n = 0, i = 0;
    while (line[i] && n < max) {
        while (line[i]==' '||line[i]=='\t') i++;
        if (!line[i]) break;
        words[n++] = &line[i];
        while (line[i] && line[i]!=' ' && line[i]!='\t') i++;
        if (line[i]) { line[i] = 0; i++; }
    }
    return n;
}

static void run_cmd(struct cmd *c, int in_ov, int out_ov, int bg)
{
    sh_dup2(13, 0);
    sh_dup2(14, 1);
    sh_dup2(15, 2);

    if (in_ov >= 0) {
        sh_dup2(in_ov, 0);
    } else if (c->infile) {
        long fd = cake_open(c->infile, cake_strlen(c->infile));
        if (fd >= 0) { sh_dup2(fd, 0); cake_close(fd); }
    }

    if (out_ov >= 0) {
        sh_dup2(out_ov, 1);
    } else if (c->outfile) {
        if (!c->append) sh_unlink(c->outfile, cake_strlen(c->outfile));
        sh_create(c->outfile, cake_strlen(c->outfile));
        long fd = cake_open(c->outfile, cake_strlen(c->outfile));
        if (fd >= 0) {
            if (c->append) sh_lseek(fd, 0, 2);
            sh_dup2(fd, 1);
            cake_close(fd);
        }
    }

    build_path(c->path, c->argv[0]);
    c->argv[0] = c->path;
    if (bg)
        cake_sys3(28, (long)c->path, (long)cake_strlen(c->path), (long)c->argv);
    else
        cake_exec(c->path, cake_strlen(c->path), (const char **)c->argv);
}

int main(void)
{
    char line[256], spaced[512], cwd[96], pr[128];
    char *toks[64];
    struct cmd cmds[MAXCMDS];

    cake_sys3(43, 1, 0, 0);
    cake_sys3(42, 0, 0, 0);
    sh_dup2(0, 13);
    sh_dup2(1, 14);
    sh_dup2(2, 15);

    for (;;) {
        cake_getcwd(cwd, 96);
        int pj = 0;
        for (int ci = 0; cwd[ci] && pj < 120; ci++) pr[pj++] = cwd[ci];
        pr[pj++] = ' '; pr[pj++] = '%'; pr[pj++] = ' '; pr[pj] = 0;
        long n = read_line(line, 255, pr);
        if (n < 0) break;
        cake_sys3(43, 0, 0, 0);
        cake_sys3(42, 1, 0, 0);
        if (n == 0) continue;
        line[n] = 0;
        trim(line);
        if (!line[0]) continue;

        add_spaces(line, spaced);
        int ntok = split_words(spaced, toks, 64);
        if (ntok == 0) continue;
        int bg = 0;
        if (ntok > 0 && streq(toks[ntok-1], "&")) { bg = 1; ntok--; }
        if (ntok == 0) continue;

        if (streq(toks[0], "exit")) {
            cake_puts("bye\n");
            cake_sys3(43, 0, 0, 0);
            cake_sys3(42, 1, 0, 0);
            return 0;
        }
        if (streq(toks[0], "cd")) {
            const char *t = (ntok > 1) ? toks[1] : "/";
            if (sh_chdir(t, cake_strlen(t)) < 0) {
                cake_puts("cd: no such directory: ");
                cake_puts(t);
                cake_puts("\n");
            }
            continue;
        }
        if (streq(toks[0], "wait")) {
            while (cake_sys3(29, 0, 0, 0) != 0) { }
            continue;
        }
        if (streq(toks[0], "help")) {
            cake_puts("commands: cd ls cat echo pwd mkdir touch rm edit cakefetch ps tick wait\n");
            cake_puts("operators: | > >> < &\n");
            continue;
        }

        int ncmd = 1;
        for (int i = 0; i < MAXCMDS; i++) init_cmd(&cmds[i]);
        struct cmd *c = &cmds[0];
        int i = 0;
        while (i < ntok) {
            char *t = toks[i];
            if (streq(t, "|")) {
                if (ncmd < MAXCMDS) { ncmd++; c = &cmds[ncmd-1]; }
                i++;
            } else if (streq(t, "<")) {
                i++;
                if (i < ntok) c->infile = toks[i];
                i++;
            } else if (streq(t, ">")) {
                i++;
                if (i < ntok) { c->outfile = toks[i]; c->append = 0; }
                i++;
            } else if (streq(t, ">>")) {
                i++;
                if (i < ntok) { c->outfile = toks[i]; c->append = 1; }
                i++;
            } else {
                if (c->argc < MAXARGS-1) c->argv[c->argc++] = t;
                i++;
            }
        }

                if (ncmd == 1) {
            run_cmd(&cmds[0], -1, -1, bg);
        } else {
            int prev_read = -1;
            for (int s = 0; s < ncmd; s++) {
                int pipe_wr = -1;
                int next_read = -1;
                if (s < ncmd - 1) {
                    long p[2];
                    sh_pipe(p);
                    next_read = (int)p[0];
                    pipe_wr = (int)p[1];
                }
                run_cmd(&cmds[s], prev_read, pipe_wr, 0);
                if (pipe_wr >= 0) cake_close(pipe_wr);
                if (prev_read >= 0) cake_close(prev_read);
                prev_read = next_read;
            }
            if (prev_read >= 0) cake_close(prev_read);
        }
        sh_dup2(13, 0);
        sh_dup2(14, 1);
        sh_dup2(15, 2);
    }
    return 0;
}
