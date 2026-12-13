# 07 — Teoria das Tarefas do Novo Barema (Causa Raiz vs. Sintoma)

Este módulo consolida o que acontece internamente em cada uma das **5 tarefas fixas + Bônus** do [`Anexo - Atualizacao do barema.pdf`](../Anexo%20-%20Atualizacao%20do%20barema.pdf), explicando **causa raiz vs. sintoma**, o papel de cada ferramenta e o motivo das decisões técnicas implementadas.

> Para os comandos passo a passo e cronometragem do vídeo de até 10 minutos, consulte [`docs/Roteiro_Apresentacao_e_Evidencias.md`](../Roteiro_Apresentacao_e_Evidencias.md).

---

## 1. Tarefa 1 — Reconstruir a Café Planalto do Zero (`I`, `A`)

- **O que acontece:** `make down && make up` desmonta a pilha da Parte B, a pilha Zabbix (preservando o volume persistente `cafeplanalto-zabbix-postgres-data`) e os enlaces Containerlab (`--cleanup`); em seguida recria bridges (`sw-servicos`, `sw-filial`, `sw-gerencia`), implanta os 9 nós com `topology.integracao.yml`, restaura IPs/rotas/SNMP/Agent 2 via `start-lab.sh`, reaplica o provisionamento completo `Z1–Z8` via API (`scripts/provision-zabbix.py`), sobe os 10 serviços de observabilidade da Parte B, ativa encaminhamentos locais (`scripts/acesso-local.sh up`) e executa `scripts/verify-integracao.sh`.
- **Prova de roteamento e aplicação a partir da Filial:**
  - `POST http://loja.cafeplanalto.lab/pedidos` a partir de `clab-cafeplanalto-cliente-carga` resolve `loja.cafeplanalto.lab` no CoreDNS (`172.20.10.10`), atravessa `r-filial` e `r-matriz`, passa pelo Nginx (`web`) e pela FastAPI (`api`) e grava no PostgreSQL (`db`), retornando **`HTTP 201`**.
  - `traceroute -n 172.20.10.20` no mesmo contêiner comprova os 3 saltos pela rede de dados: `172.20.20.1` (`r-filial`) → `10.0.0.1` (`r-matriz`) → `172.20.10.20` (`web`), provando zero vazamento pela `eth0`.

---

## 2. Tarefa 2 — Acompanhar a Queda da Filial no Zabbix (`Z`)

- **Causa raiz:** parada completa do roteador da filial (`docker stop clab-cafeplanalto-r-filial`).
- **Por que aparece apenas 1 problema no Zabbix (sem cascata nem duplicidade):**
  1. Em [`scripts/provision-zabbix.py`](../../scripts/provision-zabbix.py), as triggers dos hosts da filial (`cliente-carga` e `sonda`) e demais triggers ICMP/SNMP do `r-filial` têm **dependência** apontando para a trigger raiz `WAN: Enlace ou comunicacao com a Filial indisponivel` (`max(/r-filial/icmpping,#3)=0`). Assim, quando `r-filial` cai, o Zabbix suprime alertas derivados dos hosts atrás dele.
  2. A macro `{$IFCONTROL:"eth1"} = "0"` aplicada em `r-matriz` e `r-filial` evita que a interface WAN dispare um segundo alerta de *Link down* em `r-matriz` concorrendo com a trigger raiz do `r-filial`.
- **Mapa e Notificação Real:** o mapa `Cafe Planalto - Topologia de Rede` muda o estado de `r-filial` para vermelho e a Action `Cafe Planalto - Alertas Telegram` (vinculada aos 3 grupos `Cafe Planalto/*`) envia o incidente pelo proxy Squid (`172.20.99.13:3128`) usando o fuso **`America/Bahia` (UTC-3)** e modelos distintos para incidente (`🔴`) e recuperação (`🟢`).
- **Por que `ip route` precisa ser conferido ao religar:** quando um contêiner Containerlab é parado (`docker stop`), seus pares `veth` ligados ao `r-matriz` e à `sw-filial` desaparecem do namespace e precisam ser recriados (`containerlab deploy`) com as rotas estáticas (`172.20.10.0/24` e `172.20.99.0/24 via 10.0.0.1`) e o daemon `snmpd` religados — automatizado em `scripts/caos.sh restore t2` (ou `start-lab.sh`).

---

## 3. Tarefa 3 — Rastrear Erros 500 da Loja no Grafana (`P`, `O`)

- **Causa raiz vs. sintoma:** `POST /admin/caos` com `taxa_erro=0.2` injeta exceções HTTP `500` em 20% das requisições protegidas pelo middleware da FastAPI (enquanto `/health` continua `200 OK` e `pg_up == 1`, provando que o PostgreSQL está saudável).
- **Por que o `cliente-carga` (`k6`) é indispensável:** sem tráfego contínuo (~10 req/s vindos de `172.20.20.20`), não há requisições sendo processadas e a taxa de erros não aparece no gráfico nem dispara alertas.
- **Ajuste temporal para caber no vídeo:**
  - Em `prometheus.clab.yml`, o job `api` coleta a cada **`5s`** (global `10s`, avaliação `5s`).
  - Em `alerts.yml`, `TaxaDeErros5xxAlta` avalia `rate(...[30s]) > 0.05` com **`for: 10s`** (e Alertmanager usa `group_wait: 5s`), permitindo observar disparo e auto-resolução em ~15–25s após ligar/desligar o caos.
- **Correlação de 1 clique (`O2`):** no painel **Errors — Taxa de Erros 5xx (%)** do dashboard `02 - Aplicacao (Metodo RED) e Correlacao com Logs`, o *Data Link* passa `${__from}` e `${__to}` ao Loki Explore filtrando `{service="api"} | json | status == 500`, exibindo as requisições falhas com `trace_id` e `duracao_ms`.

---

## 4. Tarefa 4 — Parar o Banco de Dados e Achar a Causa (`Z`, `O`)

- **Causa raiz vs. sintoma:** `docker stop clab-cafeplanalto-db` derruba o PostgreSQL (`172.20.10.22:5432`). O sintoma visível na loja é `/health` retornando **`HTTP 503`** (`{"status":"error","database":"unavailable"}`) e falhas nas rotas `/produtos` e `/pedidos`.
- **Por que o Zabbix detecta rápido mesmo com o `db` parado:** quando o contêiner `db` para, o `zabbix_agent2` que roda dentro dele também para. Por isso `scripts/provision-zabbix.py` adiciona no host `db` um *Simple Check* **`net.tcp.service[tcp,172.20.10.22,5432]`** (`15s`) executado pelo próprio `zabbix-server` através do `r-matriz`, com a trigger `PostgreSQL: Banco de dados indisponivel (porta TCP 5432)`.
- **Por que o Prometheus e o Loki continuam informando a causa:**
  - O `postgres-exporter` (`172.20.99.29`) roda desacoplado na `macvlan` atravessando o `r-matriz`, reportando `pg_up == 0` (`BancoPostgreSQLFora`).
  - A API não trava (`pool_timeout=3.0s`) e emite logs JSON com `status: 503` e `erro` de conexão no PostgreSQL, visíveis imediatamente no Loki.
- **Recuperação:** `scripts/caos.sh restore t4` (ou `docker start` + `start-lab.sh`) recria `eth1` (`172.20.10.22/24`), restaura rotas e Agent 2; o pool da API (`check_connection`) reconecta sozinho sem reiniciar a API e `/health` volta a **`200 OK`**.

---

## 5. Tarefa 5 — Degradar a WAN e Medir o Impacto na Filial (`Z`, `P`)

- **Causa raiz:** `tc qdisc add dev eth1 root netem delay 300ms loss 5%` no `r-filial` introduz atraso artificial de `300 ms` e perda de pacotes de `5%` na saída da interface WAN `eth1`.
- **Visão no Zabbix (`Z4`):** nos itens ICMP de `r-filial` (`icmppingsec[10.0.0.2,100,...]` e `icmppingloss[10.0.0.2,100,...]`), a latência medida sobe de `< 1 ms` para `~300 ms` e a perda registra `~3–6%`.
- **Por que o Grafana `02 - RED` tem dois painéis de `p95` lado a lado:**
  1. **`Duration (Matriz) — Latencia Interna da API p50/p95/p99 (ms)`** (`histogram_quantile(0.95, ...)`): mede o tempo dentro da Matriz (`api` ↔ `db`), que **permanece baixo** porque a API e o banco estão saudáveis.
  2. **`Duration (Filial via WAN) — Latencia p95 da Loja nas Sondas HTTP (ms)`** (`quantile_over_time(0.95, probe_duration_seconds{job="blackbox_http"}[1m]) * 1000`): mede a duração completa vista pela sonda na Filial atravessando a WAN (`DNS + TCP + HTTP ida e volta`, podendo somar vários RTTs de `300 ms` + retransmissões por perda de `5%`, subindo para `~900–1900 ms`).
  - Comparando os dois painéis no mesmo dashboard, fica provado que o gargalo é a **rede WAN** e não o código da API!
- **Normalização:** `tc qdisc del dev eth1 root` remove a regra e ambos os indicadores (Zabbix ICMP e Grafana `p95` das sondas HTTP) retornam ao normal.

---

## 6. Bônus — Derrubar o DNS e Mostrar que a Loja Some pelo Nome (`I`, `P`)

- **Causa raiz vs. sintoma:** `docker stop clab-cafeplanalto-dns` para o CoreDNS (`172.20.10.10:53`). A loja (`web` `.20`, `api` `.21`, `db` `.22`) continua saudável, mas clientes da Filial não resolvem `loja.cafeplanalto.lab`.
- **Prova em camadas:**
  - `curl http://loja.cafeplanalto.lab/health` na Filial falha na resolução DNS.
  - `curl -H 'Host: loja.cafeplanalto.lab' http://172.20.10.20/health` retorna **`HTTP 200 OK`**, provando conectividade IP e saúde da loja intactas.
  - No Prometheus (`probe_success{job="blackbox_dns"}`), o valor cai de **`1` para `0`** (com `scrape_timeout: 8s` maior que `timeout: 5s` do Blackbox para garantir retorno `probe_success = 0` em vez de falha de scrape).
- **Recuperação:** `scripts/caos.sh restore bonus` (ou `docker start` + `start-lab.sh`) restaura a interface `eth1` (`172.20.10.10/24`) do `dns`, retornando `probe_success{job="blackbox_dns"}` para **`1`** e o acesso pelo nome para `200 OK`.
