FROM grafana/grafana:11.3.0

USER root

RUN apk add --no-cache iproute2 curl

ENV PROMETHEUS_URL="http://prometheus:9090" \
    LOKI_URL="http://loki:3100"

COPY provisioning /etc/grafana/provisioning
COPY dashboards /etc/grafana/dashboards

EXPOSE 3000
