#include "cake/syscall.h"

static inline long cake_unlink(const char *p, unsigned long l)
{
    return cake_sys3(14, (long)p, (long)l, 0);
}

int main(int argc, char **argv)
{
    if (argc < 2) {
        cake_puts("kullanim: rm <dosya>...\n");
        return 1;
    }
    for (int i = 1; i < argc; i++) {
        if (cake_unlink(argv[i], cake_strlen(argv[i])) < 0) {
            cake_puts("rm: silinemedi: ");
            cake_puts(argv[i]);
            cake_puts("\n");
        }
    }
    return 0;
}
