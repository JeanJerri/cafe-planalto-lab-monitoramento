FROM grafana/loki:3.1.1 AS lokibin

FROM alpine:3.20

RUN apk add --no-cache \
    iproute2 \
    curl \
    ca-certificates

RUN mkdir -p /etc/loki /loki

COPY --from=lokibin /usr/bin/loki /usr/bin/loki
COPY loki-config.yml /etc/loki/config.yml

EXPOSE 3100

ENTRYPOINT ["/usr/bin/loki"]
CMD ["-config.file=/etc/loki/config.yml"]
