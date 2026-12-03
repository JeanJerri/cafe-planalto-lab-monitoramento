#!/usr/bin/env bash
set -Eeuo pipefail

cd "$(dirname "$(readlink -f "$0")")"

trap 'echo "ERRO na linha $LINENO. Bootstrap interrompido."' ERR

if [ "$EUID" -ne 0 ]; then
    echo "ERRO: Execute com sudo bash bootstrap-integracao.sh" >&2
    exit 1
fi

log() {
    printf '\n=== %s ===\n' "$1"
}

fail() {
    echo "ERRO: $1" >&2
    exit 1
}

log "1. Validando arquivos locais e segredos"
for REQ in \
    "zabbix/.env" \
    "snmp/.community" \
    "snmp/snmpd-matriz.conf" \
    "snmp/snmpd-filial.conf"; do
    [ -f "$REQ" ] || fail "Arquivo obrigatorio ausente: $REQ (veja docs/Guia_Execucao_e_Testes.md Passo 4.1)"
done

mkdir -p app/data/postgres
if [ ! -f app/config/db.env ]; then
    cp app/config/db.env.example app/config/db.env
    echo "Criado app/config/db.env a partir de db.env.example"
fi
if [ ! -f app/config/api.env ]; then
    cp app/config/api.env.example app/config/api.env
    echo "Criado app/config/api.env a partir de api.env.example"
fi

chmod +x start-lab.sh app/config/wait-data.sh zabbix/agents/start-agent2.sh

log "2. Construindo imagens base da rede e da aplicacao"
docker build -t cafeplanalto/netlab:1.1 -t cafeplanalto/netlab:1.0 ./infra
docker build -f infra/Dockerfile.dns -t cafeplanalto/coredns:1.0 ./infra
docker build -t cafeplanalto/db:latest ../integrante_B/db
docker build -t cafeplanalto/api:latest ../integrante_B/api
docker build -t cafeplanalto/web:latest ../integrante_B/web
docker build -t cafeplanalto/loadgen:latest ../integrante_B/loadgen
docker build -t cafeplanalto/blackbox:latest ../integrante_B/observability/blackbox

log "3. Construindo imagens com Zabbix Agent 2 v8 (:agent2-v8)"
# Base comum Agent 2 + upgrade para binario 8.0 no Alpine (dns, web)
docker build -f zabbix/agents/Dockerfile \
    --build-arg BASE_IMAGE=cafeplanalto/coredns:1.0 \
    -t cafeplanalto/dns:agent2-v1 zabbix/agents
docker build -f zabbix/agents/Dockerfile.alpine8 \
    --build-arg BASE_IMAGE=cafeplanalto/dns:agent2-v1 \
    -t cafeplanalto/dns:agent2-v8 zabbix/agents

docker build -f zabbix/agents/Dockerfile \
    --build-arg BASE_IMAGE=cafeplanalto/web:latest \
    -t cafeplanalto/web:agent2-v1 zabbix/agents
docker build -f zabbix/agents/Dockerfile.alpine8 \
    --build-arg BASE_IMAGE=cafeplanalto/web:agent2-v1 \
    -t cafeplanalto/web:agent2-v8 zabbix/agents

# Banco de dados: Agent 2 + plugin PostgreSQL + binario 8.0
docker build -f zabbix/agents/Dockerfile \
    --build-arg BASE_IMAGE=cafeplanalto/db:latest \
    -t cafeplanalto/db:agent2-v1 zabbix/agents
docker build -f zabbix/agents/Dockerfile.postgresql \
    -t cafeplanalto/db:agent2-pg zabbix/agents
docker build -f zabbix/agents/Dockerfile.alpine8 \
    --build-arg BASE_IMAGE=cafeplanalto/db:agent2-pg \
    -t cafeplanalto/db:agent2-v8 zabbix/agents

# API (Debian slim): Agent 2 via repositorio oficial Zabbix 8.0
docker build -f zabbix/agents/Dockerfile \
    --build-arg BASE_IMAGE=cafeplanalto/api:latest \
    -t cafeplanalto/api:agent2-v1 zabbix/agents
docker build -f zabbix/agents/Dockerfile.debian8 \
    -t cafeplanalto/api:agent2-v8 zabbix/agents

log "4. Baixando imagens oficiais da pilha Zabbix e proxy Squid"
docker pull postgres:17-alpine
docker pull zabbix/zabbix-server-pgsql:alpine-8.0-latest
docker pull zabbix/zabbix-web-nginx-pgsql:alpine-8.0-latest
docker pull ubuntu/squid:7.2-26.04_stable

log "5. Preparando bridges Linux, regras DOCKER-USER e topologia integrada"
for BRIDGE in sw-servicos sw-filial sw-gerencia; do
    if ! ip link show dev "$BRIDGE" >/dev/null 2>&1; then
        ip link add name "$BRIDGE" type bridge
    fi
    ip link set dev "$BRIDGE" up

    if ! iptables -C DOCKER-USER -i "$BRIDGE" -o "$BRIDGE" -j ACCEPT 2>/dev/null; then
        iptables -I DOCKER-USER 1 -i "$BRIDGE" -o "$BRIDGE" -j ACCEPT
    fi
done

containerlab deploy -t infra/topology.integracao.yml --reconfigure

log "6. Preparando volume e redes da pilha Zabbix (macvlan + acesso)"
docker volume create cafeplanalto-zabbix-postgres-data >/dev/null

if ! docker network inspect zabbix-acesso >/dev/null 2>&1; then
    docker network create zabbix-acesso
fi

if docker network inspect zabbix-gerencia >/dev/null 2>&1; then
    NET_DRIVER=$(docker network inspect -f '{{.Driver}}' zabbix-gerencia)
    if [ "$NET_DRIVER" != "macvlan" ]; then
        echo "Rede zabbix-gerencia existente usa driver '$NET_DRIVER'. Recriando como macvlan..."
        (cd zabbix && docker compose down) || true
        docker network rm zabbix-gerencia
    fi
fi

if ! docker network inspect zabbix-gerencia >/dev/null 2>&1; then
    docker network create \
        --driver macvlan \
        --subnet 172.20.99.0/24 \
        --ip-range 172.20.99.128/25 \
        --gateway 172.20.99.1 \
        -o parent=sw-gerencia \
        zabbix-gerencia
fi

(cd zabbix && docker compose up -d)

log "7. Executando validacoes completas via start-lab.sh"
bash ./start-lab.sh
