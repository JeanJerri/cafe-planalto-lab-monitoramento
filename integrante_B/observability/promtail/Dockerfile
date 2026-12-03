FROM grafana/promtail:3.1.1

RUN mkdir -p /etc/promtail /tmp/promtail

COPY promtail-config.yml /etc/promtail/config.yml

ENV LOKI_PUSH_URL="http://loki:3100/loki/api/v1/push"

ENTRYPOINT ["/usr/bin/promtail"]
CMD ["-config.file=/etc/promtail/config.yml", "-config.expand-env=true"]
