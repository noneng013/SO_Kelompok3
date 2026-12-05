# Dockerfile - gateway IoT (Mosquitto + dashboard) berbasis Ubuntu
FROM ubuntu:26.04
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      mosquitto python3 python3-paho-mqtt procps iproute2 \
 && rm -rf /var/lib/apt/lists/*
COPY mosquitto.conf /etc/mosquitto/mosquitto.conf
COPY dashboard.py entrypoint.sh /app/
RUN chmod +x /app/entrypoint.sh
EXPOSE 1883 8080
ENTRYPOINT ["/app/entrypoint.sh"]
