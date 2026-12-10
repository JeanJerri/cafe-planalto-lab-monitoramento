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

bash scripts/acesso-local.sh down

log "1. Liberando portas locais e conciliando macvlan zabbix-gerencia"
# Derruba eventual stack local de desenvolvimento para liberar portas (:8088, :9090, :9093, :3000, :3100, :8085)
(cd integrante_B && docker compose -f docker-compose.yml down >/dev/null 2>&1) || true

# Remove temporariamente os conteineres da Parte B (preservando volumes!) para que o start-lab.sh
# da Integrante A nao encontre membros extras na rede macvlan zabbix-gerencia ao reconciliar bridges apos reboot.
(cd integrante_B && docker compose -f docker-compose.integracao.yml down >/dev/null 2>&1) || true

log "2. Subindo infraestrutura, loja, CoreDNS e pilha Zabbix (Parte A)"
if [ -d "$ROOT_DIR/integrante_A/app/data/postgres" ]; then
    # Garante UID:GID 70:70 (usuario postgres no Alpine) caso sincronizacoes locais tenham alterado o dono
    chown -R 70:70 "$ROOT_DIR/integrante_A/app/data/postgres"
fi
NEED_BOOTSTRAP=0
for IMG in \
    cafeplanalto/netlab:1.1 \
    cafeplanalto/coredns:1.0 \
    cafeplanalto/dns:agent2-v8 \
    cafeplanalto/web:agent2-v8 \
    cafeplanalto/api:agent2-v8 \
    cafeplanalto/db:agent2-v8 \
    cafeplanalto/loadgen:latest \
    cafeplanalto/blackbox:latest; do
    if ! docker image inspect "$IMG" >/dev/null 2>&1; then
        NEED_BOOTSTRAP=1
    fi
done

if ! docker volume inspect cafeplanalto-zabbix-postgres-data >/dev/null 2>&1; then
    NEED_BOOTSTRAP=1
fi

if [ "$NEED_BOOTSTRAP" -eq 1 ]; then
    echo "Primeira implantacao (ou imagem/volume ausente): executando bootstrap-integracao.sh..."
    printf 's\n' | bash integrante_A/bootstrap-integracao.sh
    FORCE_BUILD=1
else
    if [ "$FORCE_BUILD" -eq 1 ]; then
        echo "Reconstruindo imagens atualizadas da loja e sonda para Containerlab..."
        docker build -t cafeplanalto/db:latest integrante_B/db
        docker build -t cafeplanalto/api:latest integrante_B/api
        docker build -t cafeplanalto/web:latest integrante_B/web
        docker build -t cafeplanalto/loadgen:latest integrante_B/loadgen
        docker build -t cafeplanalto/blackbox:latest integrante_B/observability/blackbox

        docker build -f integrante_A/zabbix/agents/Dockerfile \
            --build-arg BASE_IMAGE=cafeplanalto/web:latest \
            -t cafeplanalto/web:agent2-v1 integrante_A/zabbix/agents
        docker build -f integrante_A/zabbix/agents/Dockerfile.alpine8 \
            --build-arg BASE_IMAGE=cafeplanalto/web:agent2-v1 \
            -t cafeplanalto/web:agent2-v8 integrante_A/zabbix/agents

        docker build -f integrante_A/zabbix/agents/Dockerfile \
            --build-arg BASE_IMAGE=cafeplanalto/api:latest \
            -t cafeplanalto/api:agent2-v1 integrante_A/zabbix/agents
        docker build -f integrante_A/zabbix/agents/Dockerfile.debian8 \
            -t cafeplanalto/api:agent2-v8 integrante_A/zabbix/agents

        docker build -f integrante_A/zabbix/agents/Dockerfile \
            --build-arg BASE_IMAGE=cafeplanalto/db:latest \
            -t cafeplanalto/db:agent2-v1 integrante_A/zabbix/agents
        docker build -f integrante_A/zabbix/agents/Dockerfile.postgresql \
            -t cafeplanalto/db:agent2-pg integrante_A/zabbix/agents
        docker build -f integrante_A/zabbix/agents/Dockerfile.alpine8 \
            --build-arg BASE_IMAGE=cafeplanalto/db:agent2-pg \
            -t cafeplanalto/db:agent2-v8 integrante_A/zabbix/agents

        containerlab destroy -t integrante_A/infra/topology.integracao.yml --cleanup >/dev/null 2>&1 || true
    fi

    BRIDGE_CREATED=0
    if ! docker inspect clab-cafeplanalto-web >/dev/null 2>&1; then
        echo "Nos Containerlab ausentes (pos-make down): recriando bridges e topologia com imagens locais..."
        mkdir -p integrante_A/app/data/postgres
        if [ ! -f integrante_A/app/config/db.env ]; then
            cp integrante_A/app/config/db.env.example integrante_A/app/config/db.env
        fi
        if [ ! -f integrante_A/app/config/api.env ]; then
            cp integrante_A/app/config/api.env.example integrante_A/app/config/api.env
        fi
        for BRIDGE in sw-servicos sw-filial sw-gerencia; do
            if ! ip link show dev "$BRIDGE" >/dev/null 2>&1; then
                ip link add name "$BRIDGE" type bridge
                if [ "$BRIDGE" = "sw-gerencia" ]; then
                    BRIDGE_CREATED=1
                fi
            fi
            ip link set dev "$BRIDGE" up
            if ! iptables -C DOCKER-USER -i "$BRIDGE" -o "$BRIDGE" -j ACCEPT 2>/dev/null; then
                iptables -I DOCKER-USER 1 -i "$BRIDGE" -o "$BRIDGE" -j ACCEPT
            fi
        done
        if ! docker network inspect zabbix-acesso >/dev/null 2>&1; then
            docker network create zabbix-acesso
        fi
        containerlab deploy -t integrante_A/infra/topology.integracao.yml --reconfigure
    fi

    if [ "$BRIDGE_CREATED" -eq 1 ] || [ "$(docker inspect -f '{{.State.Running}}' cafeplanalto-postgres 2>/dev/null || echo false)" != "true" ]; then
        (cd integrante_A/zabbix && docker compose down >/dev/null 2>&1) || true
        docker network rm zabbix-gerencia >/dev/null 2>&1 || true
    fi

    echo "Executando start-lab.sh..."
    printf 's\n' | bash integrante_A/start-lab.sh
fi

log "3. Provisionando/verificando hosts, templates, cenario web e mapa Zabbix (IaC)"
python3 scripts/provision-zabbix.py
docker exec cafeplanalto-zabbix-server zabbix_server -R config_cache_reload >/dev/null 2>&1 || true

log "4. Garantindo rede de acesso local (obs-acesso) e subindo observabilidade (Parte B)"
if ! docker network inspect obs-acesso >/dev/null 2>&1; then
    docker network create obs-acesso
fi

if [ "$FORCE_BUILD" -eq 1 ]; then
    (cd integrante_B && docker compose -f docker-compose.integracao.yml up -d --build)
else
    (cd integrante_B && docker compose -f docker-compose.integracao.yml up -d)
fi

# Garante rota default via r-matriz (172.20.99.1) mesmo em Docker Engine < 28 (que ignora gw_priority)
for C in \
    cafeplanalto-clab-prometheus \
    cafeplanalto-clab-grafana \
    cafeplanalto-clab-loki \
    cafeplanalto-clab-cadvisor \
    cafeplanalto-clab-web-gateway; do
    C_PID="$(docker inspect -f '{{.State.Pid}}' "$C" 2>/dev/null || echo 0)"
    if [ "$C_PID" -gt 0 ]; then
        IFACE_99="$(nsenter -t "$C_PID" -n ip -4 -o addr show | awk '/172\.20\.99\./{print $2; exit}')"
        if [ -n "$IFACE_99" ]; then
            nsenter -t "$C_PID" -n ip route replace default via 172.20.99.1 dev "$IFACE_99"
        fi
    fi
done

bash scripts/acesso-local.sh up

log "5. Executando auditoria ponta a ponta e verificacao anti-eth0"
bash scripts/verify-integracao.sh --wait
