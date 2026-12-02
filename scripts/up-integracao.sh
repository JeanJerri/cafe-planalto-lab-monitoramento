#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
cd "$ROOT_DIR"

trap 'echo "ERRO na linha $LINENO ao subir ambiente integrado."' ERR

if [ "$EUID" -ne 0 ]; then
    echo "ERRO: Execute com sudo bash scripts/up-integracao.sh (ou make up)" >&2
    exit 1
fi

DOCKER_OS="$(docker info --format '{{.OperatingSystem}}' 2>/dev/null || true)"
if [ -f /var/run/docker-desktop-proxy.pid ] || [ "$DOCKER_OS" = "Docker Desktop" ]; then
    echo "ERRO: Docker Desktop detectado em /var/run/docker.sock ($DOCKER_OS)." >&2
    echo "Feche o Docker Desktop no Windows (ou desative a WSL Integration), depois execute:" >&2
    echo "  sudo systemctl stop docker.service docker.socket && sudo systemctl start docker.socket docker.service" >&2
    echo "E rode 'make up' novamente." >&2
    exit 1
fi

FORCE_BUILD=0
if [ "${1:-}" = "--build" ]; then
    FORCE_BUILD=1
fi

log() {
    printf '\n=== %s ===\n' "$1"
}

log "1. Liberando portas locais e conciliando macvlan zabbix-gerencia"
# Derruba eventual stack local de desenvolvimento para liberar portas (:8088, :9090, :9093, :3000, :3100, :8085)
(cd integrante_B && docker compose -f docker-compose.yml down >/dev/null 2>&1) || true

# Remove temporariamente os conteineres da Parte B (preservando volumes!) para que o start-lab.sh
# da Integrante A nao encontre membros extras na rede macvlan zabbix-gerencia ao reconciliar bridges apos reboot.
(cd integrante_B && docker compose -f docker-compose.integracao.yml down >/dev/null 2>&1) || true

log "2. Subindo infraestrutura, loja, CoreDNS e pilha Zabbix (Parte A)"
NEED_BOOTSTRAP=0
if ! docker image inspect cafeplanalto/web:agent2-v8 >/dev/null 2>&1; then
    NEED_BOOTSTRAP=1
fi
if ! docker inspect clab-cafeplanalto-web >/dev/null 2>&1; then
    NEED_BOOTSTRAP=1
fi
if ! docker volume inspect cafeplanalto-zabbix-postgres-data >/dev/null 2>&1; then
    NEED_BOOTSTRAP=1
fi

if [ "$NEED_BOOTSTRAP" -eq 1 ]; then
    echo "Primeira implantacao (ou imagem/volume ausente): executando bootstrap-integracao.sh..."
    bash integrante_A/bootstrap-integracao.sh
    FORCE_BUILD=1
else
    echo "Ambiente base da Parte A detectado: executando start-lab.sh..."
    bash integrante_A/start-lab.sh
fi

log "3. Garantindo rede de acesso local (obs-acesso) e subindo observabilidade (Parte B)"
if ! docker network inspect obs-acesso >/dev/null 2>&1; then
    docker network create obs-acesso
fi

if [ "$FORCE_BUILD" -eq 1 ]; then
    (cd integrante_B && docker compose -f docker-compose.integracao.yml up -d --build)
else
    (cd integrante_B && docker compose -f docker-compose.integracao.yml up -d)
fi

log "4. Executando auditoria ponta a ponta e verificacao anti-eth0"
bash scripts/verify-integracao.sh --wait
