"""Create the web-only mobile update without changing the published desktop pack."""
import argparse
import hashlib
from pathlib import Path
from struct import pack

KEY = 48

def delta(old, new):
    index = {}
    for i in range(0, len(old) - KEY + 1, 2048):
        k = old[i:i + KEY]
        if len(set(k)) > 6:
            index.setdefault(k, []).append(i)
    out = bytearray()
    pos = 0
    literal = 0
    while pos < len(new) - KEY:
        choices = index.get(new[pos:pos + KEY], ())
        if len(choices) > 50:
            choices = ()
        best = 0
        place = 0
        for hit in choices:
            end = KEY
            while end + 8192 <= min(len(old) - hit, len(new) - pos) and old[hit + end:hit + end + 8192] == new[pos + end:pos + end + 8192]:
                end += 8192
            limit = min(len(old) - hit, len(new) - pos, end + 8192)
            while end < limit and old[hit + end] == new[pos + end]:
                end += 1
            if end > best:
                best, place = end, hit
        if best >= 100:
            while pos > literal and place > 0 and new[pos - 1] == old[place - 1]:
                pos -= 1
                place -= 1
                best += 1
            if pos > literal:
                out.extend(pack('<BI', 1, pos - literal))
                out.extend(new[literal:pos])
            out.extend(pack('<BII', 0, place, best))
            pos += best
            literal = pos
        else:
            pos += 1
    if literal < len(new):
        out.extend(pack('<BI', 1, len(new) - literal))
        out.extend(new[literal:])
    return out

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('desktop', type=Path)
    parser.add_argument('mobile', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    old, new = (p.read_bytes() for p in (args.desktop, args.mobile))
    diff = delta(old, new)
    header = b'SDE1' + pack('<II', len(old), len(new)) + hashlib.sha256(old).digest() + hashlib.sha256(new).digest()
    args.output.write_bytes(header + diff)
    print('mobile delta:', len(header + diff), 'bytes')
if __name__ == '__main__':
    main()
