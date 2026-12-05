#!/usr/bin/env python3
# sensor_sim.py - penerbit data sensor kebun (simulasi) ke broker MQTT
# pemakaian: python3 sensor_sim.py HOST PORT DETIK LAJU_PER_DETIK
import random
import sys
import time
import paho.mqtt.client as mqtt

TOPIK = (("kebun/zona1/kelembapan", 20.0, 80.0),
         ("kebun/zona1/suhu", 22.0, 36.0),
         ("kebun/zona2/ph", 5.5, 7.5))

def klien():
    try:
        return mqtt.Client(mqtt.CallbackAPIVersion.VERSION2)
    except AttributeError:       # paho-mqtt versi 1.x
        return mqtt.Client()

def main():
    if len(sys.argv) < 5:
        sys.exit(__doc__)
    host, port = sys.argv[1], int(sys.argv[2])
    detik, laju = float(sys.argv[3]), float(sys.argv[4])
    c = klien()
    c.connect(host, port, 30)
    c.loop_start()
    acak = random.Random(5)
    n, akhir = 0, time.time() + detik
    while time.time() < akhir:
        topik, lo, hi = TOPIK[n % 3]
        c.publish(topik, "%.1f" % acak.uniform(lo, hi))
        n += 1
        time.sleep(1.0 / laju)
    time.sleep(0.5)
    c.loop_stop()
    c.disconnect()
    print("terkirim %d pesan dalam %.0f detik" % (n, detik))

if __name__ == "__main__":
    main()
