#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
cd "$ROOT_DIR"

# Le variaveis de porta do .env sem executar o arquivo via 'source' (seguro mesmo com espacos em senhas)
read_env_var() {
    local key="$1"
    local default_val="$2"
    local val=""
    if [ -f integrante_B/.env ]; then
        val="$(awk -F= -v k="$key" '
            /^[[:space:]]*#/ { next }
            $1 ~ "^[[:space:]]*" k "[[:space:]]*$" {
                sub(/^[^=]*=/, "", $0)
                gsub(/\r$/, "", $0)
                gsub(/^[[:space:]]+|[[:space:]]+$/, "", $0)
                gsub(/^[\042\047]|[\042\047]$/, "", $0)
                v = $0
            }
            END { print v }
        ' integrante_B/.env)"
    fi
    printf '%s' "${val:-$default_val}"
}

WEB_PORT="$(read_env_var WEB_HOST_PORT 8088)"
TOPOLOGY="integrante_A/infra/topology.integracao.yml"

usage() {
    cat <<'EOF'
Uso:
  sudo bash scripts/caos.sh inject <t2|t3|t4|t5|bonus>       Injeta a falha do novo barema
  sudo bash scripts/caos.sh restore <t2|t3|t4|t5|bonus|all> Restaura a falha (ou todas)
  sudo bash scripts/caos.sh status                          Mostra o estado atual das falhas

Falhas do novo barema (docs/Anexo - Atualizacao do barema.pdf):
  t2    (ou 2, r-filial) - Tarefa 2: Queda do roteador da filial (docker stop clab-cafeplanalto-r-filial)
  t3    (ou 3)           - Tarefa 3: Erros 500 na API (/admin/caos taxa_erro=0.2)
  t4    (ou 4)           - Tarefa 4: Banco de dados parado (docker stop clab-cafeplanalto-db)
  t5    (ou 5)           - Tarefa 5: Degradacao da WAN (tc netem delay 300ms loss 5% em r-filial eth1)
  bonus (ou b)           - Bonus: DNS interno fora (docker stop clab-cafeplanalto-dns)
EOF
}

require_root() {
    if [ "$EUID" -ne 0 ]; then
        echo "ERRO: Execute com sudo bash scripts/caos.sh $*" >&2
        exit 1
    fi
}

post_caos() {
    local payload="$1"
    if ! curl -fsS -X POST "http://127.0.0.1:${WEB_PORT}/admin/caos" \
        -H "Content-Type: application/json" \
        -d "$payload" >/dev/null 2>&1; then
        docker exec clab-cafeplanalto-api curl -fsS -X POST "http://127.0.0.1:8000/admin/caos" \
            -H "Content-Type: application/json" \
            -d "$payload" >/dev/null
    fi
}

restore_clab_node() {
    local node="$1"
    local ip_cidr="$2"
    local start_agent="${3:-1}"

    docker start "clab-cafeplanalto-$node" >/dev/null

    if ! docker exec "clab-cafeplanalto-$node" ip link show dev eth1 >/dev/null 2>&1; then
        containerlab deploy -t "$TOPOLOGY" >/dev/null
    fi

    docker exec "clab-cafeplanalto-$node" sh -ec "
        ip link set eth1 up
        ip addr replace '$ip_cidr' dev eth1
        ip route replace 172.20.0.0/16 via 172.20.10.1 dev eth1
        ip route replace 10.0.0.0/30 via 172.20.10.1 dev eth1
    "

    if [ "$start_agent" -eq 1 ]; then
        if ! docker exec "clab-cafeplanalto-$node" sh -c 'grep -qx zabbix_agent2 /proc/[0-9]*/comm 2>/dev/null'; then
            docker exec "clab-cafeplanalto-$node" /bin/sh /opt/start-agent2.sh >/dev/null
        fi
    fi
}

inject_fault() {
    require_root inject "$1"
    case "$1" in
        t2|2|r-filial)
            echo "[Tarefa 2] Parando roteador da filial (clab-cafeplanalto-r-filial)..."
            docker stop clab-cafeplanalto-r-filial >/dev/null
            ;;
        t3|3)
            echo "[Tarefa 3] Injetando 20% de erros HTTP 500 (taxa_erro=0.2) via /admin/caos..."
            post_caos '{"latencia_ms": 0, "taxa_erro": 0.2}'
            echo
            ;;
        t4|4)
            echo "[Tarefa 4] Parando banco de dados PostgreSQL (clab-cafeplanalto-db)..."
            docker stop clab-cafeplanalto-db >/dev/null
            ;;
        t5|5)
            echo "[Tarefa 5] Aplicando delay 300ms + perda 5% via tc netem na WAN (r-filial eth1)..."
            docker exec clab-cafeplanalto-r-filial tc qdisc replace dev eth1 root netem delay 300ms loss 5%
            ;;
        bonus|b)
            echo "[Bonus] Parando DNS interno CoreDNS (clab-cafeplanalto-dns)..."
            docker stop clab-cafeplanalto-dns >/dev/null
            ;;
        *)
            usage
            exit 1
            ;;
    esac
    echo "Falha $1 injetada."
}

restore_fault() {
    require_root restore "$1"
    case "$1" in
        t2|2|r-filial)
            echo "[Restore Tarefa 2] Subindo clab-cafeplanalto-r-filial, restaurando enlaces, rotas estaticas e SNMP..."
            docker start clab-cafeplanalto-r-filial >/dev/null

            if ! docker exec clab-cafeplanalto-r-filial ip link show dev eth1 >/dev/null 2>&1 || \
               ! docker exec clab-cafeplanalto-r-filial ip link show dev eth2 >/dev/null 2>&1; then
                containerlab deploy -t "$TOPOLOGY" >/dev/null
            fi

            docker exec clab-cafeplanalto-r-matriz sh -ec "
                ip link set eth1 up
                ip addr replace 10.0.0.1/30 dev eth1
                ip route replace 172.20.20.0/24 via 10.0.0.2 dev eth1
            "
            docker exec clab-cafeplanalto-r-filial sh -ec "
                sysctl -w net.ipv4.ip_forward=1 >/dev/null
                ip link set eth1 up
                ip addr replace 10.0.0.2/30 dev eth1
                ip link set eth2 up
                ip addr replace 172.20.20.1/24 dev eth2
                ip route replace 172.20.10.0/24 via 10.0.0.1 dev eth1
                ip route replace 172.20.99.0/24 via 10.0.0.1 dev eth1
            "
            if ! docker exec clab-cafeplanalto-r-filial sh -c 'grep -qx snmpd /proc/[0-9]*/comm 2>/dev/null'; then
                docker exec -d clab-cafeplanalto-r-filial sh -c 'exec snmpd -f -Lo -C -c /etc/snmp/snmpd.conf >/tmp/snmpd.log 2>&1'
            fi
            ;;
        t3|3)
            echo "[Restore Tarefa 3] Zerando /admin/caos (latencia_ms=0, taxa_erro=0.0)..."
            post_caos '{"latencia_ms": 0, "taxa_erro": 0.0}'
            ;;
        t4|4)
            echo "[Restore Tarefa 4] Subindo clab-cafeplanalto-db, restaurando eth1/rotas e Agent 2..."
            restore_clab_node db 172.20.10.22/24 1
            ;;
        t5|5)
            echo "[Restore Tarefa 5] Removendo qdisc netem da WAN em r-filial..."
            docker exec clab-cafeplanalto-r-filial tc qdisc del dev eth1 root 2>/dev/null || true
            ;;
        bonus|b)
            echo "[Restore Bonus] Subindo clab-cafeplanalto-dns, restaurando eth1/rotas e Agent 2..."
            restore_clab_node dns 172.20.10.10/24 1
            ;;
        all)
            if [ "$(docker inspect -f '{{.State.Running}}' clab-cafeplanalto-r-filial 2>/dev/null || echo false)" != "true" ] || \
               ! docker exec clab-cafeplanalto-r-filial ip link show dev eth2 >/dev/null 2>&1; then
                restore_fault t2
            fi
            restore_fault t3
            restore_fault t4
            restore_fault t5
            restore_fault bonus
            ;;
        *)
            usage
            exit 1
            ;;
    esac
    echo "Restore $1 concluido."
}

show_status() {
    echo "=== Status das Falhas (Novo Barema) ==="
    echo "Tarefa 2 (r-filial): $(docker inspect -f '{{.State.Status}}' clab-cafeplanalto-r-filial 2>/dev/null || echo 'ausente')"
    echo "Tarefa 3 (/admin/caos): $(curl -fsS "http://127.0.0.1:${WEB_PORT}/admin/caos" 2>/dev/null || docker exec clab-cafeplanalto-api curl -fsS http://127.0.0.1:8000/admin/caos 2>/dev/null || echo 'indisponivel')"
    echo "Tarefa 4 (Container DB): $(docker inspect -f '{{.State.Status}}' clab-cafeplanalto-db 2>/dev/null || echo 'ausente') | /health=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:${WEB_PORT}/health" 2>/dev/null || echo 'erro')"
    echo "Tarefa 5 (QoS/netem r-filial eth1): $(docker exec clab-cafeplanalto-r-filial tc qdisc show dev eth1 2>/dev/null || echo 'N/A')"
    echo "Bonus    (Container DNS): $(docker inspect -f '{{.State.Status}}' clab-cafeplanalto-dns 2>/dev/null || echo 'ausente')"
}

CMD="${1:-}"
ARG="${2:-}"

case "$CMD" in
    inject)
        [ -n "$ARG" ] || { usage; exit 1; }
        inject_fault "$ARG"
        ;;
    restore)
        [ -n "$ARG" ] || { usage; exit 1; }
        restore_fault "$ARG"
        ;;
    status)
        show_status
        ;;
    *)
        usage
        exit 1
        ;;
esac
