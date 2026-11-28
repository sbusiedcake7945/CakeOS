#include "cake/syscall.h"

int main(void)
{
    const char *login_path = "/bin/login.cx";
    const char *sh_path    = "/bin/sh.cx";
    const char *login_argv[] = {login_path, 0};
    const char *sh_argv[]    = {sh_path, 0};
    long r;

    cake_puts("init: starting\n");

    for (;;) {
        r = cake_exec(login_path, cake_strlen(login_path), login_argv);
        if (r < 0) {
            cake_puts("init: login basarisiz, sh'ye dusuluyor\n");
            r = cake_exec(sh_path, cake_strlen(sh_path), sh_argv);
            if (r < 0) {
                cake_puts("init: sh de basarisiz, sistem durdu\n");
                for (;;) { }
            }
        }
    }
    return 0;
}
