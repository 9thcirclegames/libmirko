#include "gp32.h"

volatile u32 report[8];

int main(void) {
    u16 *ring = (u16 *)SAMPLEBUFFER0;

    gp_setCpuspeed(33);
    gp_initFramebuffer((void *)FRAMEBUFFER1, 16, 80);
    report[0] = gp_getSoundRate();
    gp_initSound(22050, 16, 3840);
    report[1] = gp_getSoundRate();
    report[2] = gp_getPCLK() / (((rIISMOD & 4) ? 384 : 256) * ((rIISPSR & 31) + 1));
    for (unsigned i = 0; i < 1920; i++)
        ring[i] = (i / 40) % 2 ? 6000 : (u16)-6000;
    for (volatile unsigned i = 0; i < 180000; i++) {}
    gp_stopSound();
    report[3] = gp_getSoundRate();
    report[4] = (rIISCON & 1) | (rDMASKTRIG2 & 2);
    *(volatile u16 *)SAMPLEBUFFER1 = 0x4321;
    gp_initSound(11025, 16, 16384);
    report[5] = gp_getSoundRate();
    report[6] = rDCON2 & 0xfffff;
    report[7] = *(volatile u16 *)SAMPLEBUFFER1;
    for (;;);
}
