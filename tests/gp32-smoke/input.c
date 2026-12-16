#include "gp32.h"

volatile u32 report[4];

int main(void) {
    GPButtonState buttons = {0};

    gp_setCpuspeed(33);
    gp_initFramebuffer((void *)FRAMEBUFFER1, 16, 80);
    gp_clearFramebuffer16((u16 *)FRAMEBUFFER1, 0);
    report[0] = 1;

    for (;;) {
        gp_pollButtons(&buttons);
        if (buttons.pressed & BUTTON_RIGHT) report[1]++;
        if (buttons.released & BUTTON_RIGHT) report[2]++;
        if (buttons.held & BUTTON_RIGHT) report[3]++;
    }
}
