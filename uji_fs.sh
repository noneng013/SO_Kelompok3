#!/usr/bin/env bash
# uji_fs.sh - uji file system pada "kartu SD virtual" (image + loop device)
# pemakaian: sudo ./uji_fs.sh siapkan|beban|crash-mulai|crash-periksa|bersih
# variabel opsional: FS_LIST, SIZE (mis. 1G), BARIS, DURASI (detik)
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
IMG="$DIR/img"
MNT="/mnt/k4"
PROG="/run/k4"
LOGGER="$DIR/sensor_logger.py"
FS_LIST="${FS_LIST:-ext4-journal ext4-nojournal f2fs xfs btrfs vfat exfat}"
SIZE="${SIZE:-1G}"
BARIS="${BARIS:-5000}"
DURASI="${DURASI:-10}"

[ "$(id -u)" -eq 0 ] || { echo "Jalankan dengan sudo."; exit 1; }

alat_mkfs() {
  case "$1" in
    ext4-*) echo mkfs.ext4 ;;  f2fs) echo mkfs.f2fs ;;
    xfs) echo mkfs.xfs ;;      btrfs) echo mkfs.btrfs ;;
    vfat) echo mkfs.vfat ;;    exfat) echo mkfs.exfat ;;
  esac
}

buat_fs() {  # $1 = nama konfigurasi, $2 = perangkat loop
  case "$1" in
    ext4-journal)   mkfs.ext4 -F -q "$2" ;;
    ext4-nojournal) mkfs.ext4 -F -q -O ^has_journal "$2" ;;
    f2fs)           mkfs.f2fs -f -q "$2" ;;
    xfs)            mkfs.xfs -f -q "$2" ;;
    btrfs)          mkfs.btrfs -f -q "$2" ;;
    vfat)           mkfs.vfat -F 32 "$2" ;;
    exfat)          mkfs.exfat "$2" ;;
  esac
}

periksa_fs() {  # pemeriksaan tanpa memperbaiki; kode keluar 0 = bersih
  case "$1" in
    ext4-*) e2fsck -fn "$2" ;;      f2fs) fsck.f2fs "$2" ;;
    xfs) xfs_repair -n "$2" ;;      btrfs) btrfs check --readonly "$2" ;;
    vfat) fsck.vfat -n "$2" ;;      exfat) fsck.exfat -n "$2" ;;
  esac
}

loop_dari() { losetup -j "$IMG/$1.img" | head -1 | cut -d: -f1; }

cmd_bersih() {
  for nama in $FS_LIST; do
    mountpoint -q "$MNT/$nama" && umount "$MNT/$nama"
    for d in $(losetup -j "$IMG/$nama.img" | cut -d: -f1); do
      losetup -d "$d"
    done
    rm -f "$IMG/$nama.img"
  done
  [ "${1:-}" = quiet ] || echo "Bersih."
}

cmd_siapkan() {
  cmd_bersih quiet
  mkdir -p "$IMG" "$MNT" "$PROG"
  echo "fs,ukuran_mib,tersedia_mib,mkfs_detik" > "$DIR/hasil_kapasitas.csv"
  for nama in $FS_LIST; do
    alat=$(alat_mkfs "$nama")
    if ! command -v "$alat" >/dev/null; then
      echo "[lewati] $nama: $alat tidak ada"; continue
    fi
    img="$IMG/$nama.img"; mp="$MNT/$nama"
    truncate -s "$SIZE" "$img"
    dev=$(losetup -f --show "$img") || { echo "[gagal] losetup"; continue; }
    t0=$(date +%s.%N)
    if ! buat_fs "$nama" "$dev" >/dev/null 2>&1; then
      echo "[gagal] mkfs $nama"; losetup -d "$dev"; continue
    fi
    t1=$(date +%s.%N)
    mkdir -p "$mp"
    if ! mount -o noatime "$dev" "$mp"; then
      echo "[gagal] mount $nama"; losetup -d "$dev"; continue
    fi
    ukuran=$(df -B1M --output=size "$mp" | tail -1 | tr -d ' ')
    sedia=$(df -B1M --output=avail "$mp" | tail -1 | tr -d ' ')
    dt=$(awk -v a="$t0" -v b="$t1" 'BEGIN{printf "%.2f", b-a}')
    echo "$nama,$ukuran,$sedia,$dt" >> "$DIR/hasil_kapasitas.csv"
    echo "[ok] $nama: $dev -> $mp"
  done
  column -t -s, "$DIR/hasil_kapasitas.csv" 2>/dev/null
  df -hT | grep "$MNT"
  chown -R "${SUDO_USER:-root}" "$DIR" 2>/dev/null
}

cmd_beban() {
  out="$DIR/hasil_beban.csv"
  echo "fs,fsync,baris,byte,jml_fsync,detik,io_tulis,kib_blok,waf" > "$out"
  for nama in $FS_LIST; do
    mp="$MNT/$nama"
    mountpoint -q "$mp" || { echo "[lewati] $nama tidak dipasang"; continue; }
    st="/sys/block/$(basename "$(loop_dari "$nama")")/stat"
    for tiap in 1 60; do
      rm -f "$mp/log_f$tiap.csv"; sync
      w0=$(awk '{print $7}' "$st"); i0=$(awk '{print $5}' "$st")
      hasil=$(python3 "$LOGGER" "$mp/log_f$tiap.csv" "$BARIS" "$tiap")
      sync
      w1=$(awk '{print $7}' "$st"); i1=$(awk '{print $5}' "$st")
      IFS=, read -r n byte nf det <<< "$hasil"
      awk -v f="$nama" -v t="$tiap" -v n="$n" -v b="$byte" -v nf="$nf" \
          -v d="$det" -v w="$((w1-w0))" -v io="$((i1-i0))" 'BEGIN{
        kib = w*512/1024
        printf "%s,%s,%s,%s,%s,%s,%s,%.0f,%.1f\n",
               f, t, n, b, nf, d, io, kib, kib*1024/b
      }' >> "$out"
    done
  done
  column -t -s, "$out" 2>/dev/null || cat "$out"
  chown -R "${SUDO_USER:-root}" "$DIR" 2>/dev/null
}

cmd_crash_mulai() {
  echo "PERHATIAN: VM akan di-restart paksa tanpa sync (sysrq-b)."
  echo "Simpan pekerjaan lain. Tekan Enter untuk lanjut, Ctrl+C untuk batal."
  read -r _
  cmd_siapkan >/dev/null
  pids=""
  for nama in $FS_LIST; do
    mp="$MNT/$nama"; mountpoint -q "$mp" || continue
    python3 "$LOGGER" "$mp/crash.log" 10000000 60 0.002 "$PROG/$nama.prog" \
      >/dev/null 2>&1 &
    pids="$pids $!"
  done
  echo "Logger berjalan $DURASI detik ..."; sleep "$DURASI"
  kill -STOP $pids
  echo "Progres saat daya diputus:"
  for nama in $FS_LIST; do
    [ -f "$PROG/$nama.prog" ] || continue
    read -r tulis fsy < "$PROG/$nama.prog"
    printf "  %-15s tertulis=%-7s terfsync=%s\n" "$nama" "$tulis" "$fsy"
  done
  if [ "${TANPA_CRASH:-0}" = 1 ]; then   # hanya untuk uji mekanik skrip
    kill -9 $pids; sleep 1; cmd_bersih_loop; return
  fi
  echo "Daya diputus sekarang."
  echo 1 > /proc/sys/kernel/sysrq
  echo b > /proc/sysrq-trigger
}

cmd_bersih_loop() {  # lepas mount dan loop tanpa menghapus image
  for nama in $FS_LIST; do
    mountpoint -q "$MNT/$nama" && umount "$MNT/$nama"
    for d in $(losetup -j "$IMG/$nama.img" | cut -d: -f1); do
      losetup -d "$d"
    done
  done
}

cmd_crash_periksa() {
  out="$DIR/hasil_crash.csv"
  echo "fs,mount,baris_file,baris_utuh,fsck_kode" > "$out"
  for nama in $FS_LIST; do
    img="$IMG/$nama.img"; [ -f "$img" ] || continue
    mp="$MNT/$nama"; mkdir -p "$mp"
    dev=$(losetup -f --show "$img")
    if mount -o noatime "$dev" "$mp" 2>/dev/null; then
      m=ok; log="$mp/crash.log"
      if [ -f "$log" ]; then
        baris=$(wc -l < "$log")
        utuh=$(awk -F, '$1==NR && NF==4 {n++; next} {exit}
                        END{print n+0}' "$log")
      else
        baris=0; utuh=0
      fi
      umount "$mp"
    else
      m=gagal; baris=-; utuh=-
    fi
    periksa_fs "$nama" "$dev" >/dev/null 2>&1; kode=$?
    losetup -d "$dev"
    echo "$nama,$m,$baris,$utuh,$kode" >> "$out"
  done
  column -t -s, "$out" 2>/dev/null || cat "$out"
  chown -R "${SUDO_USER:-root}" "$DIR" 2>/dev/null
}

case "${1:-}" in
  siapkan)       cmd_siapkan ;;
  beban)         cmd_beban ;;
  crash-mulai)   cmd_crash_mulai ;;
  crash-periksa) cmd_crash_periksa ;;
  bersih)        cmd_bersih ;;
  *) sed -n '2,5p' "$0" ;;
esac
