#!/usr/bin/env python3
# cek_mqtt.py - menunggu broker MQTT menjawab CONNACK (dan HTTP 200)
# pemakaian: python3 cek_mqtt.py PORT_MQTT [PORT_HTTP] [BATAS_DETIK]
# keluaran : detik sampai siap; kode keluar 1 bila lewat batas
import socket
import sys
import time
import urllib.request

CONNECT = (bytes([0x10, 0x0E, 0, 4]) + b"MQTT" + bytes([4, 2, 0, 60, 0, 2])
           + b"k5")

def mqtt_siap(port):
    try:
        with socket.create_connection(("127.0.0.1", port), timeout=1) as s:
            s.settimeout(1)
            s.sendall(CONNECT)
            return s.recv(4)[:2] == b"\x20\x02"
    except Exception:
        return False

def http_siap(port):
    try:
        url = "http://127.0.0.1:%d/healthz" % port
        with urllib.request.urlopen(url, timeout=1) as r:
            return r.status == 200
    except Exception:
        return False

def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    p_mqtt = int(sys.argv[1])
    p_http = int(sys.argv[2]) if len(sys.argv) > 2 else None
    batas = float(sys.argv[3]) if len(sys.argv) > 3 else 60.0
    t0 = time.perf_counter()
    while time.perf_counter() - t0 < batas:
        if mqtt_siap(p_mqtt) and (p_http is None or http_siap(p_http)):
            print("%.3f" % (time.perf_counter() - t0))
            return
        time.sleep(0.05)
    sys.exit(1)

if __name__ == "__main__":
    main()
