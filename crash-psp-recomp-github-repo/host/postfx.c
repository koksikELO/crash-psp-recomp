/* CPU post-processing for the software renderer's 480x272 frame.
 *  AA  : FXAA-style (luma edge detect + directional/sub-pixel blend) and
 *        SMAA-style (MLAA edge-run blending; no SMAA lookup textures).
 *  Up  : nearest, bilinear, or "FSR-style" = Catmull-Rom bicubic upscale
 *        followed by AMD's contrast-adaptive sharpening formula.
 * These are NOT AMD's / the SMAA authors' reference shaders. */
#include "postfx.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>
#define W 480
#define H 272
static float luma(uint32_t c) { return (((c >> 16) & 255) * 0.299f + ((c >> 8) & 255) * 0.587f + (c & 255) * 0.114f) / 255.f; }
static uint32_t mix(uint32_t a, uint32_t b, float t) {
    uint32_t o = 0xFF000000u; int s;
    for (s = 0; s < 24; s += 8) {
        float x = (float)((a >> s) & 255), y = (float)((b >> s) & 255);
        o |= (uint32_t)(x + (y - x) * t + 0.5f) << s;
    }
    return o;
}
static void fxaa(uint32_t *img) {
    static uint32_t in[W * H]; static float L[W * H];
    int i, x, y;
    memcpy(in, img, sizeof in);
    for (i = 0; i < W * H; i++) L[i] = luma(in[i]);
    for (y = 1; y < H - 1; y++) for (x = 1; x < W - 1; x++) {
        i = y * W + x;
        float m = L[i], n = L[i - W], s = L[i + W], e = L[i + 1], w = L[i - 1];
        float mx = fmaxf(m, fmaxf(fmaxf(n, s), fmaxf(e, w))), mn = fminf(m, fminf(fminf(n, s), fminf(e, w))), rg = mx - mn;
        if (rg < fmaxf(0.0312f, 0.125f * mx)) continue;
        float ne = L[i - W + 1], nw = L[i - W - 1], se = L[i + W + 1], sw = L[i + W - 1];
        float eh = fabsf(n + s - 2 * m) * 2 + fabsf(ne + se - 2 * e) + fabsf(nw + sw - 2 * w);
        float ev = fabsf(e + w - 2 * m) * 2 + fabsf(ne + nw - 2 * n) + fabsf(se + sw - 2 * s);
        uint32_t nb = eh >= ev ? (fabsf(n - m) >= fabsf(s - m) ? in[i - W] : in[i + W])
                               : (fabsf(e - m) >= fabsf(w - m) ? in[i + 1] : in[i - 1]);
        float la = (2 * (n + s + e + w) + ne + nw + se + sw) / 12.f;
        float bl = fminf(1.f, fabsf(la - m) / rg); bl = fminf(0.75f, fmaxf(0.f, bl - 0.25f) / 0.75f);
        img[i] = mix(in[i], nb, 0.25f + 0.25f * bl / 0.75f);
    }
}
static void mlaa(uint32_t *img) {
    static uint32_t in[W * H], out[W * H]; static float L[W * H];
    int i, pass, o, k, s, j;
    memcpy(in, img, sizeof in); memcpy(out, img, sizeof in);
    for (i = 0; i < W * H; i++) L[i] = luma(in[i]);
    for (pass = 0; pass < 2; pass++) {
        int no = pass ? W : H, ni = pass ? H : W;
#define IDX(q) (pass ? (q) * W + o : o * W + (q))
#define EDGE(q) (fabsf(L[IDX(q)] - L[IDX(q) - (pass ? 1 : W)]) > 0.1f)
        for (o = 1; o < no; o++) {
            k = 0;
            while (k < ni) {
                if (!EDGE(k)) { k++; continue; }
                s = k; while (k < ni && EDGE(k)) k++;
                int n = k - s;
                for (j = 0; j < n; j++) {
                    float t = (j + 0.5f) / n, wg = 0.5f * (1.f - fabsf(2 * t - 1)) * fminf(1.f, n / 4.f);
                    int a = IDX(s + j), b = a - (pass ? 1 : W);
                    out[a] = mix(out[a], in[b], wg); out[b] = mix(out[b], in[a], wg);
                }
            }
        }
    }
    memcpy(img, out, sizeof in);
}
typedef struct { int i[4]; float w[4]; } tap_t;
static void taps(tap_t *t, int dn, int sn, int cubic) {
    int x, k;
    for (x = 0; x < dn; x++) {
        float s = (x + 0.5f) * sn / dn - 0.5f, f, w[4]; int ix = (int)floorf(s); f = s - ix;
        if (cubic) { w[0] = -0.5f*f*f*f + f*f - 0.5f*f; w[1] = 1.5f*f*f*f - 2.5f*f*f + 1.f; w[2] = -1.5f*f*f*f + 2.f*f*f + 0.5f*f; w[3] = 0.5f*f*f*f - 0.5f*f*f; }
        else { w[0] = 0; w[1] = 1 - f; w[2] = f; w[3] = 0; }
        for (k = 0; k < 4; k++) { int j = ix - 1 + k; t[x].i[k] = j < 0 ? 0 : j >= sn ? sn - 1 : j; t[x].w[k] = w[k]; }
    }
}
static uint8_t clamp8(float v) { return (uint8_t)(v < 0 ? 0 : v > 255 ? 255 : v + 0.5f); }
static int scale(const uint32_t *src, uint32_t *dst, int dw, int dh, int cubic) {
    tap_t *tx = malloc(sizeof(tap_t) * dw), *ty = malloc(sizeof(tap_t) * dh);
    float *tmp = malloc(sizeof(float) * 3 * dw * H);
    int x, y, k, c;
    if (!tx || !ty || !tmp) { free(tx); free(ty); free(tmp); return -1; }
    taps(tx, dw, W, cubic); taps(ty, dh, H, cubic);
    for (y = 0; y < H; y++) for (x = 0; x < dw; x++) for (c = 0; c < 3; c++) {
        float a = 0; for (k = 0; k < 4; k++) a += tx[x].w[k] * (float)((src[y * W + tx[x].i[k]] >> (c * 8)) & 255);
        tmp[(y * dw + x) * 3 + c] = a;
    }
    for (y = 0; y < dh; y++) for (x = 0; x < dw; x++) {
        uint32_t o = 0xFF000000u;
        for (c = 0; c < 3; c++) {
            float a = 0; for (k = 0; k < 4; k++) a += ty[y].w[k] * tmp[(ty[y].i[k] * dw + x) * 3 + c];
            o |= (uint32_t)clamp8(a) << (c * 8);
        }
        dst[y * dw + x] = o;
    }
    free(tx); free(ty); free(tmp); return 0;
}
/* AMD contrast-adaptive sharpening (cross neighbourhood). */
static void cas(uint32_t *img, int w, int h, float sharp) {
    uint32_t *cp = malloc(sizeof(uint32_t) * w * h);
    float peak = -1.f / (8.f + (5.f - 8.f) * sharp);
    int x, y, c;
    if (!cp) return;
    memcpy(cp, img, sizeof(uint32_t) * w * h);
    for (y = 0; y < h; y++) for (x = 0; x < w; x++) {
        int u = y > 0 ? y - 1 : y, d = y < h - 1 ? y + 1 : y, l = x > 0 ? x - 1 : x, r = x < w - 1 ? x + 1 : x;
        uint32_t px[5] = { cp[u * w + x], cp[y * w + l], cp[y * w + x], cp[y * w + r], cp[d * w + x] }, o = 0xFF000000u;
        for (c = 0; c < 3; c++) {
            float v[5], mn = 1.f, mx = 0.f; int q;
            for (q = 0; q < 5; q++) { v[q] = ((px[q] >> (c * 8)) & 255) / 255.f; mn = fminf(mn, v[q]); mx = fmaxf(mx, v[q]); }
            float amp = mx > 0.f ? sqrtf(fminf(mn, 1.f - mx) / mx) : 0.f, wt = amp * peak;
            float res = (v[0] * wt + v[1] * wt + v[3] * wt + v[4] * wt + v[2]) / (1.f + 4.f * wt);
            o |= (uint32_t)clamp8(res * 255.f) << (c * 8);
        }
        img[y * w + x] = o;
    }
    free(cp);
}
int postfx_run(const uint32_t *src, uint32_t *dst, int dw, int dh, int upscale, int aa) {
    static uint32_t base[W * H]; int x, y;
    memcpy(base, src, sizeof base);
    if (aa == AA_FXAA) fxaa(base); else if (aa == AA_SMAA) mlaa(base);
    if (upscale == UP_NEAREST) {
        for (y = 0; y < dh; y++) for (x = 0; x < dw; x++) dst[y * dw + x] = base[(y * H / dh) * W + x * W / dw];
        return 0;
    }
    if (scale(base, dst, dw, dh, upscale == UP_FSR) != 0) return -1;
    if (upscale == UP_FSR) cas(dst, dw, dh, 0.5f);
    return 0;
}
