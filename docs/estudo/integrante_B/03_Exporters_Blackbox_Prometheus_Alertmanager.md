# B3 — Exporters, Sonda Blackbox, Prometheus e Alertmanager

Este módulo explica a pilha de coleta e alertas do **Integrante B**: quem traduz métricas, quem testa a loja a partir da filial, como o Prometheus coleta e consulta os dados e como o Alertmanager dispara e resolve alertas.

---

## 1. Exporters — Os "Tradutores" de Métricas

### 1) Por que isso existe?
Cada tecnologia expõe seu estado interno em um protocolo próprio (SQL no PostgreSQL, `stub_status` no Nginx, `/proc` no Linux). O **Prometheus** consome métricas apenas via HTTP no formato `/metrics`, então cada componente usa um **Exporter**.

### 2) Onde estão no projeto ([`docker-compose.integracao.yml`](../../../integrante_B/docker-compose.integracao.yml))?
| Serviço | Quem expõe `/metrics` | O que entrega |
| --- | --- | --- |
| **`api`** (`172.20.10.21:8000`) | A própria API (`prometheus-client`) | Pedidos, faturamento, erros HTTP, histograma de duração, pool DB |
| **`web` (Nginx)** | `nginx-exporter` (`172.20.99.28:9113`) | Conexões ativas/em espera e total de requisições |
| **`db` (PostgreSQL)** | `postgres-exporter` (`172.20.99.29:9187`) | `pg_up` (`1` = vivo, `0` = fora), conexões e transações |
| **Host Linux** | `node-exporter` (`172.20.99.24:9100`) | CPU, memória (`node_memory_*`), load e rede do host |
| **Contêineres** | `cadvisor` (`ghcr.io/google/cadvisor:0.55.1`, `172.20.99.25:8080`) | CPU e memória por contêiner (`clab-cafeplanalto-*` e `cafeplanalto-*`) |

### 3) Valide em 10 segundos
Abra **`http://127.0.0.1:9090/targets`**: todos os **10 jobs (13 alvos)** devem aparecer verdes (**`UP`**) usando exclusivamente IPs `172.20.x.x` e `10.0.0.x`.

---

## 2. Whitebox vs. Blackbox — A Sonda na Filial (`sonda`)

### 1) Por que isso existe?
Métricas internas (*Whitebox*) mostram se o servidor na Matriz está saudável, mas não mostram se um cliente na Filial consegue resolver DNS e abrir a loja através da WAN. Por isso o **Blackbox Exporter (`sonda`)** fica em **`172.20.20.30:9115`** na LAN Filial, testando a loja **por fora**.

### 2) Como funciona ([`blackbox.yml`](../../../integrante_B/observability/blackbox/blackbox.yml))?
1. **`http_2xx`:** consulta `http://loja.cafeplanalto.lab/produtos` e `/health` esperando HTTP `200` (timeout `5s`).
2. **`dns_cafeplanalto`:** consulta `172.20.10.10:53` perguntando o registro `A` de `loja.cafeplanalto.lab`.
3. **`icmp`:** executa `ping` para `10.0.0.1`, `10.0.0.2` e `172.20.10.20`.

A sonda devolve **`probe_success`** (`1` = OK, `0` = falha) e **`probe_duration_seconds`** (duração total da sonda atravessando a WAN).

### 3) Valide em 10 segundos + "E se eu parar o DNS?" (Bônus)
1. Em **`http://127.0.0.1:9090/graph`**, consulte `probe_success`: as 6 séries retornam **`1`**.
2. Ao parar o CoreDNS (`sudo docker stop clab-cafeplanalto-dns` na **Tarefa Bônus**), **`probe_success{job="blackbox_dns"}`** cai imediatamente de **`1` para `0`** (pois `scrape_timeout: 8s` > `timeout: 5s` do Blackbox).

---

## 3. Prometheus: Coleta *Pull*, Retenção `7d` e PromQL

### 1) Por que *Pull* e como configuramos os intervalos?
- **Modelo *Pull*:** o Prometheus consulta `/metrics` periodicamente. Se um alvo parar ou a WAN cair, ele detecta automaticamente (`up == 0`).
- **Retenção `7d` ([`Dockerfile`](../../../integrante_B/observability/prometheus/Dockerfile)):** `--storage.tsdb.retention.time=7d` limita o uso de disco e RAM.
- **Intervalos em [`prometheus.clab.yml`](../../../integrante_B/observability/prometheus/prometheus.clab.yml):**
  - `global`: `scrape_interval: 10s`, `scrape_timeout: 8s`, `evaluation_interval: 5s`
  - `api` e `postgres_exporter`: `scrape_interval: 5s`, `scrape_timeout: 4s` — garantindo amostras frequentes para que disparo e resolução na **Tarefa 3** caibam confortavelmente no vídeo.
  - **Regra de Ouro:** 100% dos alvos usam `172.20.x.x` e `10.0.0.x` (zero `172.30.0.x`).

### 2) Consultas PromQL essenciais
* **`up`:** `1` se o alvo respondeu ao scrape; `0` se falhou.
* **`probe_success{job="blackbox_dns"}`:** cai de `1` para `0` no **Bônus**.
* **`sum(rate(http_requests_total[1m]))`:** requisições por segundo (`req/s`).
* **`(sum(rate(http_requests_total{status=~"5.."}[30s])) / clamp_min(sum(rate(http_requests_total[30s])), 0.001)) * 100`:** porcentagem de erros `5xx` usada na **Tarefa 3**.
* **`histogram_quantile(0.95, sum by (le) (rate(http_request_duration_seconds_bucket{rota=~"/produtos|/pedidos"}[1m]))) * 1000`:** latência **`p95` interna da API na Matriz** (ms).
* **`quantile_over_time(0.95, probe_duration_seconds{job="blackbox_http"}[1m]) * 1000`:** latência **`p95` das sondas HTTP da Filial através da WAN** (ms), que sobe na **Tarefa 5** (`tc netem`) mesmo com o `p95` interno da Matriz estável.

---

## 4. Regras de Alerta (`alerts.yml`) e Alertmanager por E-mail

### 1) Como funcionam as regras em [`rules/alerts.yml`](../../../integrante_B/observability/prometheus/rules/alerts.yml)?
- **Sintoma vs. Causa:** separamos alertas do impacto ao cliente (`TaxaDeErros5xxAlta`, `LatenciaP95AcimaDoSLO`, `LojaIndisponivelHTTP` → **sintoma**) dos alertas de causa técnica (`BancoPostgreSQLFora`, `DNSInternoFalhando`, `EnlaceWANOuSondaIndisponivel` → **causa**).
- **`for:` enxuto para o novo barema:** `TaxaDeErros5xxAlta` avalia janela `[30s]` com `for: 10s` (`EnlaceWANOuSondaIndisponivel`, `LojaIndisponivelHTTP`, `DNSInternoFalhando` e `BancoPostgreSQLFora` também usam `for: 10s`), passando rapidamente por `Inactive → Pending → Firing` e voltando a `Inactive` assim que a falha é desligada.
- **Agrupamento, Inibição e Auto-resolução ([`alertmanager.yml.tmpl`](../../../integrante_B/observability/alertmanager/alertmanager.yml.tmpl)):**
  - `group_by` (`group_wait: 5s`, `group_interval: 15s`) agrupa notificações sem spam.
  - `inhibit_rules` evita cascata (`critical` inibe `warning` do mesmo serviço; `EnlaceWANOuSondaIndisponivel` inibe sintomas `blackbox_*`).
  - `send_resolved: true` envia notificação automática quando o alerta normaliza.

### 2) Segurança das credenciais SMTP
As variáveis SMTP ficam apenas no arquivo local `integrante_B/.env` (ignorado pelo `.gitignore`), injetadas na inicialização pelo [`entrypoint.sh`](../../../integrante_B/observability/alertmanager/entrypoint.sh).

### 3) Valide em 10 segundos (Tarefa 3)
Na aba **"Laboratório de Caos & Raio-X HTTP"** de `http://127.0.0.1:8088`, clique em **"Tarefa 3: Erros 500 (20%)"**, acompanhe em `http://127.0.0.1:9090/alerts` o alerta `TaxaDeErros5xxAlta` entrar em **`Firing`** (~15–20s), clique em **"Normal (0ms / 0%)"** e observe a resolução automática (~20–25s).
