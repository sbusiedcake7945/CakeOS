#include "cake/syscall.h"

int main(void)
{
    if (cake_sys3(66, 0, 0, 0) < 0) {
        cake_puts("reboot: permission denied (root only)\n");
        return 1;
    }
    for (;;) ;
}
