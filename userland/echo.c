#include "cake/syscall.h"

int main(int argc, char **argv)
{
    int interp = 0;
    int start = 1;
    if (argc >= 2 && argv[1][0] == '-' && argv[1][1] == 'e') { interp = 1; start = 2; }
    for (int i = start; i < argc; i++) {
        const char *s = argv[i];
        for (int j = 0; s[j]; j++) {
            if (interp && s[j] == '\\' && s[j + 1]) {
                j++;
                if (s[j] == 'n') cake_write(1, "\n", 1);
                else if (s[j] == 't') cake_write(1, "\t", 1);
                else if (s[j] == 'e') cake_write(1, "\033", 1);
                else if (s[j] == '\\') cake_write(1, "\\", 1);
                else if (s[j] == '0') {
                    unsigned char v = 0;
                    int k = 0;
                    while (k < 3 && s[j + 1] >= '0' && s[j + 1] <= '7') {
                        v = (unsigned char)(v * 8 + (s[j + 1] - '0'));
                        j++; k++;
                    }
                    cake_write(1, (char *)&v, 1);
                }
                else { cake_write(1, "\\", 1); cake_write(1, &s[j], 1); }
            } else {
                cake_write(1, &s[j], 1);
            }
        }
        if (i + 1 < argc) cake_write(1, " ", 1);
    }
    cake_write(1, "\n", 1);
    return 0;
}
