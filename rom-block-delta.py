#!/usr/bin/env python3
"""Build/apply a bounded block delta for a same-size ROM image."""
import argparse
import gzip
import hashlib
import os
from pathlib import Path
import struct
import tempfile

BLOCK = 4096
CHUNK = 1024 * 1024
HEADER = struct.Struct(">8sQ32s32s")
INDEX = struct.Struct(">Q")
MAGIC = b"NOS5BD01"
END = (1 << 64) - 1

def digest(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for data in iter(lambda: f.read(CHUNK), b""):
            h.update(data)
    return h.digest()

def build(base, target, delta):
    size = base.stat().st_size
    if size == 0 or size % BLOCK or target.stat().st_size != size:
        raise ValueError("Images must have equal positive block-aligned sizes")
    before, after = digest(base), digest(target)
    count = 0
    with open(delta, "xb") as raw, gzip.GzipFile(filename="", fileobj=raw, mode="wb", mtime=0) as out:
        out.write(HEADER.pack(MAGIC, size, before, after))
        with base.open("rb") as a, target.open("rb") as b:
            for offset in range(0, size, CHUNK):
                old, new = a.read(CHUNK), b.read(CHUNK)
                if len(old) != len(new) or not old:
                    raise ValueError("Images changed during build")
                if old == new:
                    continue
                for pos in range(0, len(old), BLOCK):
                    if old[pos:pos+BLOCK] != new[pos:pos+BLOCK]:
                        out.write(INDEX.pack((offset + pos) // BLOCK))
                        out.write(new[pos:pos+BLOCK])
                        count += 1
        out.write(INDEX.pack(END))
    if digest(base) != before or digest(target) != after:
        raise ValueError("Images changed during build")
    print(f"Changed blocks: {count}; patch bytes: {delta.stat().st_size}")

def exact(f, n):
    data = f.read(n)
    if len(data) != n:
        raise ValueError("Truncated delta")
    return data

def apply(base, delta, dest):
    if dest.exists():
        raise FileExistsError(dest)
    temp = None
    try:
        with gzip.open(delta, "rb") as patch:
            magic, size, before, after = HEADER.unpack(exact(patch, HEADER.size))
            if magic != MAGIC or size == 0 or size % BLOCK or base.stat().st_size != size:
                raise ValueError("Invalid patch header or base size")
            if digest(base) != before:
                raise ValueError("Wrong original image")
            with tempfile.NamedTemporaryFile(dir=dest.parent, prefix=".product-", delete=False) as out:
                temp = Path(out.name)
                with base.open("rb") as src:
                    for data in iter(lambda: src.read(CHUNK), b""):
                        out.write(data)
                last = -1
                while True:
                    index, = INDEX.unpack(exact(patch, INDEX.size))
                    if index == END:
                        break
                    if index <= last or index >= size // BLOCK:
                        raise ValueError("Invalid or out-of-order block")
                    out.seek(index * BLOCK)
                    out.write(exact(patch, BLOCK))
                    last = index
                if patch.read(1):
                    raise ValueError("Trailing patch data")
                out.flush()
                os.fsync(out.fileno())
            if temp.stat().st_size != size or digest(temp) != after:
                raise ValueError("Reconstructed image failed integrity check")
            os.link(temp, dest)
            print("Reconstructed exact target:", after.hex())
    finally:
        if temp is not None:
            temp.unlink(missing_ok=True)

def main():
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="mode", required=True)
    for mode in ("build", "apply"):
        p = sub.add_parser(mode)
        for name in (("base", "target", "delta") if mode == "build" else ("base", "delta", "dest")):
            p.add_argument(name, type=Path)
    args = parser.parse_args()
    if args.mode == "build":
        build(args.base, args.target, args.delta)
    else:
        apply(args.base, args.delta, args.dest)

if __name__ == "__main__":
    main()
