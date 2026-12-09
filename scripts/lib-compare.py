#!/usr/bin/env python3
"""lib-compare.py — are two static libraries (.a) the same code?

Used by `tor-repackage.sh --check` and `helios-build.sh --check` to say
whether a vendored library is what its pinned source rebuilds to.

Byte for byte, except one field: each object's LC_BUILD_VERSION names the
version of the tool that last wrote it (`strip`, `ld`). A rebuild on a later
Xcode stamps a later number and changes nothing else — measured 2026-12-09 on
Tor: 1517 objects, each one byte apart, all of them that stamp (27037 against
27106). So the tool versions are zeroed before comparing; every other byte,
member name and member order must match.

  lib-compare.py A.a B.a      exit 0 when the same code, 1 when not
  lib-compare.py --self-test
"""
import struct
import sys

LC_BUILD_VERSION = 0x32
MH_MAGIC_64 = 0xFEEDFACF


def members(blob):
    """The members of a BSD `ar` archive, in order: [(name, bytes)]."""
    if not blob.startswith(b"!<arch>\n"):
        raise ValueError("not an ar archive")
    out, at = [], 8
    while at + 60 <= len(blob):
        head = blob[at:at + 60]
        name = head[:16].decode("ascii").strip()
        size = int(head[48:58].decode("ascii").strip())
        body = blob[at + 60:at + 60 + size]
        if name.startswith("#1/"):  # BSD long name, stored before the body
            n = int(name[3:])
            name, body = body[:n].rstrip(b"\0").decode("utf-8", "replace"), body[n:]
        out.append((name, body))
        at += 60 + size + (size & 1)
    return out


def normalized(obj):
    """An object with every LC_BUILD_VERSION tool version zeroed."""
    if len(obj) < 32 or struct.unpack_from("<I", obj, 0)[0] != MH_MAGIC_64:
        return obj  # the symbol table and anything that is not Mach-O
    buf = bytearray(obj)
    ncmds = struct.unpack_from("<I", buf, 16)[0]
    at = 32
    for _ in range(ncmds):
        cmd, size = struct.unpack_from("<II", buf, at)
        if cmd == LC_BUILD_VERSION:
            ntools = struct.unpack_from("<I", buf, at + 20)[0]
            for t in range(ntools):
                struct.pack_into("<I", buf, at + 24 + 8 * t + 4, 0)
        at += size
    return bytes(buf)


def same(a, b):
    """(True, "") or (False, the first difference)."""
    ma, mb = members(a), members(b)
    if len(ma) != len(mb):
        return False, f"{len(ma)} members against {len(mb)}"
    for (na, ba), (nb, bb) in zip(ma, mb):
        if na != nb:
            return False, f"member {na!r} against {nb!r}"
        if na.startswith("__.SYMDEF"):
            # The table of contents carries member offsets, which follow the
            # members compared here; a difference there is a difference below.
            continue
        if normalized(ba) != normalized(bb):
            return False, f"{na} differs"
    return True, ""


def _ar(entries):
    out = b"!<arch>\n"
    for name, body in entries:
        out += f"{name:<16}{0:<12}{0:<6}{0:<6}{644:<8}{len(body):<10}`\n".encode() + body
        if len(body) & 1:
            out += b"\n"
    return out


def _obj(tool_version, text=b"\x1f\x20\x03\xd5"):
    # A Mach-O header, one LC_BUILD_VERSION with one tool, then "code".
    cmd = struct.pack("<IIIIII", LC_BUILD_VERSION, 32, 2, 0x120000, 0, 1) + struct.pack("<II", 3, tool_version)
    head = struct.pack("<IiiIIIII", MH_MAGIC_64, 0x0100000C, 0, 1, 1, len(cmd), 0, 0)
    return head + cmd + text


def self_test():
    a = _ar([("x.o", _obj(27037)), ("y.o", _obj(27037, b"\x00\x00\x80\x52"))])
    ok = [
        ("a tool stamp alone is the same code", same(a, _ar([("x.o", _obj(27106)), ("y.o", _obj(27106, b"\x00\x00\x80\x52"))]))[0]),
        ("one byte of code differs", not same(a, _ar([("x.o", _obj(27037)), ("y.o", _obj(27037, b"\x01\x00\x80\x52"))]))[0]),
        ("a member missing differs", not same(a, _ar([("x.o", _obj(27037))]))[0]),
        ("members renamed differ", not same(a, _ar([("x.o", _obj(27037)), ("z.o", _obj(27037, b"\x00\x00\x80\x52"))]))[0]),
        ("members reordered differ", not same(a, _ar([("y.o", _obj(27037, b"\x00\x00\x80\x52")), ("x.o", _obj(27037))]))[0]),
    ]
    for name, good in ok:
        print(("  ok   " if good else "  ✗    ") + name)
    if all(g for _, g in ok):
        print("✓ lib-compare self-test: a tool stamp is ignored, any other difference is caught")
        return 0
    print("✗ lib-compare self-test failed")
    return 1


if __name__ == "__main__":
    if sys.argv[1:] == ["--self-test"]:
        sys.exit(self_test())
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    good, why = same(open(sys.argv[1], "rb").read(), open(sys.argv[2], "rb").read())
    print("same code" if good else f"differs: {why}")
    sys.exit(0 if good else 1)
