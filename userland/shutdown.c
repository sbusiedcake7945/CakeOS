#include "cake/syscall.h"

int main(void)
{
    if (cake_sys3(67, 0, 0, 0) < 0) {
        cake_puts("shutdown: permission denied (root only)\n");
        return 1;
    }
    for (;;) ;
}
