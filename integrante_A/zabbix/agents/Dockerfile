ARG BASE_IMAGE
FROM ${BASE_IMAGE}

USER root

RUN set -eux; \
    if command -v apk >/dev/null 2>&1; then \
        RELEASE="$(cut -d. -f1,2 /etc/alpine-release)"; \
        apk add --no-cache \
          --repository "https://dl-cdn.alpinelinux.org/alpine/v${RELEASE}/community" \
          zabbix-agent2; \
    elif command -v apt-get >/dev/null 2>&1; then \
        apt-get update; \
        DEBIAN_FRONTEND=noninteractive apt-get install -y \
          --no-install-recommends zabbix-agent2; \
        rm -rf /var/lib/apt/lists/*; \
    else \
        echo "Distribuicao nao suportada"; \
        exit 1; \
    fi

RUN zabbix_agent2 -V
