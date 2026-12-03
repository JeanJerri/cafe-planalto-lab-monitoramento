# Roteiro de Apresentação — Café Planalto (20 min)

Roteiro direto para a banca ao vivo, sem alternância excessiva de falas. Para os textos individuais com falas prontas de cada integrante, consulte [`Roteiro_Apresentacao_Livia_Cafe_Planalto.md`](Roteiro_Apresentacao_Livia_Cafe_Planalto.md) e [`Roteiro_Apresentacao_Jean_Cafe_Planalto.md`](Roteiro_Apresentacao_Jean_Cafe_Planalto.md).

## Divisão Contínua do Tempo

| Faixa | Bloco | Responsável | Cobertura no Barema | Troca de fala |
| --- | --- | --- | --- | --- |
| **0:00 – 7:00** *(40 pts)* | **Bloco A — Infra + Zabbix** | **Lívia** | Topologia/rotas (`I1–I4`) e Zabbix completo (`Z1–Z8`) | Conduz sozinha até 7:00 e passa **1x** |
| **7:00 – 14:00** *(40 pts)* | **Bloco B — Loja + Observabilidade** | **Jean** | Loja/métricas/logs/`k6` (`A1–A3`), Prometheus/Blackbox/Alertmanager (`P1–P3`), Grafana/Loki/SLOs (`P4`, `O1–O3`) | Conduz sozinho até 14:00 |
| **14:00 – 18:00** *(12 pts)* | **Bloco C — Falhas ao Vivo** | **Líder por camada** | 2 falhas sorteadas (ou combinada) | Rede/DNS (`1,2,3,7`): **A → B** · Banco/API (`4,5,6`): **B → A** |
| **18:00 – 20:00** *(Fator `0,5–1,0`)* | **Bloco D — Arguição Cruzada** | **Individual** | Lívia responde sobre Parte B; Jean sobre Parte A | Responder curto + provar na tela/terminal |

---

## 1. Preparo Antes da Banca (5 min antes)

1. **Windows / WSL2:** feche o **Docker Desktop** no Windows. No terminal Ubuntu (WSL2):
   ```bash
   sudo systemctl start docker.socket docker.service
   docker info --format "{{.OperatingSystem}}"   # Esperado: Ubuntu 24.04
   cd ~/Projeto_Final
   make up          # ou make up-build na primeira vez
   make caos-status # Confirma zero falhas ativas
   make test        # Esperado: 22 passed
   ```
2. **Deixe 7 abas abertas em ordem no navegador:**
   1. [`README.md`](../README.md) ou o PDF do relatório na Figura 1 / Tabelas 2–3
   2. `http://127.0.0.1:8080` — **Zabbix** (`Admin` / `zabbix`)
   3. `http://127.0.0.1:8088` — **Loja Café Planalto** (aba **Caos & Raio-X** visível)
   4. `http://127.0.0.1:9090/targets` — **Prometheus Targets**
   5. `http://127.0.0.1:9090/alerts` — **Prometheus Alerts**
   6. `http://127.0.0.1:9093` — **Alertmanager**
   7. `http://127.0.0.1:3000` — **Grafana** (`admin` / `admin`, pasta **Cafe Planalto** aberta)
3. Deixe **Telegram** (bot do Zabbix) e **Gmail** (alertas Alertmanager) acessíveis.

---

## 2. Bloco A — Lívia (`0:00` a `7:00`)

> **Jean durante `0:00–7:00`:** acompanhe em silêncio com as abas da Parte B prontas e o `POST /pedidos` da Filial engatilhado no terminal.

### A1 (`0:00 – 1:30`) — Arquitetura, Redes e Anti-`eth0` (`I4`)
- **Mostrar na Aba 1:** Matriz ↔ WAN `10.0.0.0/30` (`r-matriz .1`, `r-filial .2`) ↔ Filial.
- **Redes de dados (`eth1` em diante):** **Serviços** `172.20.10.0/24` (`dns .10`, `web .20`, `api .21`, `db .22`), **Filial** `172.20.20.0/24` (`cliente-carga .20`, `sonda .30`) e **Gerência** `172.20.99.0/24` via `macvlan` (Zabbix `.10–.12`, Squid `.13`, Observabilidade B `.20–.29`, `host-gerencia .100`).
- **Regra de ouro:** `172.30.0.0/24` (`eth0`) é apenas gestão OOB do Containerlab; rotas `/16` e `/30` passam por `eth1` e toda gerência usa `macvlan` via `172.20.99.1`.

### A2 (`1:30 – 3:00`) — Infraestrutura Ao Vivo no Terminal (`I1`, `I2`, `I3`)
```bash
sudo docker exec clab-cafeplanalto-r-matriz ip route
sudo docker exec clab-cafeplanalto-r-filial ip route
sudo docker exec clab-cafeplanalto-cliente-carga traceroute -n -m 5 -w 1 -q 1 172.20.10.20
sudo docker exec clab-cafeplanalto-cliente-carga dig @172.20.10.10 loja.cafeplanalto.lab A +noall +answer
sudo docker exec clab-cafeplanalto-cliente-carga curl -sS http://loja.cafeplanalto.lab/produtos | head -c 220
```
- **Esperado:** `r-matriz` aponta `.20.0/24 via 10.0.0.2`; `r-filial` aponta `.10.0/24` e `.99.0/24 via 10.0.0.1`; `traceroute` em **3 saltos** (`172.20.20.1 → 10.0.0.1 → 172.20.10.20`, sem `172.30.0.x`); `dig` retorna `172.20.10.20`; `curl` retorna JSON (HTTP 200).
- **Reprodutibilidade (`I3`):** mostre [`Makefile`](../Makefile) / [`scripts/up-integracao.sh`](../scripts/up-integracao.sh) / [`scripts/provision-zabbix.py`](../scripts/provision-zabbix.py) — `make down && make up` reconstrói tudo do zero (inclusive `Z1–Z8` no Zabbix via API) em ~70s sem passos manuais.

### A3 (`3:00 – 7:00`) — Zabbix 8.0 LTS (`Z1` a `Z8` na Aba 2 `:8080`)
1. **`Z1/Z2` (*Monitoring → Hosts*):** `dns`, `web`, `api`, `db` com **`ZBX` verde** (Agent 2 + Linux/Nginx/PostgreSQL); `r-matriz` e `r-filial` com **`SNMP` verde**.
2. **`Z3` (*Discovery* + *Latest data*):**
   - **LLD:** **Data collection → Hosts → `r-matriz` → Discovery → `Network interfaces discovery`** (`2m`, aba **Filters** mostrando `^eth[1-9][0-9]*$`, exclui `eth0`).
   - **Latest data:** clique em **Latest data** direto na linha de `r-matriz` em **Monitoring → Hosts** *(ou selecione `r-matriz`/`r-filial` e clique em **Apply** — no Zabbix 8.0, Latest data abre vazio sem filtro)*. Filtre **Name** por `Interface eth` (itens LLD) e depois `WAN:` (`wan.rx[eth1]`, `wan.tx[eth1]`).
3. **`Z4` (ICMP):** em **Monitoring → Latest data**, filtre **Hosts = `r-filial`, `cliente-carga`, `sonda`** e **Name = `ICMP` → Apply**, e clique em **Graph** em `ICMP response time` (`< 1 ms`) e `ICMP loss` (`0%`).
4. **`Z5` (*Web scenarios* no host `web`):** config em **Data collection → Hosts → `web` → Web → `Loja Cafe Planalto` → Steps** (`GET /produtos` `200`, `POST /pedidos` `201`); status em **Monitoring → Hosts → `web` → Web**. *(Lembrar: parte da Gerência; `Last failed step` indica o nº do passo falho, `0` = OK.)*
5. **`Z6` (*Triggers* e *Dependencies*):** trigger principal em `r-filial` (`WAN: Enlace ou comunicacao com a Filial indisponivel`) e dependência visível em **Data collection → Hosts → `cliente-carga` → Triggers → `ICMP Ping: Unavailable by ICMP ping` → Dependencies**.
6. **`Z7` (*Monitoring → Maps*):** abra `Cafe Planalto - Topologia de Rede` (todos nós verdes e WAN com RX/TX, perda e latência).
7. **`Z8` (*Dashboard* + Notificação):** **Dashboards → `Cafe Planalto - Infraestrutura`** (`Visao Operacional` + `Topologia de Rede`) e **Alerts / Reports → Action log** (Squid `172.20.99.13:3128` → Telegram).

> **Passagem única para Jean (`6:45–7:00`):** *"Com infraestrutura, rotas, DNS e Zabbix validados, passo para o Jean mostrar a aplicação e a observabilidade."*

---

## 3. Bloco B — Jean (`7:00` a `14:00`)

> **Lívia durante `7:00–14:00`:** deixe o Mapa Z7 / Tela *Problems* e o Telegram prontos para `14:00`, sem disputar o mouse.

### B1 (`7:00 – 8:30`) — Aplicação 3 Camadas, Instrumentação e Carga (`A1`, `A2`, `A3`)
1. **Aba 3 (`:8088`):** aponte `Saúde: ok (postgres)` + aba **Caos & Raio-X**, e compre 1 café pela interface (`#ID`).
2. **Terminal WSL2 (pedido real originado na Filial + `/metrics` + logs JSON):**
   ```bash
   sudo docker exec clab-cafeplanalto-cliente-carga curl -sS -i -X POST http://loja.cafeplanalto.lab/pedidos -H "Content-Type: application/json" -d '{"produto_id":1,"quantidade":1,"cliente":"Filial Ao Vivo"}'
   curl -s http://127.0.0.1:8088/metrics | grep -E "^(http_requests_total|http_request_duration_seconds_bucket|pedidos_|db_pool)" | head -n 12
   sudo docker logs --tail 3 clab-cafeplanalto-api
   ```
- **Destacar:** `POST` da Filial retorna `201`; `/metrics` usa apenas labels de baixa cardinalidade (`metodo`, `rota`, `status`); `trace_id` e `duracao_ms` ficam nos logs JSON; `cliente-carga` (`k6`, `172.20.20.20`) gera ~10 req/s continuamente.

### B2 (`8:30 – 10:30`) — Prometheus, `macvlan`, Blackbox e Alertmanager (`P1`, `P2`, `P3`)
1. **Aba 4 (`:9090/targets`):** mostre **todos os 10 jobs / 13 alvos esperados `UP`**, 100% em `172.20.x.x`/`10.0.0.x` (zero `172.30.0.x`), destacando `nginx-exporter` (`.28`) e `postgres-exporter` (`.29`) na `macvlan` para continuarem reportando `pg_up == 0` mesmo se `db` parar.
2. **Query `/graph`:** `probe_success` retorna **`6` séries = `1`** vindas da sonda na Filial (`172.20.20.30`: 2 HTTP, 1 DNS, 3 ICMP). Diferencie `up` (scrape do exporter) de `probe_success` (teste fim a fim).
3. **Aba 5 (`:9090/alerts`) e Aba 6 (`:9093`):** mostre as 10 regras em [`alerts.yml`](../integrante_B/observability/prometheus/rules/alerts.yml) (`for:`, `severity`), agrupamento, 2 `inhibit_rules` e SMTP Gmail com `dns: [8.8.8.8, 1.1.1.1]` + `send_resolved: true`.

### B3 (`10:30 – 14:00`) — Grafana Provisionado, Loki e SLOs (`P4`, `O1`, `O2`, `O3`)
Na **Aba 7 (`:3000`, pasta `Cafe Planalto`)**, todos carregados de JSON:
1. **`01 - Infraestrutura (Metodo USE)`:** CPU/RAM/Load do host (`node_exporter`), cAdvisor por contêiner, conexões Nginx/PG e duração das sondas Blackbox.
2. **`02 - Aplicacao (Metodo RED) e Correlacao com Logs`:** Taxa (~10 req/s → prova `A3`), Erros 5xx, Latência `p95` (por que `p95` é melhor que média), **painel de logs JSON ao vivo + painel de erros 5xx no Loki**, e **salto de 1 clique (`O2`)** pelo *Data Link* de **Errors 5xx** para o *Explore* no Loki.
3. **`03 - Negocio`:** pedidos/min, faturamento/min, ticket médio e mix catálogo vs. compras.
4. **`04 - SLOs e Orcamento de Erro` (`O3`):** SLO 1 **Disponibilidade `>= 99,5%`** (orçamento `0,5%`) e SLO 2 **Latência `>= 95% <= 300ms`** (orçamento `5%`) com seletor `slo_window`.

---

## 4. Falhas ao Vivo (`14:00` a `18:00` — 12 pts)

> **Regra sem ping-pong:** **1 única passagem** por falha. F5 no navegador **não força coleta nova** — aguarde nova coleta e `[RESOLVED]`. Para restaurar rápido sem perder `eth1`/rotas/`agent2`, prefira **`sudo bash scripts/caos.sh restore <N>`**.

| Falha / Comando | Zabbix (Lívia) | Prometheus / Grafana / Loki (Jean) | Causa Raiz vs. Sintoma |
| --- | --- | --- | --- |
| **1. WAN down**<br/>`r-filial ip link set eth1 down` | SNMP `eth1 DOWN`, 1 problema raiz WAN (sem cascata em filial), Mapa vermelho, Telegram. | `up{job="blackbox_exporter"}==0` → `EnlaceWANOuSondaIndisponivel`; `inhibit_rules` suprime sintomas HTTP/DNS/ICMP; taxa filial zera. | Queda de `eth1` na WAN; matriz (`:8088`) segue no ar (zero vazamento `eth0`). Restaure com `caos.sh restore 1`. |
| **2. Rota removida**<br/>`r-matriz ip route del 172.20.20.0/24` | SNMP mostra `eth1 UP`, mas ICMP para filial falha (`100%` perda); `ip route` prova rota ausente. | `EnlaceWANOuSondaIndisponivel` dispara porque resposta não retorna à sonda `.20.30`. | Diferente da Falha 1: enlace está `UP`, causa é rota estática faltando em `r-matriz`. |
| **3. Latência / perda**<br/>`tc qdisc add dev eth1 root netem delay 300ms loss 5%` | `icmppingsec` sobe p/ ~300ms e perda p/ ~5%. | `LatenciaAltaSondaHTTP` (`>300ms`), **porém `duracao_ms` da API no Loki segue < 20ms**. | Atraso está na WAN (`netem`), não no código FastAPI nem no PostgreSQL. |
| **4. Banco parado**<br/>`docker stop clab-cafeplanalto-db` | Host `db` cai (`ZBX`/ICMP) e cenário web falha (`503`); ICMP da WAN normal. | `pg_up==0` (`BancoPostgreSQLFora`), `TaxaDeErros5xxAlta`, `/health` 503; salto 1-clique no Loki mostra erro PG. | PostgreSQL parado (`pg_up==0`); rede intacta. **Use `caos.sh restore 4`** (sobe `eth1` + `agent2`). |
| **5. API lenta**<br/>`POST /admin/caos latencia_ms=800` | Cenário web acusa duração > 800ms; ICMP/SNMP normais. | `02-RED` `p95 > 800ms` (`LatenciaP95AcimaDoSLO`), Error Budget de latência cai, Loki mostra `duracao_ms > 800`, `/health` 200. | Lentidão dentro da aplicação (`api`), diferente da Falha 3 onde `duracao_ms` interno ficava baixo. |
| **6. Erros 500**<br/>`POST /admin/caos taxa_erro=0.2` | Cenário web falha intermitentemente; DB/ICMP normais. | `TaxaDeErros5xxAlta` dispara e notifica SMTP; Loki mostra logs `status=500` + `trace_id`; Error Budget de disponibilidade zera (`0%`). | Exceções `500` na API (`20%`), com `pg_up==1` e `/health` `200 OK`. |
| **7. DNS fora**<br/>`docker stop clab-cafeplanalto-dns` | `dns` cai, `net.dns` em `web` falha e cenário web falha. | `blackbox_dns==0` (`DNSInternoFalhando`), porém **acesso por IP direto** (`172.20.10.20/health`) **segue 200 OK** e Alertmanager envia Gmail via `8.8.8.8`. | CoreDNS parado (`.10:53`); serviços respondem por IP. **Use `caos.sh restore 7`**. |
| **Extra: Combinada**<br/>*(Ex.: `2 + 4`)* | Fecha a rede: SNMP `eth1 UP` + ICMP filial falha + `r-matriz ip route` sem `.20.0/24` (**Falha 2**). | Fecha a matriz local: `:8088/health` `503` + `pg_up==0` + logs PG no Loki (**Falha 4**). | Separar as duas causas raiz em camadas sem misturar sintomas. |

```bash
# Comandos pontuais de apoio (somente se precisar confirmar hipótese após olhar Zabbix/Grafana):
sudo docker exec clab-cafeplanalto-r-filial ip -br link show dev eth1
sudo docker exec clab-cafeplanalto-r-matriz ip route get 172.20.20.20
sudo docker exec clab-cafeplanalto-r-filial tc qdisc show dev eth1
sudo docker inspect clab-cafeplanalto-db clab-cafeplanalto-dns --format '{{.Name}} | {{.State.Status}}'
sudo bash scripts/caos.sh restore 1   # troque pelo número 1..7
```

---

## 5. Arguição Individual Cruzada (`18:00` a `20:00`)

### Perguntas para Jean (sobre Parte A)
| Tema | Resposta direta | Onde provar |
| --- | --- | --- |
| **Anti-`eth0`** | Rotas `/16` e `/30` vão por `eth1` (Longest Prefix Match); Zabbix/Prometheus ficam na `macvlan` (`gw_priority: 100` / default `172.20.99.1`). | `docker exec cafeplanalto-clab-prometheus ip route` |
| **WAN `/30`** | 2 bits de host → 2 IPs usáveis (`10.0.0.1` e `.2`) para enlace ponto a ponto sem desperdício. | `ip route` em `r-matriz`/`r-filial` |
| **SNMP / LLD** | SNMPv2c em `eth1+`; LLD filtra `^eth[1-9][0-9]*$` (exclui `eth0`); itens do mapa usam nome (`wan.rx[eth1]`), imunes a troca de `ifIndex`. | Zabbix → `r-matriz` → *Discovery* / *Latest data* |
| **Dependências** | `cliente-carga` e `sonda` dependem da trigger de queda do `r-filial` para evitar cascata de alertas. | Zabbix → *Triggers* → aba *Dependencies* |
| **Proxy Squid** | `macvlan` isola Zabbix da internet; Squid (`.13:3128`) libera `CONNECT` só de `.99.10` p/ `api.telegram.org:443`. | `integrante_A/zabbix/telegram-proxy/squid.conf` |
| **`agent2` vs. Exporters** | `agent2` (`:10050`) embarca plugins no host; no Prometheus cada tecnologia expõe um endpoint HTTP dedicado (`:9100`, `:9113`, `:9187`, `:8080`). | Zabbix *Hosts* vs. `:9090/targets` |

### Perguntas para Lívia (sobre Parte B)
| Tema | Resposta direta | Onde provar |
| --- | --- | --- |
| **Pull vs. Push e `p95`** | Prometheus usa Pull HTTP (`15s`); `up==0` já detecta queda. `p95` (`histogram_quantile`) evita que médias mascarem *outliers*. | `:9090/targets` + painel `02 - RED` |
| **Cardinalidade** | `pedido_id` e `trace_id` não entram como labels no Prometheus (explodiriam séries em RAM); vão para logs JSON no Loki. | `/metrics` vs. painel Loki em `02 - RED` |
| **Correlação `O2`** | Promtail lê `docker.sock` → Loki; *Data Link* do `02 - RED` abre *Explore* no intervalo `${__from}`..`${__to}` com `{service="api"} \| json \| status >= 500`. | Clique no *Data Link* em `02 - RED` |
| **SLOs e Budget** | 99,5% sem 5xx (orçamento 0,5%) e 95% `<= 300ms` (orçamento 5%); se exceder a tolerância, o orçamento zera. | Dashboard `04 - SLOs` (`slo_window`) |
| **Exporters `macvlan`** | `.28` (Nginx) e `.29` (Postgres) ficam desacoplados na Gerência atravessando `r-matriz`, reportando `pg_up==0` quando `db` para. | `:9090/targets` + `docker-compose.integracao.yml` |
| **IaC e Alertmanager** | Grafana/regras são arquivos JSON/YAML versionados; Alertmanager usa `obs-acesso` + `dns: [8.8.8.8, 1.1.1.1]` para enviar Gmail mesmo sem CoreDNS. | `alerts.yml` + `integrante_B/observability/grafana/` |

---

## 6. Plano B (`3+3+4+4 min`) e Checkpoints de Relógio

Caso o professor peça exatamente os 4 blocos do enunciado:
- **`0:00–3:00` (Lívia — Arquitetura):** topologia, caminho ida/volta e separação `eth0` vs. `172.20.x.x`.
- **`3:00–6:00` (Lívia — Infra + `I3`):** `ip route`, `traceroute`, `dig`, `curl /produtos`, `make up` + `provision-zabbix.py`.
- **`6:00–10:00` (Lívia — Zabbix):** `Z1`–`Z8` na mesma ordem reduzida.
- **`10:00–14:00` (Jean — Parte B em 4 min):** `10:00–10:50` Loja + `POST 201` filial + `/metrics` + logs JSON + `k6` → `10:50–12:00` Targets `10/10 UP` + `probe_success=1` + Alerts/Alertmanager → `12:00–14:00` dashboards `01 USE`, `02 RED` + salto 1-clique Loki, `03 Negócio` e `04 SLOs`.
- **Checkpoints no plano principal (`7+7`):** Lívia no terminal em **`1:30`**, no Zabbix em **`3:00`**, passa ao Jean em **`6:45`**; Jean no Prometheus em **`8:30`**, no Grafana em **`10:30`**, encerra nos SLOs em **`13:45`**.
