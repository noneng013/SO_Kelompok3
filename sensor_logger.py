#!/usr/bin/env python3
# sensor_logger.py - pencatat log sensor sintetis untuk uji penyimpanan K-4
# pemakaian: python3 sensor_logger.py BERKAS BARIS FSYNC_TIAP [JEDA] [PROGRES]
#   FSYNC_TIAP: 1 = fsync tiap baris, N = tiap N baris, 0 = hanya di akhir
#   JEDA      : detik tidur antar baris (0 = secepat mungkin)
#   PROGRES   : berkas kecil (di tmpfs) berisi "tertulis terfsync"
# keluaran  : satu baris CSV "baris,byte,jumlah_fsync,detik"
import os
import random
import sys
import time

SENSOR = (("kelembapan", 20.0, 80.0), ("suhu", 22.0, 36.0), ("ph", 5.5, 7.5))


def tulis_progres(berkas, tertulis, terfsync):
    with open(berkas, "w") as f:
        f.write("%d %d\n" % (tertulis, terfsync))


def main():
    if len(sys.argv) < 4:
        sys.exit(__doc__)
    path, n, tiap = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
    jeda = float(sys.argv[4]) if len(sys.argv) > 4 else 0.0
    progres = sys.argv[5] if len(sys.argv) > 5 else None
    acak = random.Random(43)
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_APPEND, 0o644)
    byte, jml_fsync, terfsync = 0, 0, 0
    t0 = time.perf_counter()
    try:
        for i in range(1, n + 1):
            nama, lo, hi = SENSOR[i % 3]
            baris = "%d,%d,%s,%.1f\n" % (i, int(time.time()), nama,
                                         acak.uniform(lo, hi))
            data = baris.encode()
            os.write(fd, data)
            byte += len(data)
            if tiap and i % tiap == 0:
                os.fsync(fd)
                jml_fsync += 1
                terfsync = i
            if progres and i % 20 == 0:
                tulis_progres(progres, i, terfsync)
            if jeda:
                time.sleep(jeda)
        os.fsync(fd)
        jml_fsync += 1
    finally:
        os.close(fd)
    print("%d,%d,%d,%.3f" % (n, byte, jml_fsync, time.perf_counter() - t0))


if __name__ == "__main__":
    main()
