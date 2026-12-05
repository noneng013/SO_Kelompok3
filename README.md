# Praktikum K-5: Perbandingan Virtual Machine dan Container (Gateway IoT)

Repositori ini berisi skrip pengujian, konfigurasi container, dan data hasil pengukuran perbandingan performa **Virtual Machine (VirtualBox)** dan **Container (Docker)** untuk layanan gateway IoT (MQTT Mosquitto + Web Dashboard).

## Struktur Berkas
- **Layanan & Simulasi:** `dashboard.py`, `sensor_sim.py`, `cek_mqtt.py`
- **Konfigurasi Layanan VM:** `dashboard.service`, `gateway.conf`
- **Pengukuran VM:** `ukur_vm.ps1`, `ukur_vm_guest.sh`, `hasil_vm.csv`
- **Build & Uji Container:** `Dockerfile`, `Dockerfile.alpine`, `entrypoint.sh`, `mosquitto.conf`, `uji_kontainer.sh`
- **Data Hasil Container:** `hasil_image.csv`, `hasil_start.csv`, `hasil_memori.csv`
