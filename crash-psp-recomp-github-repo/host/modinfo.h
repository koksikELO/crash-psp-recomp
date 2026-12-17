/* Fallbacks for modules whose SceModuleInfo the toolkit loader could not
 * locate (gp came back 0). Scans the loaded image for the struct:
 *   u16 attr, u16 version, char name[28], u32 gp, ent_top, ent_end, stub_top, stub_end */
#ifndef MODINFO_H
#define MODINFO_H
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "psprecomp/mem.h"
#include "psprecomp/module.h"

static int mi_ok(uint32_t a, const psp_module *m, int strict) {
    int i, len = 0; uint8_t c; uint32_t gp, et, ee, st, se;
    c = psp_read8(a + 4);
    if (!((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c == '_')) return 0;
    for (i = 0; i < 28; i++) { c = psp_read8(a + 4 + i); if (!c) break; if (c < 0x20 || c > 0x7E) return 0; len++; }
    if (len < 2) return 0;
    for (; i < 28; i++) if (psp_read8(a + 4 + i)) return 0;
    gp = psp_read32(a + 32);
    if (!gp || (gp & 15) || gp < m->base || gp > m->image_end + 0x1000000u) return 0;
    if (!strict) return 1;
    et = psp_read32(a + 36); ee = psp_read32(a + 40); st = psp_read32(a + 44); se = psp_read32(a + 48);
    if (((et | ee | st | se) & 3) || et > ee || st > se) return 0;
    return et >= m->base && ee <= m->image_end && st >= m->base && se <= m->image_end;
}
/* Returns the address of the module info, or 0. */
static uint32_t mi_scan(const psp_module *m) {
    int strict; uint32_t a;
    for (strict = 1; strict >= 0; strict--)
        for (a = m->base; a + 52 <= m->image_end; a += 4)
            if (mi_ok(a, m, strict)) return a;
    return 0;
}
static void elf_diag(const char *path) {
    uint8_t h[4096]; size_t n; unsigned i, phoff, phes, phn; FILE *f = fopen(path, "rb");
    if (!f) return;
    n = fread(h, 1, sizeof h, f); fclose(f);
    if (n < 64) return;
#define R32(p) ((uint32_t)(p)[0] | (uint32_t)(p)[1] << 8 | (uint32_t)(p)[2] << 16 | (uint32_t)(p)[3] << 24)
    phoff = R32(h + 28); phes = h[42] | h[43] << 8; phn = h[44] | h[45] << 8;
    fprintf(stderr, "elf: type=0x%X phoff=0x%X phnum=%u\n", h[16] | h[17] << 8, phoff, phn);
    for (i = 0; i < phn && i < 8 && phoff + (i + 1) * phes <= n; i++) {
        const uint8_t *p = h + phoff + i * phes;
        fprintf(stderr, "  ph%u: type=%u off=0x%X vaddr=0x%X paddr=0x%X filesz=0x%X memsz=0x%X\n",
                i, R32(p), R32(p + 4), R32(p + 8), R32(p + 12), R32(p + 16), R32(p + 20));
    }
}

/* ---- relocated-image loader ------------------------------------------------
 * Multi-segment PRXs (code at 0, data at e.g. 0x5DD9A0) cannot be loaded raw:
 * relocations differ per segment. `allegrexrecomp relocate <elf> <base> <out>`
 * writes a flat, relocated image of every segment; this places it at `base`
 * inside console RAM and reads entry/gp from the ELF header and module info. */
static uint32_t mi_le32(const uint8_t *p) { return (uint32_t)p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24; }
static int load_relocated(const char *elf, const char *img, uint32_t base, psp_module *m, uint32_t *code_end) {
    uint8_t h[4096], *buf; size_t n; uint32_t phoff, phes, phn, i, size;
    uint32_t off0 = 0, v0 = 0, pa0 = 0, fend = 0; FILE *f = fopen(elf, "rb");
    if (!f) return -1;
    n = fread(h, 1, sizeof h, f); fclose(f);
    if (n < 64 || memcmp(h, "\x7F" "ELF", 4)) return -1;
    phoff = mi_le32(h + 28); phes = h[42] | h[43] << 8; phn = h[44] | h[45] << 8;
    for (i = 0; i < phn && phoff + (i + 1) * phes <= n; i++) {
        const uint8_t *p = h + phoff + i * phes; uint32_t va = mi_le32(p + 8), fs = mi_le32(p + 16);
        if (mi_le32(p) != 1) continue;
        if (i == 0) { off0 = mi_le32(p + 4); v0 = va; pa0 = mi_le32(p + 12); *code_end = va + fs; }
        if (va + fs > fend) fend = va + fs;
    }
    f = fopen(img, "rb"); if (!f) return -1;
    fseek(f, 0, SEEK_END); size = (uint32_t)ftell(f); rewind(f);
    buf = (uint8_t *)malloc(size ? size : 1);
    if (!buf || fread(buf, 1, size, f) != size) { fclose(f); free(buf); return -1; }
    fclose(f);
    if (psp_mem_write_block(base, buf, size) != 0) { free(buf); return -1; }
    free(buf);
    memset(m, 0, sizeof *m);
    m->base = base; m->image_end = base + fend; m->entry = base + mi_le32(h + 24);
    m->gp = psp_read32(base + ((pa0 & 0x7FFFFFFFu) - off0 + v0) + 32);
    fprintf(stderr, "relocated image: %u bytes at 0x%08X (file-backed to 0x%08X)\n", size, base, m->image_end);
    return 0;
}
#endif
