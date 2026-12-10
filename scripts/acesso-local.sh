#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

SERVICOS=(prometheus grafana loki web-gateway cadvisor)

tcp_aberto() {
    timeout 2 bash -c \
      'exec 3<>"/dev/tcp/$1/$2"' _ "$1" "$2" \
      >/dev/null 2>&1
}

encerrar() {
    if [ -d /run/systemd/system ]; then
        for SERVICO in "${SERVICOS[@]}"; do
            UNIT="cafeplanalto-local-${SERVICO}.service"

            systemctl stop "$UNIT" >/dev/null 2>&1 || true

            if systemctl is-active --quiet "$UNIT"; then
                echo "ERRO: nao foi possivel encerrar $UNIT"
                return 1
            fi
        done
    fi
}

if [ "${1:-}" = "down" ]; then
    encerrar
    exit 0
fi

if [ "${1:-}" != "up" ]; then
    echo "Uso: $0 up|down"
    exit 1
fi

encerrar

PORTAS=$(
    cd "$ROOT_DIR/integrante_B"

    docker compose \
      -f docker-compose.integracao.yml \
      config --format json |
    python3 -c '
import json
import sys

services = json.load(sys.stdin)["services"]

defaults = [
    ("prometheus", 9090, 9090),
    ("grafana", 3000, 3000),
    ("loki", 3100, 3100),
    ("web-gateway", 8088, 8088),
    ("cadvisor", 8085, 8080),
]

for name, local, internal in defaults:
    for service in services.values():
        if service.get("container_name") == "cafeplanalto-clab-" + name:
            for port in service.get("ports", []):
                if int(port["target"]) == internal:
                    local = int(port.get("published", local))
                    break
    print(name, local, internal)
'
)

while read -r SERVICO LOCAL INTERNA; do

    if tcp_aberto 127.0.0.1 "$LOCAL"; then
        echo "[OK] $SERVICO: porta $LOCAL acessivel"
        continue
    fi

    command -v socat >/dev/null || {
        echo "ERRO: instale socat"
        exit 1
    }

    if [ ! -d /run/systemd/system ]; then
        echo "ERRO: systemd indisponivel para o encaminhamento"
        exit 1
    fi

    CONTAINER="cafeplanalto-clab-$SERVICO"

    IP=$(docker inspect "$CONTAINER" \
      --format '{{(index .NetworkSettings.Networks "obs-acesso").IPAddress}}')

    test -n "$IP"

    UNIT="cafeplanalto-local-${SERVICO}.service"

    systemd-run --quiet --collect \
      --unit="$UNIT" \
      --property=Type=exec \
      "$(command -v socat)" \
      "TCP4-LISTEN:$LOCAL,bind=127.0.0.1,reuseaddr,fork" \
      "TCP4:$IP:$INTERNA"

    for TENTATIVA in {1..10}; do
        if tcp_aberto 127.0.0.1 "$LOCAL"; then
            break
        fi
        sleep 1
    done

    systemctl is-active --quiet "$UNIT"
    tcp_aberto 127.0.0.1 "$LOCAL"

    echo "[OK] $SERVICO: localhost:$LOCAL -> $IP:$INTERNA"

done <<< "$PORTAS"
