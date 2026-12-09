#!/usr/bin/env python3
"""Lists the vector stores in the title's .text that Rosetta cannot resume after a page fault:
the AVX masked stores (vpmaskmovd/q, vmaskmovps/pd to memory) and vcvtps2ph, vextractf128 and
vextracti128 to memory (the earlier macOS port's list, larp-loader/src/masked.rs there).

Rosetta stops the process with "unexpectedly need to EmulateForward on a synchronous exception" when
one of these faults, and the layer makes title memory fault on purpose (write tracking). maskfix.dll
replaces each, in memory only. This reads the game's executable (never writes it) and writes
`rva length` lines (hex rva).

  find-sites.py <game exe> <out file>
"""
import mmap, re, struct, subprocess, sys, concurrent.futures as cf

NAMES = ('maskmov', 'vcvtps2ph', 'vextractf128', 'vextracti128')

def is_store(b):
    """The same test maskfix.dll makes of the bytes."""
    if len(b) < 5 or b[0] != 0xc4 or (b[2] & 3) != 1 or (b[4] >> 6) == 3: return False
    m, op, w, l = b[1] & 0x1f, b[3], b[2] >> 7, (b[2] >> 2) & 1
    if m == 2: return op in (0x8e, 0x2e, 0x2f)
    if m == 3 and not w: return op == 0x1d or (op in (0x19, 0x39) and l)
    return False

def main():
    exe, out = sys.argv[1], sys.argv[2]
    f = open(exe, 'rb'); m = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)
    pe = struct.unpack_from('<I', m, 0x3c)[0]
    nsec = struct.unpack_from('<H', m, pe + 6)[0]
    opt = pe + 24; optsz = struct.unpack_from('<H', m, pe + 20)[0]
    base = struct.unpack_from('<Q', m, opt + 24)[0]
    text = None
    for i in range(nsec):
        s = opt + optsz + 40 * i
        name = m[s:s+8].rstrip(b'\0')
        vsz, va, rsz, raw = struct.unpack_from('<IIII', m, s + 8)
        if name == b'.text': text = (va, min(vsz, rsz), raw)
    va, size, raw = text
    data = m[raw:raw+size]
    # a linear disassembly, in chunks that start after int3 padding (function starts)
    n = 10; starts = [0]
    for k in range(1, n):
        p = data.find(b'\xcc' * 6, size * k // n)
        while data[p] == 0xcc: p += 1
        starts.append(p)
    starts.append(size)
    def run(k):
        a, b = base + va + starts[k], base + va + starts[k+1]
        p = subprocess.run(['objdump', '-d', f'--start-address={a:#x}', f'--stop-address={b:#x}', exe],
                           capture_output=True, text=True)
        res = []
        for line in p.stdout.splitlines():
            if not any(x in line for x in NAMES): continue
            mo = re.match(r'\s*([0-9a-f]+):\s+((?:[0-9a-f]{2} )+)\s*(v\S+)\s+(.*)', line)
            if not mo or not any(x in mo.group(3) for x in NAMES): continue
            if not mo.group(4).split('#')[0].rstrip().endswith(')'): continue  # memory is the destination
            res.append((int(mo.group(1), 16) - base, len(mo.group(2).split()), mo.group(3)))
        return res
    sites = []
    with cf.ThreadPoolExecutor(n) as ex:
        for r in ex.map(run, range(n)): sites += r
    # kept only where the file's bytes are such a store (a disassembly out of step is not believed)
    ok = sorted(s for s in sites if is_store(data[s[0] - va: s[0] - va + 5]))
    kinds = {}
    for s in ok: kinds[s[2]] = kinds.get(s[2], 0) + 1
    print(f'{len(sites)} disassembled stores, {len(ok)} confirmed by their bytes: {kinds}', file=sys.stderr)
    with open(out, 'w') as o:
        for rva, ln, _ in ok: o.write(f'{rva:x} {ln}\n')

main()
