#!/usr/bin/env python3
"""Flat binary (linked at address 0) -> '<byte addr> <word>' lines for mem_model::load_hex."""
import sys

def main(src, dst):
    data = open(src, 'rb').read()
    data += b'\0' * (-len(data) % 4)
    with open(dst, 'w') as f:
        for a in range(0, len(data), 4):
            w = int.from_bytes(data[a:a + 4], 'little')
            if w:
                f.write(f'{a:08x} {w:08x}\n')

if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
