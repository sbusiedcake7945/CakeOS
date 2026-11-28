#include "cake/syscall.h"

static inline long cake_kill(unsigned long pid)
{
    return cake_sys3(30, (long)pid, 0, 0);
}

int main(int argc, char **argv)
{
    unsigned long pid = 0;
    int i;
    if (argc < 2) {
        cake_puts("kullanim: kill <pid>\n");
        return 1;
    }
    for (i = 0; argv[1][i]; i++) pid = pid * 10 + (argv[1][i] - '0');
    if (cake_kill(pid) < 0) {
        cake_puts("kill: basarisiz\n");
        return 1;
    }
    cake_puts("olduruldu\n");
    return 0;
}
