/* maskfix-run.exe <larp.exe> <larp's arguments...>: starts larp.exe with maskfix.dll (beside this
 * program) loaded into it, waits for it and exits with its code. See maskfix.c. */
#include <windows.h>
#include <stdio.h>
#include <wchar.h>

static const wchar_t *skip_arg(const wchar_t *p) {
    int q = 0;
    for (; *p && (q || (*p != L' ' && *p != L'\t')); p++) if (*p == L'"') q = !q;
    while (*p == L' ' || *p == L'\t') p++;
    return p;
}

int wmain(void) {
    const wchar_t *rest = skip_arg(GetCommandLineW());
    if (!*rest) { fwprintf(stderr, L"usage: maskfix-run <exe> [arguments]\n"); return 2; }
    size_t n = wcslen(rest) + 1;
    wchar_t *cmd = malloc(n * sizeof *cmd); memcpy(cmd, rest, n * sizeof *cmd);
    wchar_t dll[MAX_PATH]; GetModuleFileNameW(NULL, dll, MAX_PATH);
    wchar_t *slash = wcsrchr(dll, L'\\'); wcscpy(slash + 1, L"maskfix.dll");

    STARTUPINFOW si = { sizeof si }; PROCESS_INFORMATION pi;
    if (!CreateProcessW(NULL, cmd, NULL, NULL, TRUE, CREATE_SUSPENDED, NULL, NULL, &si, &pi)) {
        fwprintf(stderr, L"maskfix-run: cannot start %ls (error %lu)\n", cmd, GetLastError()); return 3;
    }
    size_t bytes = (wcslen(dll) + 1) * sizeof *dll;
    void *mem = VirtualAllocEx(pi.hProcess, NULL, bytes, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
    HANDLE t = NULL; DWORD loaded = 0;
    if (mem && WriteProcessMemory(pi.hProcess, mem, dll, bytes, NULL))
        t = CreateRemoteThread(pi.hProcess, NULL, 0,
            (LPTHREAD_START_ROUTINE)GetProcAddress(GetModuleHandleW(L"kernel32.dll"), "LoadLibraryW"), mem, 0, NULL);
    if (t) { WaitForSingleObject(t, 30000); GetExitCodeThread(t, &loaded); CloseHandle(t); }
    if (!loaded) fwprintf(stderr, L"maskfix-run: %ls was not loaded (error %lu); going on without it\n", dll, GetLastError());
    ResumeThread(pi.hThread);
    WaitForSingleObject(pi.hProcess, INFINITE);
    DWORD code = 1; GetExitCodeProcess(pi.hProcess, &code);
    return (int)code;
}
