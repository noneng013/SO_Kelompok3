#!/usr/bin/env bash
# uji_kontainer.sh - uji gateway IoT di dalam container Docker (K-5)
# pemakaian: bash uji_kontainer.sh bangun|start|memori|ukuran|batas|
#            namespace|bersih
# variabel opsional: ULANG (ulangan start, bawaan 5), TRAFIK (detik, 30)
set -u
cd "$(dirname "$0")" || exit 1
D=docker
docker info >/dev/null 2>&1 || D="sudo docker"
ULANG="${ULANG:-5}"
TRAFIK="${TRAFIK:-30}"
VARIAN="ubuntu alpine"
PM=11883      # port broker di host VM
PH=18080      # port dashboard di host VM
dockerfile() {
  [ "$1" = alpine ] && echo Dockerfile.alpine || echo Dockerfile
}
tampil() { column -t -s, "$1" 2>/dev/null || cat "$1"; }
selisih() { awk -v a="$1" -v b="$2" 'BEGIN{printf "%.3f", b-a}'; }
jalankan() {  # $1 = nama container, $2 = varian, sisanya = opsi docker
  nama="$1"; v="$2"; shift 2
  $D run -d --name "$nama" "$@" -p $PM:1883 -p $PH:8080 "gateway-iot:$v" \
    >/dev/null
}
cmd_bangun() {
  echo "varian,build_detik,image_mb" > hasil_image.csv
  for v in $VARIAN; do
    t0=$(date +%s.%N)
    if ! $D build -q --no-cache -f "$(dockerfile "$v")" \
         -t "gateway-iot:$v" . >/dev/null; then
      echo "[gagal] build $v"; continue
    fi
    t1=$(date +%s.%N)
    b=$($D image inspect -f '{{.Size}}' "gateway-iot:$v")
    mb=$(awk -v s="$b" 'BEGIN{printf "%.1f", s/1048576}')
    echo "$v,$(selisih "$t0" "$t1"),$mb" >> hasil_image.csv
  done
  tampil hasil_image.csv
  $D image ls gateway-iot
}
cmd_start() {
  echo "varian,ulangan,detik_siap" > hasil_start.csv
  for v in $VARIAN; do
    for i in $(seq 1 "$ULANG"); do
      $D rm -f gw-uji >/dev/null 2>&1
      t0=$(date +%s.%N)
      jalankan gw-uji "$v"
      python3 cek_mqtt.py $PM $PH 60 >/dev/null || echo "[batas waktu]" >&2
      t1=$(date +%s.%N)
      echo "$v,$i,$(selisih "$t0" "$t1")" >> hasil_start.csv
      $D rm -f gw-uji >/dev/null
    done
  done
  tampil hasil_start.csv
  awk -F, 'NR>1{s[$1]+=$3; n[$1]++}
    END{for(v in s) printf "rata-rata %s: %.3f detik\n", v, s[v]/n[v]}' \
    hasil_start.csv
}
cmd_memori() {
  echo "varian,memori,cpu" > hasil_memori.csv
  for v in $VARIAN; do
    $D rm -f gw-uji >/dev/null 2>&1
    jalankan gw-uji "$v"
    python3 cek_mqtt.py $PM $PH 60 >/dev/null
    python3 sensor_sim.py 127.0.0.1 $PM "$TRAFIK" 10 >/dev/null &
    sleep $((TRAFIK / 2))
    st=$($D stats --no-stream --format '{{.MemUsage}}|{{.CPUPerc}}' gw-uji)
    wait
    mem="${st%%|*}"; cpu="${st##*|}"
    echo "$v,${mem%% /*},$cpu" >> hasil_memori.csv
    echo "$v: $(curl -s http://127.0.0.1:$PH/data | head -c 120)"
    $D rm -f gw-uji >/dev/null
  done
  tampil hasil_memori.csv
}
cmd_ukuran() {
  $D image ls gateway-iot
  $D system df
  jalankan gw-uji ubuntu; sleep 3
  $D ps -s --filter name=gw-uji --format 'lapisan tulis container: {{.Size}}'
  $D rm -f gw-uji >/dev/null
  $D history gateway-iot:ubuntu
}
cmd_batas() {
  $D rm -f gw-batas gw-oom gw-cpu0 gw-cpu5 >/dev/null 2>&1
  jalankan gw-batas ubuntu --memory=64m --memory-swap=64m --cpus=0.5 \
    --pids-limit=100
  id=$($D inspect -f '{{.Id}}' gw-batas)
  cg=""
  for p in /sys/fs/cgroup/system.slice/docker-$id.scope \
           /sys/fs/cgroup/docker/$id; do
    [ -d "$p" ] && cg="$p"
  done
  echo "cgroup: ${cg:-tidak ditemukan}"
  for f in memory.max memory.swap.max cpu.max pids.max; do
    printf "%-16s %s\n" "$f" "$(cat "$cg/$f" 2>/dev/null)"
  done
  echo "--- uji memori: alokasi 200 MiB pada batas 64 MiB"
  $D run --name gw-oom --memory=64m --memory-swap=64m --entrypoint python3 \
    gateway-iot:ubuntu -c "b = bytearray(200*1024*1024); print('selesai')"
  echo "kode keluar: $? (137 = dihentikan OOM killer)"
  echo "OOMKilled: $($D inspect -f '{{.State.OOMKilled}}' gw-oom)"
  echo "--- uji CPU: loop sibuk tanpa batas dan dengan --cpus=0.5"
  $D run -d --name gw-cpu0 --entrypoint sh gateway-iot:ubuntu \
    -c 'while :; do :; done' >/dev/null
  $D run -d --name gw-cpu5 --cpus=0.5 --entrypoint sh gateway-iot:ubuntu \
    -c 'while :; do :; done' >/dev/null
  sleep 5
  $D stats --no-stream --format '{{.Name}} {{.CPUPerc}}' gw-cpu0 gw-cpu5
  $D rm -f gw-batas gw-oom gw-cpu0 gw-cpu5 >/dev/null
}
cmd_namespace() {
  $D rm -f gw-ns >/dev/null 2>&1
  jalankan gw-ns ubuntu; sleep 2
  pid=$($D inspect -f '{{.State.Pid}}' gw-ns)
  echo "PID host proses utama container: $pid"
  echo "--- PID namespace: proses di dalam container"
  $D exec gw-ns ps -ef
  echo "--- UTS: hostname"
  echo "container: $($D exec gw-ns hostname)   host: $(hostname)"
  echo "--- NET: antarmuka jaringan"
  $D exec gw-ns ip -br addr; ip -br addr
  echo "--- kernel"
  echo "container: $($D exec gw-ns uname -r)   host: $(uname -r)"
  echo "--- inode namespace (sama = tidak terisolasi)"
  for n in pid net mnt uts ipc user cgroup; do
    printf "%-7s host=%s  container=%s\n" "$n" \
      "$(sudo readlink /proc/self/ns/$n)" "$(sudo readlink /proc/$pid/ns/$n)"
  done
  echo "--- namespace tanpa Docker (unshare)"
  sudo unshare --fork --pid --mount-proc --uts --net sh -c \
    'hostname ns-demo; echo "hostname: $(hostname)"; ps -ef; ip -br link'
  echo "hostname host tetap: $(hostname)"
  $D rm -f gw-ns >/dev/null
}
cmd_bersih() {
  $D rm -f gw-uji gw-batas gw-oom gw-ns gw-cpu0 gw-cpu5 >/dev/null 2>&1
  $D rmi gateway-iot:ubuntu gateway-iot:alpine >/dev/null 2>&1
  echo "Bersih."
}
case "${1:-}" in
  bangun) cmd_bangun ;;     start) cmd_start ;;
  memori) cmd_memori ;;     ukuran) cmd_ukuran ;;
  batas) cmd_batas ;;       namespace) cmd_namespace ;;
  bersih) cmd_bersih ;;
  *) sed -n '2,5p' "$0" ;;
esac
