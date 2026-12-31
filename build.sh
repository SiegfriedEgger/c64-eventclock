#!/bin/bash
# Baut die C64-Uhr: uhra.s -> UHR.prg -> uhr.d64
# Benötigt: cc65 (ca65, ld65), VICE-Tools (c1541)
set -e
cd "$(dirname "$0")"

ca65 --cpu 6502 uhra.s -o uhra.o -l uhra.lst
ld65 -C c64uhr.cfg -m uhra.map -o uhra.bin uhra.o

# PRG = Ladeadresse $0801 + BASIC-Stub "10 SYS 2064" (12 Byte) + 3 Nullbytes + Maschinencode ab $0810
python3 - <<'EOF'
stub = bytes([0x0B, 0x08, 0x0A, 0x00, 0x9E, 0x32, 0x30, 0x36, 0x34, 0x00, 0x00, 0x00])
code = open("uhra.bin", "rb").read()
open("UHR.prg", "wb").write(bytes([0x01, 0x08]) + stub + bytes(3) + code)
EOF

rm -f uhr.d64
c1541 -format "uhr,01" d64 uhr.d64 -write UHR.prg uhr
echo "Fertig: UHR.prg und uhr.d64 (in VICE: Autostart disk image, dann Zeit eingeben)"
