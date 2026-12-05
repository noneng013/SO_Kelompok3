#!/bin/sh
# entrypoint.sh - menjalankan broker Mosquitto dan dashboard (satu container)
mosquitto -c /etc/mosquitto/mosquitto.conf &
exec python3 /app/dashboard.py
