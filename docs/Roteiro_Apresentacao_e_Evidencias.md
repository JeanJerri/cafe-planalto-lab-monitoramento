# Roteiro de Gravação — Café Planalto (Vídeo de até 10 min)

Roteiro oficial adaptado ao [`Anexo - Atualizacao do barema.pdf`](Anexo%20-%20Atualizacao%20do%20barema.pdf) (**5 tarefas de 2,0 pts = 10,0 pts + 1 tarefa bônus de 2,0 pts**, sem arguição). Para os guias individuais com falas prontas de cada integrante, consulte [`Roteiro_Apresentacao_Livia_Cafe_Planalto.md`](Roteiro_Apresentacao_Livia_Cafe_Planalto.md) e [`Roteiro_Apresentacao_Jean_Cafe_Planalto.md`](Roteiro_Apresentacao_Jean_Cafe_Planalto.md).

## Regras Obrigatórias do Vídeo
- **Duração máxima:** **10 minutos** (cronograma alvo abaixo: **`9m45s`**).
- **Presença:** **os dois integrantes precisam aparecer** no vídeo (ex.: chamada Google Meet gravada com câmeras abertas e tela compartilhada).
- **Execução ao vivo:** só pontua o que aparece sendo executado na gravação (sem pular comandos por print e sem editar configuração manualmente no meio da Tarefa 1).

| Faixa | Bloco | Condução Principal | Pontos |
| --- | --- | --- | --- |
| **0:00 – 0:30** | **Abertura + Diagrama** | **Lívia e Jean** | Intro |
| **0:30 – 2:00** | **Tarefa 1 — Reconstruir do zero (I, A)** | **Lívia → Jean** | 2,0 |
| **2:00 – 3:30** | **Tarefa 2 — Queda do `r-filial` no Zabbix (Z)** | **Lívia** | 2,0 |
| **3:30 – 5:00** | **Tarefa 3 — Erros 500 no Grafana e Loki (P, O)** | **Jean** | 2,0 |
| **5:00 – 6:30** | **Tarefa 4 — Parar o PostgreSQL e achar a causa (Z, O)** | **Lívia + Jean** | 2,0 |
| **6:30 – 8:15** | **Tarefa 5 — Degradar WAN e medir impacto na filial (Z, P)** | **Lívia + Jean** | 2,0 |
| **8:15 – 9:45** | **Bônus — Derrubar DNS e testar por nome vs. IP (I, P)** | **Jean** | +2,0 |

---

## 1. Preparo Antes de Gravar

1. **WSL2 (Docker Engine nativo do Ubuntu, Docker Desktop fechado) e `socat` instalado (`sudo apt install -y socat`):**
   ```bash
   sudo systemctl start docker.socket docker.service
   cd ~/Projeto_Final
   make test          # Esperado: 22 passed
   make caos-status   # Confirma ambiente limpo antes de iniciar
   ```
2. **Abas do navegador abertas e organizadas:**
   1. Diagrama da topologia ([`README.md`](../README.md))
   2. `http://127.0.0.1:8080` — **Zabbix** (*Monitoring → Problems* e *Monitoring → Maps → `Cafe Planalto - Topologia de Rede`* em abas lado a lado)
   3. `http://127.0.0.1:3000` — **Grafana** (`02 - Aplicacao (Metodo RED) e Correlacao com Logs`, refresh `5s`)
   4. `http://127.0.0.1:9090/alerts` e `http://127.0.0.1:9090/graph` — **Prometheus**
   5. `http://127.0.0.1:9093` — **Alertmanager** + **Telegram** visível (para Tarefa 2)

---

## 2. Roteiro Cronometrado das Tarefas

### Abertura (`0:00 – 0:30`) — Apresentação da Dupla e Topologia
- **Lívia e Jean** se identificam com câmera aberta e mostram o diagrama da topologia no [`README.md`](../README.md):
  - **Filial (`172.20.20.0/24`):** `cliente-carga` (`.20`, `k6` contínuo) e `sonda` (`.30`, Blackbox Exporter).
  - **WAN (`10.0.0.0/30`):** `r-filial` (`.2`) ↔ `r-matriz` (`.1`).
  - **Matriz:** **LAN Serviços (`172.20.10.0/24`)** (`dns .10`, `web .20`, `api .21`, `db .22`) e **LAN Gerência (`172.20.99.0/24` via `macvlan`)** (`Zabbix .10–.13`, `Prometheus/Alertmanager/Grafana/Loki/Exporters .20–.29`).
  - **Regra de ouro:** `172.30.0.0/24` (`eth0`) isolada apenas para gestão OOB; zero coleta passa por `eth0`.

---

### Tarefa 1 (`0:30 – 2:00` — 2,0 pts) — Reconstruir a Café Planalto do zero (I, A)
> **Meta:** destruir e subir tudo com um único comando sem editar nada no meio, criar um pedido a partir da filial e provar com `traceroute` que o caminho passa pelos dois roteadores.

```bash
make down && make up
sudo docker exec clab-cafeplanalto-cliente-carga curl -sS -i -X POST http://loja.cafeplanalto.lab/pedidos \
  -H "Content-Type: application/json" \
  -d '{"produto_id":1,"quantidade":1,"cliente":"filial-video"}'
sudo docker exec clab-cafeplanalto-cliente-carga traceroute -n -m 5 -w 1 -q 1 172.20.10.20
```
- **O que mostrar:**
  - `make down && make up` destrói e reconstrói os 23 contêineres (Containerlab + Zabbix + Observabilidade B) e conclui `make verify` automaticamente (~70s).
  - `POST /pedidos` de dentro de `clab-cafeplanalto-cliente-carga` retorna **`HTTP/1.1 201 Created`**.
  - `traceroute` comprova os 3 saltos pela rede de dados: **`172.20.20.1` (`r-filial`) → `10.0.0.1` (`r-matriz`) → `172.20.10.20` (`web`)**.

---

### Tarefa 2 (`2:00 – 3:30` — 2,0 pts) — Acompanhar a queda da filial no Zabbix (Z)
> **Meta:** mostrar no Zabbix (com *Problems* e *Maps* já abertos) um único problema raiz sem cascata, o mapa mudando de cor, a notificação Telegram no celular e a recuperação com `ip route` verificado.

```bash
# 1. Com Zabbix Problems e Mapa abertos na tela, derrubar r-filial:
sudo docker stop clab-cafeplanalto-r-filial

# 2. Após mostrar problema único + mapa vermelho + Telegram no celular, religar:
sudo bash scripts/caos.sh restore t2
# (Ou pelos comandos diretos: sudo docker start clab-cafeplanalto-r-filial && printf 's\n' | sudo bash integrante_A/start-lab.sh)

# 3. Conferir que as rotas estáticas voltaram em r-filial:
sudo docker exec clab-cafeplanalto-r-filial ip route
```
- **O que mostrar:**
  - Em *Monitoring → Problems*, apenas **`WAN: Enlace ou comunicacao com a Filial indisponivel`** no host `r-filial` (dependências em `cliente-carga` e `sonda` impedem alertas em cascata).
  - No mapa **`Cafe Planalto - Topologia de Rede`**, o nó `r-filial` muda para vermelho.
  - Notificação **`🔴 CAFÉ PLANALTO | INCIDENTE`** no Telegram (horário `America/Bahia`).
  - Após religar, `ip route` exibe `172.20.10.0/24 via 10.0.0.1 dev eth1` e `172.20.99.0/24 via 10.0.0.1 dev eth1`, o mapa volta a verde e chega **`🟢 CAFÉ PLANALTO | RESOLVIDO`**.

---

### Tarefa 3 (`3:30 – 5:00` — 2,0 pts) — Rastrear erros 500 da loja no Grafana (P, O)
> **Meta:** enviar `POST /admin/caos` com `taxa_erro=0.2`, mostrar taxa de erros no RED, alerta disparando, logs `500` no Loki com 1 clique, desligar o caos e mostrar o alerta se resolvendo.

```bash
# 1. Confirmar carga contínua no painel Rate (~10 req/s vindos do cliente-carga) e injetar 20% de erro 500:
sudo docker exec clab-cafeplanalto-cliente-carga curl -sS -X POST http://loja.cafeplanalto.lab/admin/caos \
  -H "Content-Type: application/json" -d '{"latencia_ms": 0, "taxa_erro": 0.2}'

# 2. Após mostrar pico no RED, FIRING em :9090/alerts e 1-clique no Loki, normalizar:
sudo docker exec clab-cafeplanalto-cliente-carga curl -sS -X POST http://loja.cafeplanalto.lab/admin/caos \
  -H "Content-Type: application/json" -d '{"latencia_ms": 0, "taxa_erro": 0.0}'
```
- **O que mostrar:**
  - No Grafana (`02 - RED`), **Rate** mostra ~10 req/s do `k6` e **Errors — Taxa de Erros 5xx (%)** sobe para ~20%.
  - Em `:9090/alerts` (janela `[30s]`, `for: 10s`) e `:9093`, **`TaxaDeErros5xxAlta`** entra em **`Firing`** em ~15–20s.
  - **1 clique** no gráfico **Errors** → **Abrir logs HTTP 500 da API no Loki (este intervalo)** abre o *Explore* no Loki com linhas JSON `"status": 500` e `trace_id`.
  - Ao zerar `taxa_erro=0.0`, a taxa cai e **`TaxaDeErros5xxAlta`** se resolve automaticamente (~20–25s).

---

### Tarefa 4 (`5:00 – 6:30` — 2,0 pts) — Parar o banco de dados e achar a causa (Z, O)
> **Meta:** mostrar `/health` retornando `200`, rodar `docker stop clab-cafeplanalto-db`, mostrar trigger do PostgreSQL no Zabbix e logs de erro de conexão no Loki, religar o banco e mostrar `/health` voltando a `200`.

```bash
# 1. Comparação inicial (/health = 200) e parada do banco:
curl -i http://127.0.0.1:8088/health
sudo docker stop clab-cafeplanalto-db
curl -i http://127.0.0.1:8088/health   # Mostra HTTP 503

# 2. Após mostrar trigger do PostgreSQL no Zabbix e logs no Loki, religar o banco:
sudo bash scripts/caos.sh restore t4
# (Ou: sudo docker start clab-cafeplanalto-db && printf 's\n' | sudo bash integrante_A/start-lab.sh)

# 3. Confirmar recuperação da interface eth1/rede e do /health:
sudo docker exec clab-cafeplanalto-db ip -br addr show dev eth1
curl -i http://127.0.0.1:8088/health   # Volta a HTTP 200
```
- **O que mostrar:**
  - No Zabbix (*Monitoring → Problems*), dispara **`PostgreSQL: Banco de dados indisponivel (porta TCP 5432)`** no host `db`.
  - No Grafana (`02 - RED` painel de erros Loki ou *Explore*), aparecem logs JSON de falha de acesso/conexão ao PostgreSQL com `status: 503`.
  - Após `caos.sh restore t4`, a interface `eth1` (`172.20.10.22/24`) está ativa e `/health` volta a **`HTTP/1.1 200 OK`** (`{"status":"ok","database":"postgres"}`) sem reiniciar a API.

---

### Tarefa 5 (`6:30 – 8:15` — 2,0 pts) — Degradar a WAN e medir o impacto na filial (Z, P)
> **Meta:** aplicar `netem delay 300ms loss 5%` no `r-filial` com `ping` antes/depois, mostrar latência e perda ICMP no Zabbix e o `p95` da loja subindo no Grafana, remover a regra e mostrar a normalização.

```bash
# 1. Ping baseline (antes) e injeção da degradação na WAN:
sudo docker exec clab-cafeplanalto-cliente-carga ping -c 3 172.20.10.20
sudo docker exec clab-cafeplanalto-r-filial tc qdisc add dev eth1 root netem delay 300ms loss 5%
sudo docker exec clab-cafeplanalto-cliente-carga ping -c 4 172.20.10.20

# 2. Após mostrar Zabbix (ICMP) e Grafana (p95 Filial via WAN), remover a regra:
sudo docker exec clab-cafeplanalto-r-filial tc qdisc del dev eth1 root
sudo docker exec clab-cafeplanalto-cliente-carga ping -c 3 172.20.10.20
```
- **O que mostrar:**
  - `ping` salta de `< 1 ms` para **`~300 ms`** (e com eventual perda ~5%).
  - No Zabbix (*Monitoring → Latest data* em `r-filial`, filtros `ICMP`), **`WAN: ICMP response time (10.0.0.2)`** sobe para `~0.3 s` e **`WAN: ICMP loss (10.0.0.2)`** marca perda (~5%).
  - No Grafana (`02 - RED`), o painel **`Duration (Filial via WAN) — Latencia p95 da Loja nas Sondas HTTP (ms)`** (`quantile_over_time(0.95, probe_duration_seconds{job="blackbox_http"}[1m]) * 1000`) sobe para **`~900–1900 ms`** (enquanto o painel vizinho `Duration (Matriz)` da API interna continua normal — provando que o gargalo é a WAN!).
  - Após `tc qdisc del dev eth1 root`, tanto o ICMP no Zabbix quanto a sonda atual e o `p95` no Grafana normalizam.

---

### Bônus (`8:15 – 9:45` — +2,0 pts) — Derrubar o DNS e mostrar que a loja some pelo nome (I, P)
> **Meta:** rodar `docker stop clab-cafeplanalto-dns`, provar na filial que `curl` pelo nome falha mas funciona pelo IP da loja, mostrar `probe_success` da sonda DNS caindo de `1` para `0` no Prometheus, religar o DNS e confirmar recuperação.

```bash
# 1. Parar o CoreDNS:
sudo docker stop clab-cafeplanalto-dns

# 2. A partir da filial, testar por nome (falha) e por IP (funciona 200):
sudo docker exec clab-cafeplanalto-cliente-carga curl -sS --max-time 5 http://loja.cafeplanalto.lab/health || true
sudo docker exec clab-cafeplanalto-cliente-carga curl -sS --max-time 5 -H 'Host: loja.cafeplanalto.lab' http://172.20.10.20/health

# 3. Após mostrar probe_success{job="blackbox_dns"} == 0 no Prometheus (:9090/graph), religar o DNS:
sudo bash scripts/caos.sh restore bonus
# (Ou: sudo docker start clab-cafeplanalto-dns && printf 's\n' | sudo bash integrante_A/start-lab.sh)

# 4. Confirmar interface eth1 do dns, resolução e recuperação da sonda:
sudo docker exec clab-cafeplanalto-dns ip -br addr show dev eth1
sudo docker exec clab-cafeplanalto-cliente-carga curl -sS --max-time 5 http://loja.cafeplanalto.lab/health
```
- **O que mostrar:**
  - `curl http://loja.cafeplanalto.lab/health` falha por resolução de nome; `curl -H 'Host: loja.cafeplanalto.lab' http://172.20.10.20/health` retorna **`200 OK`** (`{"status":"ok","database":"postgres"}`).
  - No Prometheus (`:9090/graph`), a query `probe_success{job="blackbox_dns"}` cai de **`1`** para **`0`**.
  - Após religar o CoreDNS, a interface `eth1` (`172.20.10.10/24`) volta, `probe_success{job="blackbox_dns"}` retorna a **`1`** e o acesso pelo nome volta a responder `200 OK`.
