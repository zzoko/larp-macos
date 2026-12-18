#!/usr/bin/env python3
"""set-icon.py <program.exe> <logo.png> <out.exe>: a copy of a 64-bit Windows program with <logo.png> added as
its icon (a new .rsrc section holding one 256 px RT_ICON image and its RT_GROUP_ICON), so that Wine shows it
as the running program's Dock icon on macOS. Measured with CrossOver Preview 27 (D3DMetal 4.0b3):
  - one size only: CrossOver rounds the largest image into the Dock tile, but given the usual 16-256 px set the
    Dock showed a small one, scaled up and blurry; with the 256 px image alone it is sharp;
  - a classic 32-bit bitmap, not PNG: Wine decodes PNG icon images with red and blue swapped;
  - the game's 1.0.2.1 logo cut down to its "VI" and title (OUTLINE), centred on the art's dark purple; any
    other image is refused (checked by its SHA-256), and macos/run.sh then keeps CrossOver's icon.
Needs no build tools: the image comes from macOS's sips, the section is written here.
The input is not changed. Refuses (exit 1) anything it is not sure of: not PE32+, a program that has resources
already, no room for one more section header.

Used by macos/run.sh with the game folder's own xbs_logo_480.png. No image is kept in the repository: only the
logo's checksum and the outline's coordinates above.
"""
import hashlib
import os
import struct
import subprocess
import sys
import tempfile

SIZES = [256]          # see above: more sizes made the Dock icon blurry
# The game's own xbs_logo_480.png at 1.0.2.1, and the outer edge of its "VI" and title in it (px): the VI's black
# outline, cut across the gap between the V's arms at the title's top and between V and I at its purple bottom.
# Only that exact image (by its SHA-256) is used; for any other this stops and the program keeps CrossOver's icon.
LOGO_SHA256 = "b5ac80b8d43bc23c9de0593fad04a7eafa5106ed405eeb5db40ad9b37642d535"
OUTLINE = [(82.5, 133), (170, 133), (170, 144), (178.75, 161.5), (191.25, 161.5), (205.5, 133), (358.5, 133),
           (358.5, 341.5), (279, 341.5), (279, 300.5), (205.6, 300.5), (185, 345)]
BACKGROUND = (30, 0, 46)   # RGB: the art's own dark purple (its frame, the logo's outline)
LOGO_WIDTH = 0.80          # of the icon's width
RT_ICON, RT_GROUP_ICON = 3, 14
LANG = 0x0409


def fail(why):
    print(f"set-icon: {why}", file=sys.stderr)
    sys.exit(1)


def align(value, to):
    return (value + to - 1) // to * to


def sips(*args):
    return subprocess.run(["/usr/bin/sips", *args], capture_output=True, text=True)


def read_bmp(path):
    """(width, height, bytes a pixel, rows from the top) of an uncompressed 24/32-bit BMP, BGR(A) order."""
    d = open(path, "rb").read()
    if d[:2] != b"BM" or len(d) < 54:
        fail("sips did not write a BMP")
    off = struct.unpack_from("<I", d, 10)[0]
    _, w, h, _, bpp, comp = struct.unpack_from("<IiiHHI", d, 14)
    if bpp not in (24, 32) or comp not in (0, 3):
        fail(f"unexpected BMP from sips ({bpp} bpp, compression {comp})")
    if bpp == 32 and comp == 3 and struct.unpack_from("<III", d, 54) != (0xFF0000, 0xFF00, 0xFF):
        fail("unexpected BMP channel layout from sips")
    step, stride = bpp // 8, (w * bpp // 8 + 3) & ~3
    rows = [d[off + y * stride:off + y * stride + w * step] for y in range(abs(h))]
    if h > 0:                                    # stored bottom row first
        rows.reverse()
    return w, abs(h), step, rows


def write_bmp(path, w, h, rows):
    """A 24-bit BMP from BGR rows given from the top."""
    stride = (w * 3 + 3) & ~3
    body = b"".join(row + b"\0" * (stride - w * 3) for row in reversed(rows))
    open(path, "wb").write(struct.pack("<2sIHHI", b"BM", 54 + len(body), 0, 0, 54)
                           + struct.pack("<IiiHHIIiiII", 40, w, h, 1, 24, 0, len(body), 0, 0, 0, 0) + body)


def bmp_pixels(path, size):
    """The pixels of the size x size BMP that sips wrote, as 32-bit BGRA rows from the bottom row up."""
    w, h, step, rows = read_bmp(path)
    if w != size or h != size:
        fail(f"unexpected BMP size from sips ({w}x{h})")
    out = bytearray()
    for row in reversed(rows):
        if step == 3:
            for x in range(0, len(row), 3):
                out += row[x:x + 3] + b"\xff"
        else:
            out += row
    if step == 4 and not any(out[3::4]):          # 32-bit without alpha: opaque
        out[3::4] = b"\xff" * (size * size)
    return bytes(out)


def coverage(poly, x0, y0, x1, y1, sub=8):
    """How much of each pixel in [x0, x1) x [y0, y1) lies inside poly (0-1): sub lines a pixel, exact across."""
    cov = [[0.0] * (x1 - x0) for _ in range(y1 - y0)]
    edges = list(zip(poly, poly[1:] + poly[:1]))
    for y in range(y0, y1):
        for k in range(sub):
            ys = y + (k + 0.5) / sub
            xs = sorted(ax + (ys - ay) * (bx - ax) / (by - ay) for (ax, ay), (bx, by) in edges
                        if ay <= ys < by or by <= ys < ay)
            for a, b in zip(xs[0::2], xs[1::2]):
                for x in range(max(x0, int(a)), min(x1, int(b) + 1)):
                    inside = min(b, x + 1) - max(a, x)
                    if inside > 0:
                        cov[y - y0][x - x0] += inside / sub
    return cov


def cut_out(logo, work):
    """The 1.0.2.1 logo's VI and title, cut along OUTLINE, centred on BACKGROUND: a square BMP's path."""
    src = os.path.join(work, "logo.bmp")
    if sips("-s", "format", "bmp", logo, "--out", src).returncode != 0 or not os.path.isfile(src):
        fail(f"sips could not read {logo}")
    _, _, step, rows = read_bmp(src)
    x0, y0 = int(min(x for x, _ in OUTLINE)), int(min(y for _, y in OUTLINE))
    x1, y1 = int(max(x for x, _ in OUTLINE)) + 1, int(max(y for _, y in OUTLINE)) + 1
    w, h = x1 - x0, y1 - y0
    cov = coverage(OUTLINE, x0, y0, x1, y1)
    side = round(w / LOGO_WIDTH)
    ox, oy = (side - w) // 2, (side - h) // 2
    bg = bytes(reversed(BACKGROUND))             # BGR
    canvas = [bytearray(bg * side) for _ in range(side)]
    for y in range(h):
        src_row, dst = rows[y0 + y], canvas[oy + y]
        for x in range(w):
            a = min(1.0, cov[y][x])
            if a > 0:
                i = (x0 + x) * step
                for c in range(3):
                    dst[(ox + x) * 3 + c] = round(a * src_row[i + c] + (1 - a) * bg[c])
    art = os.path.join(work, "art.bmp")
    write_bmp(art, side, side, [bytes(r) for r in canvas])
    return art


def icon_images(logo):
    """Each size as a classic 32-bit icon image: BITMAPINFOHEADER (height doubled for the mask), BGRA pixels,
    then the AND mask (all clear: the alpha decides)."""
    if hashlib.sha256(open(logo, "rb").read()).hexdigest() != LOGO_SHA256:
        fail(f"{logo} is not the game's 1.0.2.1 logo; CrossOver's icon stays")
    out = []
    with tempfile.TemporaryDirectory() as work:
        art = cut_out(logo, work)
        for s in SIZES:
            path = os.path.join(work, f"{s}.bmp")
            r = sips("-s", "format", "bmp", "-z", str(s), str(s), art, "--out", path)
            if r.returncode != 0 or not os.path.isfile(path):
                fail(f"sips could not make the {s} px image from {logo}")
            pixels = bmp_pixels(path, s)
            mask = b"\0" * (((s + 31) // 32) * 4 * s)
            header = struct.pack("<IiiHHIIiiII", 40, s, 2 * s, 1, 32, 0, len(pixels) + len(mask), 0, 0, 0, 0)
            out.append(header + pixels + mask)
    return out


def resources(images, base_rva):
    """The .rsrc section's bytes for the icon images, laid out from RVA base_rva."""
    n = len(images)
    group = struct.pack("<HHH", 0, 1, n)
    for i, (s, img) in enumerate(zip(SIZES, images), start=1):
        group += struct.pack("<BBBBHHIH", s % 256, s % 256, 0, 0, 1, 32, len(img), i)
    datas = images + [group]                     # RT_ICON 1..n, then the group

    def directory(entries):                      # entries: [(id, offset-with-flags)]
        return struct.pack("<IIHHHH", 0, 0, 0, 0, 0, len(entries)) + b"".join(
            struct.pack("<II", ident, off) for ident, off in entries)

    dir_size = lambda k: 16 + 8 * k
    # Layout: root, type dirs (icon, group), name dirs (n icons + 1 group), language dirs (n + 1),
    # data entries (n + 1), then the data.
    root_off = 0
    icon_type_off = root_off + dir_size(2)
    group_type_off = icon_type_off + dir_size(n)
    name_offs = []
    at = group_type_off + dir_size(1)
    for _ in range(n + 1):                       # one language directory per resource
        name_offs.append(at)
        at += dir_size(1)
    entry_offs = []
    for _ in range(n + 1):
        entry_offs.append(at)
        at += 16
    data_offs = []
    at = align(at, 8)
    for d in datas:
        data_offs.append(at)
        at = align(at + len(d), 8)
    total = at

    sub = 0x80000000
    blob = bytearray(total)
    def put(off, b):
        blob[off:off + len(b)] = b
    put(root_off, directory([(RT_ICON, sub | icon_type_off), (RT_GROUP_ICON, sub | group_type_off)]))
    put(icon_type_off, directory([(i, sub | name_offs[i - 1]) for i in range(1, n + 1)]))
    put(group_type_off, directory([(1, sub | name_offs[n])]))
    for k in range(n + 1):
        put(name_offs[k], directory([(LANG, entry_offs[k])]))
        put(entry_offs[k], struct.pack("<IIII", base_rva + data_offs[k], len(datas[k]), 0, 0))
        put(data_offs[k], datas[k])
    return bytes(blob)


def main():
    if len(sys.argv) != 4:
        fail("usage: set-icon.py <program.exe> <logo.png> <out.exe>")
    exe, logo, out = sys.argv[1:]
    if not os.path.isfile(logo):
        fail(f"no image at {logo}")
    pe = bytearray(open(exe, "rb").read())
    if pe[:2] != b"MZ":
        fail("not a Windows program")
    nt = struct.unpack_from("<I", pe, 0x3C)[0]
    if pe[nt:nt + 4] != b"PE\0\0":
        fail("no PE header")
    coff = nt + 4
    nsec = struct.unpack_from("<H", pe, coff + 2)[0]
    opt_size = struct.unpack_from("<H", pe, coff + 16)[0]
    opt = coff + 20
    if struct.unpack_from("<H", pe, opt)[0] != 0x20B:
        fail("not a 64-bit (PE32+) program")
    sec_align, file_align = struct.unpack_from("<II", pe, opt + 32)
    size_of_headers = struct.unpack_from("<I", pe, opt + 60)[0]
    n_dirs = struct.unpack_from("<I", pe, opt + 108)[0]
    if n_dirs < 3:
        fail("no resource directory slot")
    res_dir = opt + 112 + 2 * 8
    if struct.unpack_from("<II", pe, res_dir) != (0, 0):
        fail("the program has resources already")
    sections = opt + opt_size
    table_end = sections + 40 * nsec
    first_raw = min((struct.unpack_from("<I", pe, sections + 40 * i + 20)[0] for i in range(nsec)
                     if struct.unpack_from("<I", pe, sections + 40 * i + 16)[0]), default=size_of_headers)
    if table_end + 40 > min(size_of_headers, first_raw) or any(pe[table_end:table_end + 40]):
        fail("no room for another section header")
    end_va = 0
    for i in range(nsec):
        vsize, va, rawsize = struct.unpack_from("<III", pe, sections + 40 * i + 8)
        end_va = max(end_va, va + max(vsize, rawsize))
    rva = align(end_va, sec_align)
    data = resources(icon_images(logo), rva)
    raw_ptr = align(len(pe), file_align)
    raw_size = align(len(data), file_align)
    header = struct.pack("<8sIIIIIIHHI", b".rsrc\0\0\0", len(data), rva, raw_size, raw_ptr, 0, 0, 0, 0,
                         0x40000040)        # initialised data, readable
    pe[table_end:table_end + 40] = header
    struct.pack_into("<H", pe, coff + 2, nsec + 1)
    struct.pack_into("<I", pe, opt + 56, align(rva + len(data), sec_align))   # SizeOfImage
    struct.pack_into("<I", pe, opt + 64, 0)                                    # CheckSum: not checked
    struct.pack_into("<II", pe, res_dir, rva, len(data))
    pe += b"\0" * (raw_ptr - len(pe))
    pe += data + b"\0" * (raw_size - len(data))
    tmp = out + ".tmp"
    open(tmp, "wb").write(pe)
    os.replace(tmp, out)
    sizes = ", ".join(f"{s} px" for s in SIZES)
    print(f"set-icon: {os.path.basename(out)} with {os.path.basename(logo)} as its icon ({sizes})")


if __name__ == "__main__":
    main()
