FROM grafana/promtail:3.1.1 AS promtailbin

FROM alpine:3.20

RUN apk add --no-cache \
    iproute2 \
    curl \
    ca-certificates

RUN mkdir -p /etc/promtail /tmp/promtail

COPY --from=promtailbin /usr/bin/promtail /usr/bin/promtail
COPY promtail-config.yml /etc/promtail/config.yml

ENV LOKI_PUSH_URL="http://loki:3100/loki/api/v1/push"

ENTRYPOINT ["/usr/bin/promtail"]
CMD ["-config.file=/etc/promtail/config.yml", "-config.expand-env=true"]
