#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
cd "$ROOT_DIR"

WAIT_MODE=0
if [ "${1:-}" = "--wait" ]; then
    WAIT_MODE=1
fi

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

PROM_PORT="$(read_env_var PROMETHEUS_HOST_PORT 9090)"
AM_PORT="$(read_env_var ALERTMANAGER_HOST_PORT 9093)"
GRAFANA_PORT="$(read_env_var GRAFANA_HOST_PORT 3000)"
LOKI_PORT="$(read_env_var LOKI_HOST_PORT 3100)"
WEB_PORT="$(read_env_var WEB_HOST_PORT 8088)"

fail() {
    echo "FALHA: $1" >&2
    exit 1
}

log() {
    printf '\n--- %s ---\n' "$1"
}

log "1. Conferindo todos os conteineres integrados"
EXPECTED_CONTAINERS=(
    clab-cafeplanalto-r-matriz
    clab-cafeplanalto-r-filial
    clab-cafeplanalto-dns
    clab-cafeplanalto-web
    clab-cafeplanalto-api
    clab-cafeplanalto-db
    clab-cafeplanalto-cliente-carga
    clab-cafeplanalto-sonda
    clab-cafeplanalto-host-gerencia
    cafeplanalto-postgres
    cafeplanalto-zabbix-server
    cafeplanalto-zabbix-web
    cafeplanalto-telegram-proxy
    cafeplanalto-clab-nginx-exporter
    cafeplanalto-clab-postgres-exporter
    cafeplanalto-clab-node-exporter
    cafeplanalto-clab-cadvisor
    cafeplanalto-clab-alertmanager
    cafeplanalto-clab-prometheus
    cafeplanalto-clab-loki
    cafeplanalto-clab-promtail
    cafeplanalto-clab-grafana
    cafeplanalto-clab-web-gateway
)

for C in "${EXPECTED_CONTAINERS[@]}"; do
    STATUS="$(docker inspect -f '{{.State.Status}}' "$C" 2>/dev/null || echo "missing")"
    [ "$STATUS" = "running" ] || fail "Conteiner fora do ar ou reiniciando: $C (status=$STATUS)"
done
echo "OK: Todos os ${#EXPECTED_CONTAINERS[@]} conteineres integrados estao ativos."

log "2. Auditoria Anti-eth0 (Regra de Ouro)"
for C in \
    cafeplanalto-zabbix-server \
    cafeplanalto-clab-prometheus \
    cafeplanalto-clab-loki \
    cafeplanalto-clab-grafana \
    cafeplanalto-clab-promtail \
    cafeplanalto-clab-node-exporter \
    cafeplanalto-clab-nginx-exporter \
    cafeplanalto-clab-postgres-exporter; do
    IPS="$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}} {{end}}' "$C")"
    case "$IPS" in
        *172.30.0.*)
            fail "$C recebeu IP na rede fora de banda eth0 (172.30.0.x): $IPS"
            ;;
    esac
    echo "Anti-eth0 $C: OK ($IPS)"
done

PROM_ROUTES="$(docker exec cafeplanalto-clab-prometheus ip route)"
echo "$PROM_ROUTES" | grep -q 'default via 172.20.99.1' || \
    fail "Rota default do Prometheus nao aponta para r-matriz (172.20.99.1): $PROM_ROUTES"
echo "Rota default Prometheus: via 172.20.99.1 (OK)"

if [ "$WAIT_MODE" -eq 1 ]; then
    log "Aguardando primeiro ciclo completo de scrape do Prometheus (18s)..."
    sleep 18
fi

log "3. Validando Prometheus (10/10 jobs UP sem eth0) e sondas Blackbox"
python3 - "$PROM_PORT" <<'PY'
import json
import sys
import time
import urllib.request

prom_port = sys.argv[1]
required_jobs = {
    "prometheus",
    "api",
    "nginx_exporter",
    "postgres_exporter",
    "node_exporter",
    "cadvisor",
    "blackbox_exporter",
    "blackbox_http",
    "blackbox_dns",
    "blackbox_icmp",
}

def get_json(path: str) -> dict:
    with urllib.request.urlopen(f"http://127.0.0.1:{prom_port}{path}", timeout=5) as resp:
        return json.loads(resp.read().decode("utf-8"))

deadline = time.time() + 45
last_err = ""
while time.time() < deadline:
    try:
        targets = get_json("/api/v1/targets")["data"]["activeTargets"]
        up_jobs = set()
        bad = []
        for t in targets:
            job = t.get("labels", {}).get("job", "")
            scrape_url = t.get("scrapeUrl", "")
            if "172.30.0." in scrape_url:
                raise SystemExit(f"FALHA Regra de Ouro: alvo Prometheus usa 172.30.0.x: {scrape_url}")
            if t.get("health") == "up":
                up_jobs.add(job)
            else:
                bad.append((job, t.get("labels", {}).get("instance", ""), t.get("lastError", "")))
        missing = required_jobs - up_jobs
        if not missing and not bad:
            print(f"OK: Todos os {len(required_jobs)} jobs Prometheus estao UP ({len(targets)} alvos).")
            break
        last_err = f"Faltando={sorted(missing)} Down={bad}"
    except Exception as exc:
        last_err = str(exc)
    time.sleep(3)
else:
    raise SystemExit(f"FALHA nos alvos do Prometheus: {last_err}")

probe_data = get_json("/api/v1/query?query=probe_success")["data"]["result"]
if len(probe_data) < 6:
    raise SystemExit(f"FALHA: esperado ao menos 6 series probe_success (HTTP+DNS+ICMP), encontrado {len(probe_data)}")
for item in probe_data:
    val = item["value"][1]
    inst = item["metric"].get("instance", "?")
    job = item["metric"].get("job", "?")
    if val != "1":
        raise SystemExit(f"FALHA Blackbox {job} ({inst}) retornou probe_success={val}")
print(f"OK: Todas as {len(probe_data)} sondas Blackbox (HTTP/DNS/ICMP) retornando probe_success=1.")
PY

log "4. Validando interfaces Web e APIs no localhost"
python3 - "$WEB_PORT" "$GRAFANA_PORT" "$LOKI_PORT" "$AM_PORT" <<'PY'
import sys
import time
import urllib.request

web_p, graf_p, loki_p, am_p = sys.argv[1:5]
checks = [
    ("Loja /health (via web-gateway -> r-matriz -> web -> api -> db)", f"http://127.0.0.1:{web_p}/health"),
    ("Zabbix Web", "http://127.0.0.1:8080/"),
    ("Grafana API health", f"http://127.0.0.1:{graf_p}/api/health"),
    ("Loki ready", f"http://127.0.0.1:{loki_p}/ready"),
    ("Alertmanager ready", f"http://127.0.0.1:{am_p}/-/ready"),
]
for name, url in checks:
    ok = False
    last = ""
    for _ in range(15):
        try:
            with urllib.request.urlopen(url, timeout=5) as r:
                if 200 <= r.status < 400:
                    print(f"OK: {name} -> HTTP {r.status}")
                    ok = True
                    break
        except Exception as exc:
            last = str(exc)
        time.sleep(2)
    if not ok:
        raise SystemExit(f"FALHA ao acessar {name} ({url}): {last}")
PY

printf '\n=== INTEGRACAO FASE 4 VERIFICADA COM SUCESSO ===\n'
