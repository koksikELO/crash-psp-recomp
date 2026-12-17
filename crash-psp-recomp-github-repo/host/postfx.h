#ifndef POSTFX_H
#define POSTFX_H
#include <stdint.h>
enum { UP_NEAREST = 0, UP_BILINEAR = 1, UP_FSR = 2 };
enum { AA_NONE = 0, AA_FXAA = 1, AA_SMAA = 2 };
/* src: 480x272 0xAARRGGBB. dst: dw x dh. Returns 0 on success. */
int postfx_run(const uint32_t *src, uint32_t *dst, int dw, int dh, int upscale, int aa);
#endif
