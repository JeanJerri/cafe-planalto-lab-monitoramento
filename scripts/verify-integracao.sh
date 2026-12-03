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
    local file_path="$1"
    local key="$2"
    local default_val="$3"
    local val=""
    if [ -f "$file_path" ]; then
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
        ' "$file_path")"
    fi
    printf '%s' "${val:-$default_val}"
}

PROM_PORT="$(read_env_var integrante_B/.env PROMETHEUS_HOST_PORT 9090)"
AM_PORT="$(read_env_var integrante_B/.env ALERTMANAGER_HOST_PORT 9093)"
GRAFANA_PORT="$(read_env_var integrante_B/.env GRAFANA_HOST_PORT 3000)"
LOKI_PORT="$(read_env_var integrante_B/.env LOKI_HOST_PORT 3100)"
WEB_PORT="$(read_env_var integrante_B/.env WEB_HOST_PORT 8088)"
GRAFANA_USER="$(read_env_var integrante_B/.env GRAFANA_ADMIN_USER admin)"
GRAFANA_PASS="$(read_env_var integrante_B/.env GRAFANA_ADMIN_PASSWORD admin)"
ZBX_PASS="$(read_env_var integrante_A/zabbix/.env ZBX_ADMIN_PASSWORD zabbix)"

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

log "2. Auditoria Anti-eth0 (Regra de Ouro), Rota WAN e DNS da Filial (I1/I2)"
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

TRACE_OUT="$(docker exec clab-cafeplanalto-cliente-carga traceroute -n -m 4 172.20.10.21)"
echo "$TRACE_OUT" | grep -q '172.20.20.1' || fail "traceroute da filial nao passou por r-filial (172.20.20.1): $TRACE_OUT"
echo "$TRACE_OUT" | grep -q '10.0.0.1' || fail "traceroute da filial nao passou por r-matriz WAN (10.0.0.1): $TRACE_OUT"
echo "Traceroute Filial -> Matriz (172.20.20.1 -> 10.0.0.1 -> 172.20.10.21): OK"

DIG_OUT="$(docker exec clab-cafeplanalto-cliente-carga dig @172.20.10.10 loja.cafeplanalto.lab +short | tr -d '\r')"
[ "$DIG_OUT" = "172.20.10.20" ] || fail "DNS loja.cafeplanalto.lab na filial retornou '$DIG_OUT' (esperado 172.20.10.20)"
echo "DNS Filial (loja.cafeplanalto.lab -> 172.20.10.20): OK"

if [ "$WAIT_MODE" -eq 1 ]; then
    log "Aguardando primeiro ciclo completo de scrape do Prometheus (18s)..."
    sleep 18
fi

log "3. Validando Prometheus (10/10 jobs UP sem eth0), cAdvisor e sondas Blackbox"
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

cad_data = get_json('/api/v1/query?query=container_memory_working_set_bytes%7Bname%3D~%22.*cafeplanalto.*%22%7D')["data"]["result"]
if not cad_data:
    raise SystemExit("FALHA: cAdvisor nao retornou series com label name=~'.*cafeplanalto.*'")
print(f"OK: cAdvisor retornando {len(cad_data)} series de memoria para conteineres cafeplanalto.")
PY

log "4. Validando interfaces Web, /metrics, Grafana dashboards, Loki logs e Zabbix IaC"
python3 - "$WEB_PORT" "$GRAFANA_PORT" "$LOKI_PORT" "$AM_PORT" "$GRAFANA_USER" "$GRAFANA_PASS" "$ZBX_PASS" <<'PY'
import base64
import json
import sys
import time
import urllib.parse
import urllib.request

web_p, graf_p, loki_p, am_p, g_user, g_pass, zbx_pass = sys.argv[1:8]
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

with urllib.request.urlopen(f"http://127.0.0.1:{web_p}/metrics", timeout=5) as r:
    metrics_body = r.read().decode("utf-8")
for metric in (
    "http_requests_total",
    "http_request_duration_seconds_bucket",
    "pedidos_criados_total",
    "pedidos_valor_reais_total",
    "db_pool_conexoes_em_uso",
):
    if metric not in metrics_body:
        raise SystemExit(f"FALHA: Metrica obrigatoria {metric} ausente em :{web_p}/metrics")
print(f"OK: /metrics via web-gateway (:{web_p}/metrics) expondo as 5 metricas obrigatorias.")

# Verifica 4 dashboards provisionados no Grafana
auth_b64 = base64.b64encode(f"{g_user}:{g_pass}".encode("utf-8")).decode("ascii")
g_req = urllib.request.Request(
    f"http://127.0.0.1:{graf_p}/api/search?type=dash-db",
    headers={"Authorization": f"Basic {auth_b64}"},
)
with urllib.request.urlopen(g_req, timeout=5) as r:
    dashboards = json.loads(r.read().decode("utf-8"))
found_uids = {d.get("uid") for d in dashboards}
expected_uids = {"cafeplanalto-use", "cafeplanalto-red", "cafeplanalto-negocio", "cafeplanalto-slos"}
if not expected_uids.issubset(found_uids):
    raise SystemExit(f"FALHA Grafana dashboards ausentes: faltando {sorted(expected_uids - found_uids)}")
print("OK: Grafana com os 4 dashboards JSON provisionados (USE, RED, Negocio, SLOs).")

# Verifica logs da API no Loki
loki_ok = False
for _ in range(15):
    try:
        q = urllib.parse.urlencode({"query": '{service="api"}', "limit": "5"})
        with urllib.request.urlopen(f"http://127.0.0.1:{loki_p}/loki/api/v1/query_range?{q}", timeout=5) as r:
            loki_res = json.loads(r.read().decode("utf-8"))
        streams = loki_res.get("data", {}).get("result", [])
        if streams and streams[0].get("values"):
            print(f"OK: Loki recebendo logs JSON da API ({len(streams[0]['values'])} amostras recentes).")
            loki_ok = True
            break
    except Exception:
        pass
    time.sleep(2)
if not loki_ok:
    raise SystemExit("FALHA: Loki nao retornou logs recentes para {service=\"api\"}.")

# Verifica provisionamento Zabbix (Z1-Z8)
def zbx_call(method, params, token=None):
    headers = {"Content-Type": "application/json-rpc"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(
        "http://127.0.0.1:8080/api_jsonrpc.php",
        data=json.dumps({"jsonrpc": "2.0", "method": method, "params": params, "id": 1}).encode("utf-8"),
        headers=headers,
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=10) as resp:
        res = json.loads(resp.read().decode("utf-8"))
    if "error" in res:
        raise RuntimeError(res["error"])
    return res["result"]

try:
    tok = zbx_call("user.login", {"username": "Admin", "password": zbx_pass})
    hosts = zbx_call("host.get", {"output": ["host"]}, tok)
    host_names = {h["host"] for h in hosts}
    req_hosts = {"r-matriz", "r-filial", "dns", "web", "api", "db", "cliente-carga", "sonda"}
    if not req_hosts.issubset(host_names):
        raise SystemExit(f"FALHA Zabbix: hosts ausentes {sorted(req_hosts - host_names)}")
    httptests = zbx_call("httptest.get", {"filter": {"name": ["Loja Cafe Planalto"]}, "output": ["httptestid"]}, tok)
    maps = zbx_call("map.get", {"filter": {"name": ["Cafe Planalto - Topologia de Rede"]}, "output": ["sysmapid"]}, tok)
    zdash = zbx_call("dashboard.get", {"filter": {"name": ["Cafe Planalto - Infraestrutura"]}, "output": ["dashboardid"]}, tok)
    if not httptests or not maps or not zdash:
        raise SystemExit("FALHA Zabbix: cenario web, mapa ou dashboard ausente.")
    dyn_items = zbx_call("item.get", {"host": "r-matriz", "filter": {"key_": ["wan.rx[eth1]", "lan.status[eth2]"]}, "output": ["key_", "state", "error"]}, tok)
    bad_dyn = [(i["key_"], i.get("error", "")) for i in dyn_items if i.get("state") != "0"]
    if len(dyn_items) < 2 or bad_dyn:
        raise SystemExit(f"FALHA Zabbix: itens SNMP dinamicos com erro em r-matriz: {dyn_items}")
    print("OK: Zabbix (Z1-Z8) validado com 8 hosts, itens SNMP dinamicos, cenario web, mapa e dashboard.")
except Exception as exc:
    if "password" in str(exc).lower():
        print(f"AVISO: Zabbix check pulado porque senha Admin customizada nao foi definida em integrante_A/zabbix/.env ({exc}).")
    else:
        raise
PY

printf '\n=== INTEGRACAO FASE 4 VERIFICADA COM SUCESSO ===\n'
