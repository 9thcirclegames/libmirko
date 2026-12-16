#include <assert.h>
#include "gp32.h"

#undef rCLKCON
#undef rTICINT
static u32 rCLKCON;
static u8 rTICINT;
static void (*tick)(void);

void gp_disableIRQ(void) {}
void gp_enableIRQ(void) {}
void gp_installSWIIRQ(int irq, void *handler) {
    assert(irq == 8 && !tick);
    tick = handler;
}

#define __attribute__(args)
#include "../../source/lowlevel/common/gp_timer.c"
#undef __attribute__

int main(void) {
    assert(gp_getTicksMs() == 0);
    gp_initRTC();
    assert(rTICINT == 0x81 && tick);
    for (unsigned i = 1; i <= 192; ++i) {
        tick();
        assert(gp_getTicksMs() == i * 1000 / 64);
        if (i == 64) gp_clearRTC();
        if (i == 96) gp_initRTC();
    }
    assert(gp_getRTC() == 128);
    assert(gp_getTicksMs() == 3000);
    return 0;
}
