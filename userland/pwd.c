#include "cake/syscall.h"

int main(void)
{
    char buf[256];
    if (cake_getcwd(buf, sizeof(buf)) < 0) {
        cake_puts("pwd: error\n");
        return 1;
    }
    cake_puts(buf);
    cake_puts("\n");
    return 0;
}
