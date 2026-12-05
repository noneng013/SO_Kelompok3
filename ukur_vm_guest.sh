#!/usr/bin/env bash
# ukur_vm_guest.sh - ukuran gateway yang berjalan langsung di dalam VM (K-5)
# jalankan di dalam VM setelah boot, saat mosquitto dan dashboard aktif
rss() { ps -o rss= -p "$1" | awk '{printf "%.1f", $1/1024}'; }
echo "== layanan";            systemctl is-active mosquitto dashboard
echo "== kernel";             uname -r
echo "== waktu boot";         systemd-analyze
echo "== memori VM (MiB)";    free -m
echo "== RSS proses gateway (MiB)"
echo "mosquitto  $(rss "$(pgrep -x mosquitto | head -1)")"
echo "dashboard  $(rss "$(pgrep -f /opt/gateway/dashboard.py | head -1)")"
echo "== disk VM";            df -h /
