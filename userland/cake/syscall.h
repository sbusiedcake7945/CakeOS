#ifndef CAKE_SYSCALL_H
#define CAKE_SYSCALL_H

static inline long cake_sys3(long n, long a, long b, long c)
{
    long r;
    __asm__ volatile("int $0x80"
                     : "=a"(r)
                     : "a"(n), "D"(a), "S"(b), "d"(c)
                     : "memory");
    return r;
}

static inline long cake_write(int fd, const void *buf, unsigned long len)
{
    return cake_sys3(1, fd, (long)buf, (long)len);
}

static inline int cake_open(const char *name, unsigned long name_len)
{
    long r;
    __asm__ volatile("int $0x80" : "=a"(r) : "a"(2), "D"(name), "S"(name_len));
    return (int)r;
}

static inline long cake_read(int fd, void *buf, unsigned long len)
{
    long ret;
    __asm__ volatile("int $0x80"
                     : "=a"(ret)
                     : "a"(3), "D"((long)fd), "S"(buf), "d"(len)
                     : "memory");
    return ret;
}

static inline int cake_close(int fd)
{
    long r;
    __asm__ volatile("int $0x80" : "=a"(r) : "a"(4), "D"(fd));
    return (int)r;
}

static inline long cake_exec(const char *name, unsigned long name_len, const char **argv)
{
    long r;
    __asm__ volatile("int $0x80" : "=a"(r) : "a"(7), "D"(name), "S"(name_len), "d"(argv));
    return r;
}

static inline long cake_getcwd(char *buf, unsigned long size)
{
    long r;
    __asm__ volatile("int $0x80" : "=a"(r) : "a"(9), "D"(buf), "S"(size));
    return r;
}

static inline void cake_exit(int code)
{
    cake_sys3(60, code, 0, 0);
    for (;;) {}
}

static inline unsigned long cake_strlen(const char *s)
{
    unsigned long n = 0;
    while (s[n]) n++;
    return n;
}

static inline void cake_puts(const char *s)
{
    cake_write(1, s, cake_strlen(s));
}

static inline void *cake_memcpy(void *dst, const void *src, unsigned long n)
{
    char *d = dst;
    const char *s = src;
    while (n--) *d++ = *s++;
    return dst;
}

static inline long cake_pipe(long *fds)
{
    return cake_sys3(22, (long)fds, 0, 0);
}

static inline long cake_dup2(long oldfd, long newfd)
{
    return cake_sys3(33, oldfd, newfd, 0);
}

static inline long cake_lseek(long fd, long off, long whence)
{
    return cake_sys3(23, fd, off, whence);
}

#endif
