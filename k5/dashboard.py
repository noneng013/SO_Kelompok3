#!/usr/bin/env python3
# dashboard.py - dashboard pemantauan gateway IoT kebun pintar (K-5)
# berlangganan topik MQTT dan menampilkan nilai terakhir lewat HTTP
# variabel lingkungan: MQTT_HOST, MQTT_PORT, HTTP_PORT, TOPIK
import html
import json
import os
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import paho.mqtt.client as mqtt

MQTT_HOST = os.environ.get("MQTT_HOST", "127.0.0.1")
MQTT_PORT = int(os.environ.get("MQTT_PORT", "1883"))
HTTP_PORT = int(os.environ.get("HTTP_PORT", "8080"))
TOPIK = os.environ.get("TOPIK", "kebun/#")

DATA = {}            # topik -> {"nilai": teks, "waktu": detik epoch}
JUMLAH = [0]         # jumlah pesan yang pernah diterima
KUNCI = threading.Lock()

def catat(topik, nilai):
    with KUNCI:
        DATA[topik] = {"nilai": nilai, "waktu": time.time()}
        JUMLAH[0] += 1

def on_connect(client, userdata, flags, rc, *extra):
    client.subscribe(TOPIK)

def on_message(client, userdata, msg):
    catat(msg.topic, msg.payload.decode("utf-8", "replace"))

def salinan():
    with KUNCI:
        return JUMLAH[0], {k: dict(v) for k, v in DATA.items()}

def halaman():
    total, data = salinan()
    baris = "".join(
        "<tr><td>%s</td><td>%s</td><td>%.0f detik lalu</td></tr>"
        % (html.escape(t), html.escape(d["nilai"]), time.time() - d["waktu"])
        for t, d in sorted(data.items()))
    return ("<!doctype html><meta charset=utf-8>"
            "<meta http-equiv=refresh content=2>"
            "<title>Dashboard gateway kebun</title>"
            "<h1>Dashboard gateway kebun pintar</h1>"
            "<p>Pesan diterima: %d</p>"
            "<table border=1 cellpadding=4>"
            "<tr><th>Topik</th><th>Nilai</th><th>Terakhir</th></tr>%s"
            "</table>" % (total, baris)).encode("utf-8")

class Handler(BaseHTTPRequestHandler):
    def kirim(self, kode, jenis, isi):
        self.send_response(kode)
        self.send_header("Content-Type", jenis)
        self.send_header("Content-Length", str(len(isi)))
        self.end_headers()
        self.wfile.write(isi)

    def do_GET(self):
        if self.path == "/healthz":
            self.kirim(200, "text/plain", b"ok")
        elif self.path == "/data":
            total, data = salinan()
            isi = json.dumps({"jumlah_pesan": total, "data": data})
            self.kirim(200, "application/json", isi.encode("utf-8"))
        elif self.path == "/":
            self.kirim(200, "text/html; charset=utf-8", halaman())
        else:
            self.kirim(404, "text/plain", b"tidak ada")

    def log_message(self, *args):
        pass

def klien():
    try:
        return mqtt.Client(mqtt.CallbackAPIVersion.VERSION2)
    except AttributeError:       # paho-mqtt versi 1.x
        return mqtt.Client()

def main():
    server = ThreadingHTTPServer(("0.0.0.0", HTTP_PORT), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    c = klien()
    c.on_connect = on_connect
    c.on_message = on_message
    while True:
        try:
            c.connect(MQTT_HOST, MQTT_PORT, 30)
            break
        except OSError:
            time.sleep(1)
    c.loop_forever()

if __name__ == "__main__":
    main()
