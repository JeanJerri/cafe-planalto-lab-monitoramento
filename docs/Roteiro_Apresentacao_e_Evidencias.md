# Roteiro de Gravação — Café Planalto (Vídeo de até 10 min)

Roteiro oficial adaptado ao [`Anexo - Atualizacao do barema.pdf`](Anexo%20-%20Atualizacao%20do%20barema.pdf) (**5 tarefas de 2,0 pts = 10,0 pts + 1 tarefa bônus de 2,0 pts**, sem arguição). Para os guias individuais com falas prontas de cada integrante, consulte [`Roteiro_Apresentacao_Livia_Cafe_Planalto.md`](Roteiro_Apresentacao_Livia_Cafe_Planalto.md) e [`Roteiro_Apresentacao_Jean_Cafe_Planalto.md`](Roteiro_Apresentacao_Jean_Cafe_Planalto.md).

## Regras Obrigatórias do Vídeo
- **Duração máxima:** **10 minutos** (cronograma alvo abaixo: **`9m45s`**).
- **Presença:** **os dois integrantes precisam aparecer** no vídeo (ex.: chamada Google Meet gravada com câmeras abertas e tela compartilhada).
- **Duas máquinas separadas com causalidade real:** cada tarefa roda ponta a ponta na máquina de quem está compartilhando a tela no bloco (apenas 3 trocas rápidas de tela de ~5s em `3:25`, `6:30` e `8:10`), sem pular comandos por print e sem editar configuração manualmente no meio da Tarefa 1.

| Faixa | Bloco | Tela Compartilhada | Narração / Execução | Pontos |
| --- | --- | --- | --- | --- |
| **0:00 – 0:30** | **Abertura + Diagrama** | **Tela da Lívia** | **Lívia e Jean** se apresentam; Lívia mostra diagrama | Intro |
| **0:30 – 2:00** | **Tarefa 1 — Reconstruir do zero (I, A)** | **Tela da Lívia** | **Lívia executa tudo** (`make down && make up`, `POST /pedidos`, `traceroute`); Jean narra o `POST /pedidos` | 2,0 |
| **2:00 – 3:25** | **Tarefa 2 — Queda do `r-filial` no Zabbix (Z)** | **Tela da Lívia** | **Lívia executa tudo** (Zabbix + Telegram) | 2,0 |
| *3:25 – 3:30* | *Transição de tela (~5s)* | *Lívia → **Jean*** | *Lívia para compartilhamento; Jean compartilha* | — |
| **3:30 – 5:00** | **Tarefa 3 — Erros 500 no Grafana e Loki (P, O)** | **Tela do Jean** | **Jean executa tudo** | 2,0 |
| **5:00 – 6:30** | **Tarefa 4 — Parar o PostgreSQL e achar a causa (Z, O)** | **Tela do Jean** | **Jean executa tudo** (inclusive abre Zabbix `:8080` dele); Lívia narra a trigger TCP `5432` | 2,0 |
| *6:30 – 6:35* | *Transição de tela (~5s)* | *Jean → **Lívia*** | *Jean para compartilhamento; Lívia compartilha* | — |
| **6:35 – 8:10** | **Tarefa 5 — Degradar WAN e medir impacto na filial (Z, P)** | **Tela da Lívia** | **Lívia executa tudo** (inclusive abre Grafana `:3000` dela); Jean narra o `p95` WAN vs. Matriz | 2,0 |
| *8:10 – 8:15* | *Transição de tela (~5s)* | *Lívia → **Jean*** | *Lívia para compartilhamento; Jean compartilha* | — |
| **8:15 – 9:45** | **Bônus — Derrubar DNS e testar por nome vs. IP (I, P)** | **Tela do Jean** | **Jean executa tudo**; encerram juntos | +2,0 |

---

## 1. Preparo Antes de Gravar (Duas Máquinas)

Em ambas as máquinas no WSL2 (Docker Engine nativo do Ubuntu, Docker Desktop fechado, `socat` e `docker-compose-plugin` instalados):
```bash
sudo systemctl start docker.socket docker.service
cd ~/Projeto_Final
make test          # Esperado: 22 passed
```

- **Máquina da Lívia (blocos 0:00–3:25 e 6:35–8:10):**
  1. Rode `make caos-status` antes de gravar para confirmar que não há resíduo pendente (ela executará `make down && make up` ao vivo na Tarefa 1).
  2. Deixe abertas: diagrama da topologia ([`README.md`](../README.md)), `http://127.0.0.1:8080` (**Problems**, **Maps → `Cafe Planalto - Topologia de Rede`** e **Latest data** de `r-filial` filtrado por `ICMP`), `http://127.0.0.1:3000` (**Grafana** `02 - Aplicacao (Metodo RED) e Correlacao com Logs`, refresh `5s`) e o **Telegram** no celular.
- **Máquina do Jean (blocos 3:30–6:30 e 8:15–9:45):**
  1. Rode **`make up` e `make caos-status` antes de iniciar a gravação** (deixando o ambiente já aquecido com `cliente-carga` a ~10 req/s e `/health=200`).
  2. Deixe abertas e logadas: `http://127.0.0.1:3000` (**Grafana** `02 - Aplicacao (Metodo RED) e Correlacao com Logs`, refresh `5s`), `http://127.0.0.1:9090/alerts`, `http://127.0.0.1:8080` (**Zabbix → Monitoring → Problems**, para a Tarefa 4), `http://127.0.0.1:9090/graph?g0.expr=probe_success%7Bjob%3D%22blackbox_dns%22%7D&g0.tab=1` (pronto para o Bônus) e `http://127.0.0.1:9093` (**Alertmanager**).

---

## 2. Roteiro Cronometrado das Tarefas

### Abertura (`0:00 – 0:30` | Tela da Lívia) — Apresentação da Dupla e Topologia
- **Lívia e Jean** se identificam com câmera aberta e mostram o diagrama da topologia no [`README.md`](../README.md):
  - **Filial (`172.20.20.0/24`):** `cliente-carga` (`.20`, `k6` contínuo) e `sonda` (`.30`, Blackbox Exporter).
  - **WAN (`10.0.0.0/30`):** `r-filial` (`.2`) ↔ `r-matriz` (`.1`).
  - **Matriz:** **LAN Serviços (`172.20.10.0/24`)** (`dns .10`, `web .20`, `api .21`, `db .22`) e **LAN Gerência (`172.20.99.0/24` via `macvlan`)** (`Zabbix .10–.13`, `Prometheus/Alertmanager/Grafana/Loki/Exporters .20–.29`).
  - **Regra de ouro:** `172.30.0.0/24` (`eth0`) isolada apenas para gestão OOB; zero coleta passa por `eth0`.

---

### Tarefa 1 (`0:30 – 2:00` | Tela da Lívia — 2,0 pts) — Reconstruir a Café Planalto do zero (I, A)
> **Meta:** destruir e subir tudo com um único comando sem editar nada no meio, criar um pedido a partir da filial e provar com `traceroute` que o caminho passa pelos dois roteadores. *(Lívia executa tudo na máquina dela; Jean narra o `POST /pedidos` → `201 Created`.)*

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

### Tarefa 2 (`2:00 – 3:25` | Tela da Lívia — 2,0 pts) — Acompanhar a queda da filial no Zabbix (Z)
> **Meta:** mostrar no Zabbix (com *Problems* e *Maps* já abertos) um único problema raiz sem cascata, o mapa mudando de cor, a notificação Telegram no celular e a recuperação com `ip route` verificado. *(Lívia executa tudo; Jean acompanha em silêncio e prepara compartilhamento para `3:25`.)*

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

> *Transição (`3:25 – 3:30`): Lívia para de compartilhar; Jean compartilha a tela dele.*

---

### Tarefa 3 (`3:30 – 5:00` | Tela do Jean — 2,0 pts) — Rastrear erros 500 da loja no Grafana (P, O)
> **Meta:** enviar `POST /admin/caos` com `taxa_erro=0.2`, mostrar taxa de erros no RED, alerta disparando, logs `500` no Loki com 1 clique, desligar o caos e mostrar o alerta se resolvendo. *(Jean executa tudo na máquina dele.)*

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

### Tarefa 4 (`5:00 – 6:30` | Tela do Jean — 2,0 pts) — Parar o banco de dados e achar a causa (Z, O)
> **Meta:** mostrar `/health` retornando `200`, rodar `docker stop clab-cafeplanalto-db`, mostrar trigger do PostgreSQL no Zabbix e logs de erro de conexão no Loki, religar o banco e mostrar `/health` voltando a `200`. *(Jean executa tudo na máquina dele sem trocar de tela, abrindo a aba Zabbix `:8080` dele enquanto a Lívia narra a trigger TCP `5432`.)*

```bash
# 1. Comparação inicial (/health = 200) e parada do banco:
curl -i http://127.0.0.1:8088/health
sudo docker stop clab-cafeplanalto-db
curl -i http://127.0.0.1:8088/health   # Mostra HTTP 503

# 2. Após mostrar trigger do PostgreSQL no Zabbix (:8080) e logs no Loki, religar o banco:
sudo bash scripts/caos.sh restore t4
# (Ou: sudo docker start clab-cafeplanalto-db && printf 's\n' | sudo bash integrante_A/start-lab.sh)

# 3. Confirmar recuperação da interface eth1/rede e do /health:
sudo docker exec clab-cafeplanalto-db ip -br addr show dev eth1
curl -i http://127.0.0.1:8088/health   # Volta a HTTP 200
```
- **O que mostrar:**
  - No Zabbix (`http://127.0.0.1:8080` na máquina do Jean → *Monitoring → Problems*), dispara **`PostgreSQL: Banco de dados indisponivel (porta TCP 5432)`** no host `db`.
  - No Grafana (`02 - RED` painel de erros Loki ou *Explore*), aparecem logs JSON de falha de acesso/conexão ao PostgreSQL com `status: 503`.
  - Após `caos.sh restore t4`, a interface `eth1` (`172.20.10.22/24`) está ativa e `/health` volta a **`HTTP/1.1 200 OK`** (`{"status":"ok","database":"postgres"}`) sem reiniciar a API.

> *Transição (`6:30 – 6:35`): Jean para de compartilhar; Lívia compartilha a tela dela.*

---

### Tarefa 5 (`6:35 – 8:10` | Tela da Lívia — 2,0 pts) — Degradar a WAN e medir o impacto na filial (Z, P)
> **Meta:** aplicar `netem delay 300ms loss 5%` no `r-filial` com `ping` antes/depois, mostrar latência e perda ICMP no Zabbix e o `p95` da loja subindo no Grafana, remover a regra e mostrar a normalização. *(Lívia executa tudo na máquina dela e abre o Grafana `:3000` dela enquanto o Jean narra o gráfico `p95`.)*

```bash
# 1. Ping baseline (antes) e injeção da degradação na WAN:
sudo docker exec clab-cafeplanalto-cliente-carga ping -c 3 172.20.10.20
sudo docker exec clab-cafeplanalto-r-filial tc qdisc add dev eth1 root netem delay 300ms loss 5%
sudo docker exec clab-cafeplanalto-cliente-carga ping -c 4 172.20.10.20

# 2. Após mostrar Zabbix (ICMP) e Grafana (:3000, p95 Filial via WAN), remover a regra:
sudo docker exec clab-cafeplanalto-r-filial tc qdisc del dev eth1 root
sudo docker exec clab-cafeplanalto-cliente-carga ping -c 3 172.20.10.20
```
- **O que mostrar:**
  - `ping` salta de `< 1 ms` para **`~300 ms`** (e com eventual perda ~5%).
  - No Zabbix (*Monitoring → Latest data* em `r-filial`, filtros `ICMP`), **`WAN: ICMP response time (10.0.0.2)`** sobe para `~0.3 s` e **`WAN: ICMP loss (10.0.0.2)`** marca perda (~5%).
  - No Grafana (`http://127.0.0.1:3000` na máquina da Lívia → `02 - RED`), o painel **`Duration (Filial via WAN) — Latencia p95 da Loja nas Sondas HTTP (ms)`** (`quantile_over_time(0.95, probe_duration_seconds{job="blackbox_http"}[1m]) * 1000`) sobe para **`~900–1900 ms`** (enquanto o painel vizinho `Duration (Matriz)` da API interna continua normal — provando que o gargalo é a WAN!).
  - Após `tc qdisc del dev eth1 root`, tanto o ICMP no Zabbix quanto a sonda atual e o `p95` no Grafana normalizam.

> *Transição (`8:10 – 8:15`): Lívia para de compartilhar; Jean compartilha a tela dele.*

---

### Bônus (`8:15 – 9:45` | Tela do Jean — +2,0 pts) — Derrubar o DNS e mostrar que a loja some pelo nome (I, P)
> **Meta:** rodar `docker stop clab-cafeplanalto-dns`, provar na filial que `curl` pelo nome falha mas funciona pelo IP da loja, mostrar `probe_success` da sonda DNS caindo de `1` para `0` no Prometheus, religar o DNS e confirmar recuperação. *(Jean executa tudo na máquina dele.)*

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
