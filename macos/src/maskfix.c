/* maskfix.dll: loaded into larp.exe by maskfix-run.exe, on macOS under CrossOver (Rosetta).
 *
 * Rosetta cannot deliver a page fault taken inside an AVX masked store (vpmaskmovd/q, vmaskmovps/pd
 * to memory): the process stops with "unexpectedly need to EmulateForward on a synchronous
 * exception". The title has about a thousand of them, and some write to memory whose faults Wine or
 * larp handle. This waits for larp to map the title, then replaces each masked store IN MEMORY with a
 * jump to a stub that does the same store one element at a time with plain moves, which Rosetta can
 * fault on and resume. Nothing on disk changes.
 *
 * MASKFIX_SITES: file of `rva length` lines (hex rva), from find-sites.py.
 * MASKFIX_LOG:   file the outcome is written to.
 */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>

typedef struct { uint32_t rva; uint32_t len; } site_t;
static site_t *sites; static int nsites;
static FILE *logf;
#define STUB 224

static void say(const char *fmt, ...) {
    if (!logf) return;
    va_list ap; va_start(ap, fmt); vfprintf(logf, fmt, ap); va_end(ap); fflush(logf);
}

/* A store this replaces: VEX (c4), 66 prefix, a memory operand, and in the 0F38 map vpmaskmovd/q (8e),
 * vmaskmovps (2e), vmaskmovpd (2f); in the 0F3A map, W 0, vcvtps2ph (1d), and 256-bit
 * vextractf128 (19) and vextracti128 (39). */
static int is_store(const uint8_t *p) {
    if (p[0] != 0xc4 || (p[2] & 3) != 1 || (p[4] >> 6) == 3) return 0;
    int map = p[1] & 0x1f, w = p[2] >> 7, l = (p[2] >> 2) & 1;
    if (map == 2) return p[3] == 0x8e || p[3] == 0x2e || p[3] == 0x2f;
    if (map == 3 && !w) return p[3] == 0x1d || ((p[3] == 0x19 || p[3] == 0x39) && l);
    return 0;
}

static int readable(const uint8_t *p, size_t n) {
    MEMORY_BASIC_INFORMATION mi;
    if (!VirtualQuery(p, &mi, sizeof mi)) return 0;
    if (mi.State != MEM_COMMIT || (mi.Protect & (PAGE_NOACCESS | PAGE_GUARD)) || !mi.Protect) return 0;
    return (const uint8_t *)mi.BaseAddress + mi.RegionSize >= p + n;
}

/* The title's image: an allocation where the first and last sites hold masked stores. */
static uint8_t *find_image(void) {
    MEMORY_BASIC_INFORMATION mi; uint8_t *a = (uint8_t *)0x10000, *last = NULL;
    while ((uintptr_t)a < 0x7fffffff0000ull && VirtualQuery(a, &mi, sizeof mi)) {
        uint8_t *ab = mi.AllocationBase;
        if (mi.State == MEM_COMMIT && ab && ab != last) {
            last = ab;
            const uint8_t *s0 = ab + sites[0].rva, *s1 = ab + sites[nsites - 1].rva;
            if (readable(s0, 8) && readable(s1, 8) && is_store(s0) && is_store(s1)) return ab;
        }
        a = (uint8_t *)mi.BaseAddress + mi.RegionSize;
    }
    return NULL;
}

static uint8_t *alloc_near(uint8_t *base, size_t size) {
    for (uintptr_t d = 0x1000000; d < 0x70000000; d += 0x100000) {
        uint8_t *p = VirtualAlloc(base - d, size, MEM_RESERVE | MEM_COMMIT, PAGE_EXECUTE_READWRITE);
        if (p) return p;
    }
    return NULL;
}

/* Writes the stub for the store at `at` (length len) to `s`; returns 0 if it is not one we handle. */
static int make_stub(uint8_t *s, const uint8_t *at, int len) {
    uint8_t *o = s;
    int rxb = (~at[1] >> 5) & 7;               /* R X B, true values */
    int w = at[2] >> 7, mask = (~at[2] >> 3) & 15, l = (at[2] >> 2) & 1;
    int modrm = at[4], mod = modrm >> 6, rm = modrm & 7, src = ((modrm >> 3) & 7) | ((rxb & 4) ? 8 : 0);
    int qword = at[3] == 0x8e ? w : at[3] == 0x2f;
    int es = qword ? 8 : 4, n = (l ? 32 : 16) / es;
    const uint8_t *p = at + 5; int sib = -1; int32_t disp = 0; int has_disp32 = 0, riprel = 0;
    if (rm == 4) sib = *p++;
    if (mod == 0 && rm == 5) { riprel = 1; memcpy(&disp, p, 4); p += 4; }
    else if (mod == 0 && sib >= 0 && (sib & 7) == 5) { memcpy(&disp, p, 4); p += 4; has_disp32 = 1; }
    else if (mod == 1) { disp = (int8_t)*p++; }
    else if (mod == 2) { memcpy(&disp, p, 4); p += 4; }
    /* the 0F3A ones end in an immediate, and store 8 bytes (vcvtps2ph xmm) or 16 */
    int plain = (at[1] & 0x1f) == 3, imm = 0, bytes = 0;
    if (plain) { imm = *p++; bytes = (at[3] == 0x1d && !l) ? 8 : 16; }
    if (p - at != len) return 0;

    *o++ = 0x50;                                              /* push rax */
    /* lea rax, [the store's memory operand] (rax is still the title's; rsp is 8 lower) */
    *o++ = 0x48 | ((rxb & 2) ? 2 : 0) | ((rxb & 1) ? 1 : 0); *o++ = 0x8d;
    if (riprel) {
        *o++ = 0x05;
        int64_t target = (int64_t)(intptr_t)(at + len) + disp;
        int64_t d = target - (int64_t)(intptr_t)(o + 4);
        if (d != (int32_t)d) return 0;
        int32_t d32 = (int32_t)d; memcpy(o, &d32, 4); o += 4;
    } else {
        int base_rsp = sib >= 0 && (sib & 7) == 4 && !(rxb & 1) && !(mod == 0 && 0);
        if (base_rsp) disp += 8;
        if (has_disp32) { *o++ = 0x04; *o++ = sib; memcpy(o, &disp, 4); o += 4; }
        else {
            *o++ = 0x80 | rm;                                 /* mod=10: disp32 always */
            if (sib >= 0) *o++ = sib;
            memcpy(o, &disp, 4); o += 4;
        }
    }
    *o++ = 0x9c;                                              /* pushfq */
    *o++ = 0x51;                                              /* push rcx */
    *o++ = 0x48; *o++ = 0x8d; *o++ = 0x64; *o++ = 0x24; *o++ = 0xc0;   /* lea rsp,[rsp-0x40] */
    if (plain) {
        /* the same instruction into [rsp], then its bytes copied out 8 at a time with plain moves */
        *o++ = 0xc4; *o++ = at[1] | 0x60; *o++ = at[2]; *o++ = at[3];
        *o++ = 0x04 | (modrm & 0x38); *o++ = 0x24; *o++ = (uint8_t)imm;
        for (int k = 0; k < bytes; k += 8) {
            *o++ = 0x48; *o++ = 0x8b; *o++ = 0x4c; *o++ = 0x24; *o++ = k;      /* mov rcx,[rsp+k] */
            *o++ = 0x48; *o++ = 0x89; *o++ = 0x48; *o++ = k;                   /* mov [rax+k],rcx */
        }
        goto done;
    }
    /* vmovdqu [rsp], ymm<mask> ; vmovdqu [rsp+0x20], ymm<src> */
    *o++ = 0xc5; *o++ = mask >= 8 ? 0x7e : 0xfe; *o++ = 0x7f; *o++ = 0x04 | ((mask & 7) << 3); *o++ = 0x24;
    *o++ = 0xc5; *o++ = src >= 8 ? 0x7e : 0xfe; *o++ = 0x7f; *o++ = 0x44 | ((src & 7) << 3); *o++ = 0x24; *o++ = 0x20;
    for (int i = 0; i < n; i++) {
        *o++ = 0x80; *o++ = 0x7c; *o++ = 0x24; *o++ = i * es + es - 1; *o++ = 0x00;  /* cmp byte [rsp+..],0 */
        *o++ = 0x79; *o++ = qword ? 9 : 7;                                         /* jns next */
        if (qword) *o++ = 0x48;
        *o++ = 0x8b; *o++ = 0x4c; *o++ = 0x24; *o++ = 0x20 + i * es;               /* mov (r|e)cx,[rsp+0x20+..] */
        if (qword) *o++ = 0x48;
        *o++ = 0x89; *o++ = 0x48; *o++ = i * es;                                   /* mov [rax+..],(r|e)cx */
    }
done:
    *o++ = 0x48; *o++ = 0x8d; *o++ = 0x64; *o++ = 0x24; *o++ = 0x40;   /* lea rsp,[rsp+0x40] */
    *o++ = 0x59; *o++ = 0x9d; *o++ = 0x58;                             /* pop rcx; popfq; pop rax */
    *o++ = 0xe9;
    int64_t back = (int64_t)(intptr_t)(at + len) - (int64_t)(intptr_t)(o + 4);
    if (back != (int32_t)back) return 0;
    int32_t b32 = (int32_t)back; memcpy(o, &b32, 4); o += 4;
    return (int)(o - s) <= STUB;
}

static DWORD WINAPI worker(void *arg) {
    (void)arg;
    uint8_t *img = NULL;
    for (int i = 0; i < 600000 && !(img = find_image()); i++) Sleep(1);
    if (!img) { say("title image not seen; nothing patched\n"); return 0; }
    uint8_t *stubs = alloc_near(img, (size_t)nsites * STUB);
    if (!stubs) { say("no memory near the image at %p for stubs\n", img); return 0; }
    int done = 0, skipped = 0;
    for (int i = 0; i < nsites; i++) {
        uint8_t *at = img + sites[i].rva, *s = stubs + (size_t)i * STUB;
        if (!readable(at, sites[i].len) || !is_store(at) || !make_stub(s, at, sites[i].len)) { skipped++; continue; }
        DWORD old;
        if (!VirtualProtect(at, sites[i].len, PAGE_EXECUTE_READWRITE, &old)) { skipped++; continue; }
        uint8_t patch[16]; memset(patch, 0x90, sizeof patch);
        int32_t rel = (int32_t)((intptr_t)s - (intptr_t)(at + 5));
        patch[0] = 0xe9; memcpy(patch + 1, &rel, 4);
        memcpy(at, patch, sites[i].len);
        VirtualProtect(at, sites[i].len, old, &old);
        done++;
    }
    FlushInstructionCache(GetCurrentProcess(), NULL, 0);
    say("title image at %p: %d vector stores replaced, %d left alone; stubs at %p\n", img, done, skipped, stubs);
    return 0;
}

/* larp.exe imports d3dcompiler_47.dll by name, which the bottle answers with Wine's own; its HLSL
 * compiler cannot compile the layer's ray-tracing passes. Where Microsoft's is in preload\ beside
 * this DLL, larp.exe's imports from it are pointed there (this runs before larp's first instruction). */
static void rebind(HINSTANCE self, const char *name) {
    wchar_t path[MAX_PATH]; GetModuleFileNameW(self, path, MAX_PATH);
    wchar_t wname[64]; MultiByteToWideChar(CP_ACP, 0, name, -1, wname, 64);
    wcscpy(wcsrchr(path, L'\\') + 1, L"preload\\"); wcscat(path, wname);
    if (GetFileAttributesW(path) == INVALID_FILE_ATTRIBUTES) return;
    HMODULE ours = LoadLibraryW(path);
    if (!ours) { say("%s: preload\\ copy not loaded (error %lu)\n", name, GetLastError()); return; }
    uint8_t *exe = (uint8_t *)GetModuleHandleW(NULL);
    IMAGE_NT_HEADERS64 *nt = (void *)(exe + ((IMAGE_DOS_HEADER *)exe)->e_lfanew);
    IMAGE_DATA_DIRECTORY dir = nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_IMPORT];
    int n = 0;
    for (IMAGE_IMPORT_DESCRIPTOR *d = (void *)(exe + dir.VirtualAddress); dir.Size && d->Name; d++) {
        if (_stricmp((char *)exe + d->Name, name) || !d->OriginalFirstThunk) continue;
        IMAGE_THUNK_DATA64 *look = (void *)(exe + d->OriginalFirstThunk), *at = (void *)(exe + d->FirstThunk);
        for (; look->u1.AddressOfData; look++, at++) {
            if (IMAGE_SNAP_BY_ORDINAL64(look->u1.Ordinal)) continue;
            FARPROC f = GetProcAddress(ours, (char *)((IMAGE_IMPORT_BY_NAME *)(exe + look->u1.AddressOfData))->Name);
            DWORD old;
            if (!f || !VirtualProtect(at, sizeof *at, PAGE_READWRITE, &old)) continue;
            at->u1.Function = (ULONGLONG)(uintptr_t)f; n++;
            VirtualProtect(at, sizeof *at, old, &old);
        }
    }
    say("%s: %d of larp.exe's imports now go to %ls\n", name, n, path);
}

BOOL WINAPI DllMain(HINSTANCE inst, DWORD reason, void *reserved) {
    (void)reserved;
    if (reason != DLL_PROCESS_ATTACH) return TRUE;
    DisableThreadLibraryCalls(inst);
    char path[1024];
    if (GetEnvironmentVariableA("MASKFIX_LOG", path, sizeof path)) logf = fopen(path, "w");
    rebind(inst, "d3dcompiler_47.dll");
    if (!GetEnvironmentVariableA("MASKFIX_SITES", path, sizeof path)) { say("no MASKFIX_SITES\n"); return TRUE; }
    FILE *f = fopen(path, "r");
    if (!f) { say("cannot read %s\n", path); return TRUE; }
    int cap = 4096; sites = malloc(cap * sizeof *sites);
    unsigned rva, len;
    while (fscanf(f, "%x %u", &rva, &len) == 2) {
        if (nsites == cap) sites = realloc(sites, (cap *= 2) * sizeof *sites);
        sites[nsites].rva = rva; sites[nsites].len = len; nsites++;
    }
    fclose(f);
    if (nsites < 2) { say("no sites in %s\n", path); return TRUE; }
    CloseHandle(CreateThread(NULL, 0, worker, NULL, 0, NULL));
    return TRUE;
}
