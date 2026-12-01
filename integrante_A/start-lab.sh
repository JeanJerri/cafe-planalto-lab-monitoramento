#!/usr/bin/env bash

set -Eeuo pipefail

cd "$(dirname "$(readlink -f "$0")")"

trap 'echo "ERRO na linha $LINENO. Recuperacao interrompida."' ERR

TOPOLOGY="infra/topology.integracao.yml"
VOLUME="cafeplanalto-zabbix-postgres-data"

log() {
    printf '\n=== %s ===\n' "$1"
}

fail() {
    echo "ERRO: $1" >&2
    exit 1
}

clab_exec() {
    local node="$1"
    shift
    docker exec "clab-cafeplanalto-$node" "$@"
}

if [ "$EUID" -ne 0 ]; then
    fail "Execute com sudo bash start-lab.sh"
fi

log "1. Verificando o ambiente"

docker info >/dev/null
test -f "$TOPOLOGY"
docker volume inspect "$VOLUME" >/dev/null

NODES=(r-matriz r-filial dns web api db cliente-carga sonda host-gerencia)

for NODE in "${NODES[@]}"; do
    RUNNING=$(docker inspect -f '{{.State.Running}}' \
        "clab-cafeplanalto-$NODE")

    if [ "$RUNNING" != "true" ]; then
        echo "Iniciando container existente: $NODE"
        docker start "clab-cafeplanalto-$NODE"
    fi

    [ "$(docker inspect -f '{{.State.Running}}' "clab-cafeplanalto-$NODE")" = "true" ] || \
        fail "Nao foi possivel iniciar $NODE."
done

log "2. Recuperando as bridges"

BRIDGE_RECREATED=0

for BRIDGE in sw-servicos sw-filial sw-gerencia; do
    if ! ip link show dev "$BRIDGE" >/dev/null 2>&1; then
        ip link add name "$BRIDGE" type bridge
        BRIDGE_RECREATED=1
        echo "$BRIDGE recriada"
    fi

    ip link set dev "$BRIDGE" up
done

log "3. Verificando os enlaces"

MISSING=0

check_interface() {
    if ! clab_exec "$1" ip link show dev "$2" \
        >/dev/null 2>&1; then
        echo "Interface ausente: $1/$2"
        MISSING=1
    fi
}

for NODE in "${NODES[@]}"; do
    check_interface "$NODE" eth1
done

check_interface r-matriz eth2
check_interface r-matriz eth3
check_interface r-filial eth2

for PORT in sv-rmat sv-dns sv-web sv-api sv-db \
    sf-rfil sf-cli sf-sonda sg-rmat sg-host; do

    if ! ip link show dev "$PORT" >/dev/null 2>&1; then
        echo "Porta ausente: $PORT"
        MISSING=1
    fi
done

if [ "$MISSING" -eq 1 ]; then
    containerlab deploy -t "$TOPOLOGY" --dry-run

    read -r -p "O plano contem apenas enlaces ausentes? [s/N] " RESPOSTA

    [ "$RESPOSTA" = "s" ] || \
        fail "Plano nao autorizado."

    containerlab deploy -t "$TOPOLOGY"
else
    echo "Enlaces existentes preservados."
fi

log "4. Restaurando os roteadores"

clab_exec r-matriz sh -ec '
    ip addr replace 10.0.0.1/30 dev eth1
    ip addr replace 172.20.10.1/24 dev eth2
    ip addr replace 172.20.99.1/24 dev eth3

    ip link set eth1 up
    ip link set eth2 up
    ip link set eth3 up

    sysctl -w net.ipv4.ip_forward=1

    ip route replace 172.20.20.0/24 via 10.0.0.2 dev eth1
'

clab_exec r-filial sh -ec '
    ip addr replace 10.0.0.2/30 dev eth1
    ip addr replace 172.20.20.1/24 dev eth2

    ip link set eth1 up
    ip link set eth2 up

    sysctl -w net.ipv4.ip_forward=1

    ip route replace 172.20.10.0/24 via 10.0.0.1 dev eth1
    ip route replace 172.20.99.0/24 via 10.0.0.1 dev eth1
'

log "5. Restaurando os hosts"

configure_host() {
    clab_exec "$1" sh -ec '
        ip link set eth1 up
        ip addr replace "$1" dev eth1
        ip route replace 172.20.0.0/16 via "$2" dev eth1
        ip route replace 10.0.0.0/30 via "$2" dev eth1
    ' sh "$2" "$3"

    echo "$1 configurado"
}

configure_host dns 172.20.10.10/24 172.20.10.1
configure_host web 172.20.10.20/24 172.20.10.1
configure_host api 172.20.10.21/24 172.20.10.1
configure_host db 172.20.10.22/24 172.20.10.1
configure_host cliente-carga 172.20.20.20/24 172.20.20.1
configure_host sonda 172.20.20.30/24 172.20.20.1
configure_host host-gerencia 172.20.99.100/24 172.20.99.1

log "6. Restaurando o firewall"

for BRIDGE in sw-servicos sw-filial sw-gerencia; do
    if ! iptables -C DOCKER-USER \
        -i "$BRIDGE" -o "$BRIDGE" -j ACCEPT 2>/dev/null; then

        iptables -I DOCKER-USER 1 \
            -i "$BRIDGE" -o "$BRIDGE" -j ACCEPT

        echo "Regra adicionada: $BRIDGE"
    else
        echo "Regra preservada: $BRIDGE"
    fi
done

log "7. Validando a rede de dados"

for IP in 172.20.99.1 10.0.0.1 10.0.0.2 \
    172.20.10.10 172.20.10.20 172.20.10.21 \
    172.20.10.22 172.20.20.20 172.20.20.30; do

    clab_exec host-gerencia ping -I eth1 -c 1 -W 2 "$IP" \
        >/dev/null

    echo "$IP: OK"
done

log "8. Verificando o SNMP"

for NODE in r-matriz r-filial; do
    if ! clab_exec "$NODE" sh -c \
        'grep -qx snmpd /proc/[0-9]*/comm 2>/dev/null'; then

        docker exec -d "clab-cafeplanalto-$NODE" sh -c \
            'exec snmpd -f -Lo -C -c /etc/snmp/snmpd.conf >/tmp/snmpd.log 2>&1'

        sleep 2
    fi

    clab_exec "$NODE" sh -c \
        'grep -qx snmpd /proc/[0-9]*/comm 2>/dev/null'

    echo "$NODE: SNMP ativo"
done

log "9. Verificando os agentes Zabbix"

for NODE in dns web api db; do
    if ! clab_exec "$NODE" sh -c \
        'grep -qx zabbix_agent2 /proc/[0-9]*/comm 2>/dev/null'; then

        clab_exec "$NODE" /bin/sh /opt/start-agent2.sh
        sleep 2
    fi

    clab_exec "$NODE" sh -c \
        'grep -qx zabbix_agent2 /proc/[0-9]*/comm 2>/dev/null'

    echo "$NODE: Agent 2 ativo"
done

log "10. Verificando a pilha Zabbix"

cd zabbix

docker compose config -q

docker compose config --format json | python3 -c '
import json, sys
c = json.load(sys.stdin)
if c["volumes"]["postgres_data"]["name"] != "cafeplanalto-zabbix-postgres-data":
    sys.exit("Volume inesperado.")
if not c["networks"]["zabbix-gerencia"].get("external"):
    sys.exit("Configuracao de rede inesperada.")
if set(c["services"]) != {"postgres-server", "zabbix-server", "zabbix-web", "telegram-proxy"}:
    sys.exit("Composicao de servicos inesperada.")
'

STALE=0
RUNNING=0

for CONTAINER in cafeplanalto-postgres \
    cafeplanalto-zabbix-server cafeplanalto-zabbix-web cafeplanalto-telegram-proxy; do

    if docker inspect "$CONTAINER" >/dev/null 2>&1; then

        if [ "$(docker inspect -f '{{.State.Running}}' "$CONTAINER")" = "true" ]; then
            RUNNING=1
        fi

        ERROR=$(docker inspect -f '{{.State.Error}}' "$CONTAINER")

        if [[ "$ERROR" == *zabbix-gerencia* ]]; then
            STALE=1
        fi
    fi
done

if [ "$STALE" -eq 1 ] || [ "$BRIDGE_RECREATED" -eq 1 ]; then

    [ "$RUNNING" -eq 0 ] || \
        fail "Pilha parcialmente ativa. Verifique a rede antes de recriar."

    if docker network inspect zabbix-gerencia >/dev/null 2>&1; then

        MEMBERS=$(docker network inspect zabbix-gerencia \
            -f '{{range .Containers}}{{println .Name}}{{end}}')

        for MEMBER in $MEMBERS; do
            case "$MEMBER" in
                cafeplanalto-postgres|cafeplanalto-zabbix-server|cafeplanalto-zabbix-web|cafeplanalto-telegram-proxy)
                    ;;
                *)
                    fail "Outro container utiliza a rede: $MEMBER"
                    ;;
            esac
        done
    fi

    docker compose down

    docker volume inspect "$VOLUME" >/dev/null

    if docker network inspect zabbix-gerencia >/dev/null 2>&1; then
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

docker compose up -d --no-recreate --pull never \
    postgres-server zabbix-server zabbix-web telegram-proxy

log "11. Validando o PostgreSQL do Zabbix"

READY=0

for ATTEMPT in {1..30}; do
    if docker exec cafeplanalto-postgres \
        pg_isready -U zabbix -d zabbix >/dev/null 2>&1; then

        READY=1
        break
    fi

    sleep 2
done

[ "$READY" -eq 1 ] || fail "PostgreSQL indisponivel."

docker volume inspect "$VOLUME" >/dev/null

log "12. Validando o monitoramento"

docker exec -u zabbix cafeplanalto-zabbix-server \
    fping -c 2 \
    10.0.0.1 10.0.0.2 \
    172.20.10.10 172.20.10.20 \
    172.20.10.21 172.20.10.22 \
    172.20.20.20 172.20.20.30

for IP in 172.20.10.10 172.20.10.20 \
    172.20.10.21 172.20.10.22; do

    RESULT=$(docker exec cafeplanalto-zabbix-server \
        zabbix_get -s "$IP" -k agent.ping)

    [ "$RESULT" = "1" ] || fail "Agent 2 indisponivel: $IP"

    echo "Agent 2 $IP: OK"
done

log "13. Validando a aplicacao"

docker exec cafeplanalto-zabbix-server \
    nslookup loja.cafeplanalto.lab 172.20.10.10

docker exec cafeplanalto-zabbix-server \
    wget -qO- -T 5 http://172.20.10.21:8000/health

echo

docker exec cafeplanalto-zabbix-server \
    wget -qO /dev/null -T 5 \
    http://loja.cafeplanalto.lab/produtos

echo "Catalogo da loja: acessivel"

log "14. Registrando os indices SNMP"

for NODE in r-matriz r-filial; do
    echo "$NODE"

    clab_exec "$NODE" sh -c '
        for IFACE in /sys/class/net/eth*; do
            printf "%s: " "$(basename "$IFACE")"
            cat "$IFACE/ifindex"
        done
    '
done

log "15. Validando o proxy de notificacoes"

PID_ZABBIX=$(docker inspect -f '{{.State.Pid}}' cafeplanalto-zabbix-server)

PROXY_OK=0

for ATTEMPT in {1..3}; do

    if timeout 20s nsenter -t "$PID_ZABBIX" -n python3 - <<'PY'
import http.client
import ssl

try:
    conn = http.client.HTTPSConnection(
        "172.20.99.13",
        3128,
        timeout=10,
        context=ssl.create_default_context()
    )

    conn.set_tunnel("api.telegram.org", 443)
    conn.request("GET", "/")

    resposta = conn.getresponse()

    print("Telegram via Squid: HTTP", resposta.status)

    if resposta.status not in (200, 302):
        raise SystemExit(1)

    conn.close()

except Exception as erro:
    print("Falha no proxy:", erro)
    raise SystemExit(1)
PY
    then
        PROXY_OK=1
        break
    fi

    sleep 2
done

if [ "$PROXY_OK" -eq 1 ]; then
    echo "Proxy Telegram: OK"
else
    echo "AVISO: Saida externa para Telegram indisponivel."
    echo "Monitoramento interno permanece operacional."
fi

log "16. Status final"

docker compose ps -a

echo
echo "VERIFICACOES BASICAS CONCLUIDAS"
echo "Zabbix: http://localhost:8080"
echo "Confira a descoberta SNMP e os problemas no painel."
