/* Generic host scaffold for a psprecomp-generated game.
 * UNTESTED against retail Crash games: written from the toolkit headers and
 * tests/test_module.c. Expect to edit it per game (see docs/BRINGUP.md). */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include "psprecomp/cpu.h"
#include "psprecomp/mem.h"
#include "psprecomp/hle.h"
#include "psprecomp/dispatch.h"
#include "psprecomp/module.h"
#include "psprecomp/window.h"
#include "psprecomp/render.h"
#include "psprecomp/ctors.h"
#include "modinfo.h"

void psp_recomp_register(void);

/* CWCheat-style constant-write cheats: PSP_CHEATS points to a file of
 * "0xTAAAAAAA 0xVVVVVVVV" lines (T=0 8-bit, 1 16-bit, 2 32-bit).
 * Address = (A & 0x0FFFFFFF) + 0x08800000 as in PPSSPP. Little-endian host. */
typedef struct { uint32_t a, v; } cheat_t;
static cheat_t *g_ch; static int g_nch;
static void cheats_load(const char *path) {
    FILE *f = fopen(path, "r"); char ln[128]; unsigned a, v;
    if (!f) return;
    while (fgets(ln, sizeof ln, f))
        if (sscanf(ln, "%x %x", &a, &v) == 2) {
            g_ch = (cheat_t *)realloc(g_ch, (g_nch + 1) * sizeof *g_ch);
            g_ch[g_nch].a = a; g_ch[g_nch].v = v; g_nch++;
        }
    fclose(f);
    fprintf(stderr, "cheats: %d code line(s) loaded\n", g_nch);
}
static void cheats_apply(void) {
    int i;
    for (i = 0; i < g_nch; i++) {
        uint32_t addr = (g_ch[i].a & 0x0FFFFFFFu) + 0x08800000u, t = g_ch[i].a >> 28, v = g_ch[i].v;
        if (t == 0)      { uint8_t  x = (uint8_t)v;  psp_mem_write_block(addr, &x, 1); }
        else if (t == 1) { uint16_t x = (uint16_t)v; psp_mem_write_block(addr, &x, 2); }
        else if (t == 2) { uint32_t x = v;           psp_mem_write_block(addr, &x, 4); }
    }
}   /* generated: <prefix>_register.c */

#ifndef GAME_TITLE
#define GAME_TITLE "psprecomp game"
#endif
#ifndef GAME_SPAN
#define GAME_SPAN 0x02000000u     /* bytes mapped at the module's link address */
#endif

int main(int argc, char **argv) {
    const char *elf = argc > 1 ? argv[1] : "module.elf";
    int scale = argc > 2 ? atoi(argv[2]) : 2;

    fprintf(stderr, "host build: %s %s (gp-scan v2)\n", __DATE__, __TIME__);
    if (psp_mem_init() != 0) { fprintf(stderr, "memory init failed\n"); return 1; }
    psp_cpu_reset();
    psp_hle_init();
    psp_sysmem_init();   psp_sysmem_register();
    psp_display_init();  psp_display_register();
    psp_ge_init();       psp_ge_register();
    psp_sas_init();      psp_sas_register();
    psp_io_init();       psp_io_register();
    psp_misc_init();     psp_misc_register();
    psp_threadman_init();psp_threadman_register();
    psp_power_init();    psp_power_register();
    psp_intrman_init();  psp_intrman_register();

    { const char *r = getenv("PSP_RENDERER"); psp_render_select(r && *r ? r : "software"); }
    if (psp_window_start(GAME_TITLE, scale) != 0)
        fprintf(stderr, "no window (Windows only); running headless\n");

    psp_module m;
    {
        const char *img = getenv("PSP_IMAGE");
        if (img && *img) {
            uint32_t base = getenv("PSP_BASE") ? (uint32_t)strtoul(getenv("PSP_BASE"), 0, 0) : 0x08804000u, cend = 0, t = 0; int c = 0;
            if (load_relocated(elf, img, base, &m, &cend) != 0) { fprintf(stderr, "cannot load relocated image %s\n", img); return 1; }
            if (m.image_end > 0x08EF0000u) fprintf(stderr, "WARNING: module reaches 0x%08X, close to the start stack at 0x08F00000\n", m.image_end);
            /* constructor candidate in the last 64K of the file-backed data; only run it with PSP_CTORS=1 */
            if (psp_ctors_find(m.image_end > base + 0x10000u ? m.image_end - 0x10000u : base, m.image_end, base, base + cend, &t, &c) == 0) {
                fprintf(stderr, "constructor table candidate: 0x%08X (%d entries)%s\n", t, c, getenv("PSP_CTORS") ? " - will run" : " - not run (set PSP_CTORS=1 to run)");
                if (getenv("PSP_CTORS")) { m.ctors = t; m.nctors = c; }
            } else fprintf(stderr, "no constructor table candidate found\n");
        } else if (psp_module_load(elf, GAME_SPAN, &m) != 0) return 1;
    }
    elf_diag(elf);
    if (getenv("PSP_GP")) {                      /* manual override for debugging */
        m.gp = (uint32_t)strtoul(getenv("PSP_GP"), 0, 0);
        fprintf(stderr, "gp forced to 0x%08X by PSP_GP\n", m.gp);
    } else if (m.gp == 0) {
        uint32_t mi = mi_scan(&m);
        if (mi) {
            m.gp = psp_read32(mi + 32);
            fprintf(stderr, "loader found no gp; module info scan hit 0x%08X (gp=0x%08X)\n", mi, m.gp);
        } else fprintf(stderr, "loader found no gp and the module info scan found nothing\n");
    }
    psp_recomp_register();
    { const char *c = getenv("PSP_CHEATS"); if (c && *c) cheats_load(c); }
    fprintf(stderr, "entry=0x%08X gp=0x%08X ctors=%d\n", m.entry, m.gp, m.nctors);
    uint32_t rc = psp_module_start(&m);
    fprintf(stderr, "module_start returned 0x%08X\n", rc);
    /* module_start only creates the game's main thread; hand it the CPU.
     * Needs PSPRECOMP_REAL_THREADS=ON (set in CMakeLists.txt). */
    unsigned long spins = 0;
    while (!psp_window_closed()) {
        psp_threadman_frame_wait();
        if (g_nch) cheats_apply();
        if (getenv("PSP_MAX_FRAMES") && ++spins >= strtoul(getenv("PSP_MAX_FRAMES"), 0, 10)) break;
    }
    fprintf(stderr, "scheduler: switches=%llu parks=%llu\n",
            (unsigned long long)psp_threadman_switches(), (unsigned long long)psp_threadman_parks());
    psp_mem_free();
    return 0;
}
