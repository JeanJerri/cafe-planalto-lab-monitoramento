# Café Planalto: roteiro do Jean (Vídeo até 10 min)

**Guia individual de condução e falas — Novo Barema**

Use este roteiro em conjunto com o roteiro cronometrado principal em [`Roteiro_Apresentacao_e_Evidencias.md`](Roteiro_Apresentacao_e_Evidencias.md) e o anexo oficial [`Anexo - Atualizacao do barema.pdf`](Anexo%20-%20Atualizacao%20do%20barema.pdf).

> **Regras da gravação:** vídeo gravado (ex.: Google Meet com tela compartilhada e câmeras ligadas), **no máximo 10 minutos**, **Lívia e Jean aparecendo em vídeo**, sem arguição e executando cada tarefa ao vivo na tela.

| Faixa | Papel do Jean no Vídeo |
| --- | --- |
| **0:00 – 0:30** | Apresentar-se na abertura junto com a Lívia e explicar brevemente a pilha da Parte B no diagrama. |
| **0:30 – 2:00** | Na **Tarefa 1**, após `make down && make up`, executar e narrar o `POST /pedidos` na filial (`201 Created`). |
| **2:00 – 3:30** | Na **Tarefa 2**, acompanhar em silêncio enquanto Lívia conduz Zabbix (queda/recuperação de `r-filial`). |
| **3:30 – 5:00** | Conduzir a **Tarefa 3** inteira (erros 500 via `/admin/caos`, painel RED, disparo/resolução de `TaxaDeErros5xxAlta` e salto 1-clique no Loki). |
| **5:00 – 6:30** | Na **Tarefa 4**, mostrar `/health` `200` -> `503` após `docker stop clab-cafeplanalto-db`, mostrar os logs de erro PG no Loki e comprovar `/health` voltando a `200` após `restore t4`. |
| **6:30 – 8:15** | Na **Tarefa 5**, mostrar no Grafana (`02 - RED`) o painel **`Duration (Filial via WAN) — Latencia p95 da Loja nas Sondas HTTP (ms)`** subindo para `~900–1900 ms` (contrastando com `Duration (Matriz)` estável) e normalizando após remover `netem`. |
| **8:15 – 9:45** | Conduzir o **Bônus** (parar `clab-cafeplanalto-dns`, provar falha por nome vs. sucesso por IP, mostrar `probe_success{job="blackbox_dns"}` caindo para `0` e voltando a `1`). |

---

## Preparo Rápido Antes de Gravar

- Feche o **Docker Desktop** no Windows e confirme `Ubuntu 24.04` no Docker nativo do WSL2.
- Confirme `socat` instalado (`sudo apt install -y socat`) para o `scripts/acesso-local.sh` liberar `:3000`, `:8088`, `:9090`, `:9093` e `:3100` automaticamente após `make up`.
- Deixe abertas em ordem:
  1. `http://127.0.0.1:3000` — Grafana na pasta **Cafe Planalto**, dashboard **`02 - Aplicacao (Metodo RED) e Correlacao com Logs`** (refresh `5s`)
  2. `http://127.0.0.1:9090/alerts` — Prometheus Alerts
  3. `http://127.0.0.1:9090/graph?g0.expr=probe_success%7Bjob%3D%22blackbox_dns%22%7D&g0.tab=1` — Prometheus Graph pronto para o Bônus
  4. `http://127.0.0.1:9093` — Alertmanager

---

## Falas e Comandos por Trecho

### Abertura (`0:00 – 0:30`)
**Fala sugerida:** *"Olá professor, eu sou o Jean e faço dupla com a Lívia. Eu fiquei responsável pela aplicação em três camadas da loja Café Planalto, gerador de carga k6 na filial e a pilha de observabilidade com Prometheus, Blackbox Exporter, Alertmanager, Loki e Grafana."*

### Tarefa 1 — Pedido a partir da Filial (`0:30 – 2:00`)
Após `make down && make up` terminar e a Lívia mostrar a reconstrução:
```bash
sudo docker exec clab-cafeplanalto-cliente-carga curl -sS -i -X POST http://loja.cafeplanalto.lab/pedidos \
  -H "Content-Type: application/json" \
  -d '{"produto_id":1,"quantidade":1,"cliente":"filial-video"}'
```
**Fala sugerida:** *"Com o ambiente reconstruído do zero, vou criar um pedido diretamente do contêiner cliente-carga na filial. A requisição resolve loja.cafeplanalto.lab no CoreDNS, atravessa r-filial e r-matriz e retorna HTTP 201 Created gravado no PostgreSQL."*

### Tarefa 3 — Rastrear Erros 500 no Grafana (`3:30 – 5:00`)
1. Mostre no painel **Rate** do `02 - RED` que o `cliente-carga` (`k6`) está gerando ~10 req/s continuamente.
2. Injete 20% de erro 500:
```bash
sudo docker exec clab-cafeplanalto-cliente-carga curl -sS -X POST http://loja.cafeplanalto.lab/admin/caos \
  -H "Content-Type: application/json" -d '{"latencia_ms": 0, "taxa_erro": 0.2}'
```
3. Mostre **Errors — Taxa de Erros 5xx (%)** subindo para ~20% e **`TaxaDeErros5xxAlta`** entrando em **Firing** em `:9090/alerts` (janela `[30s]`, `for: 10s`).
4. Clique no pico de **Errors** → **Abrir logs HTTP 500 da API no Loki (este intervalo)** para abrir os logs JSON `"status": 500` com `trace_id`.
5. Desligue o caos e mostre o alerta saindo de `Firing` e a taxa zerando:
```bash
sudo docker exec clab-cafeplanalto-cliente-carga curl -sS -X POST http://loja.cafeplanalto.lab/admin/caos \
  -H "Content-Type: application/json" -d '{"latencia_ms": 0, "taxa_erro": 0.0}'
```
**Fala sugerida:** *"Com o cliente-carga mantendo cerca de 10 req/s, envio taxa_erro=0.2 para /admin/caos. A taxa de 5xx sobe para 20% no painel RED, dispara a regra TaxaDeErros5xxAlta e, com um clique no Data Link, abrimos no Loki os logs JSON com status 500 e trace_id. Ao zerar o caos, o alerta se resolve automaticamente."*

### Tarefa 4 — Banco Parado e Causa no Loki (`5:00 – 6:30`)
1. Mostre `/health` retornando `200` antes da falha, pare o banco e mostre `503`:
```bash
curl -i http://127.0.0.1:8088/health
sudo docker stop clab-cafeplanalto-db
curl -i http://127.0.0.1:8088/health
```
2. Após a Lívia mostrar a trigger do PostgreSQL no Zabbix, mostre no Grafana/Loki os logs JSON de erro de conexão ao banco (`status: 503`).
3. Religue o banco (restaurando interface/rotas/Agent2) e confirme `eth1` e `/health` voltando a `200`:
```bash
sudo bash scripts/caos.sh restore t4
sudo docker exec clab-cafeplanalto-db ip -br addr show dev eth1
curl -i http://127.0.0.1:8088/health
```
**Fala sugerida:** *"Antes de parar o banco, /health retorna HTTP 200. Ao parar clab-cafeplanalto-db, a API passa a responder 503 e os logs no Loki registram a falha de conexão com o PostgreSQL. Ao religar e restaurar a rede de dados, /health volta imediatamente a HTTP 200."*

### Tarefa 5 — Impacto da Degradação da WAN no Grafana (`6:30 – 8:15`)
Enquanto Lívia aplica `tc qdisc add dev eth1 root netem delay 300ms loss 5%` e mostra o ICMP no Zabbix:
- Mostre no Grafana (`02 - RED`) o painel **`Duration (Filial via WAN) — Latencia p95 da Loja nas Sondas HTTP (ms)`** subindo para `~900–1900 ms`, contrastando com o painel **`Duration (Matriz)`** da API interna que permanece baixo.
- Após Lívia rodar `tc qdisc del dev eth1 root`, mostre a curva normalizando abaixo do limiar de `300 ms`.

**Fala sugerida:** *"No Grafana, o p95 das sondas HTTP da filial atravessando a WAN sobe acima de 900 ms, enquanto o p95 interno da API na matriz continua estável — isolando que a lentidão está no enlace WAN. Ao remover a regra netem, a latência volta ao normal."*

### Tarefa Bônus — Derrubar DNS (`8:15 – 9:45`)
```bash
sudo docker stop clab-cafeplanalto-dns
sudo docker exec clab-cafeplanalto-cliente-carga curl -sS --max-time 5 http://loja.cafeplanalto.lab/health || true
sudo docker exec clab-cafeplanalto-cliente-carga curl -sS --max-time 5 -H 'Host: loja.cafeplanalto.lab' http://172.20.10.20/health
```
1. Mostre no Prometheus (`:9090/graph`) que `probe_success{job="blackbox_dns"}` caiu de `1` para `0`.
2. Religue o DNS, confirme `eth1` e a recuperação:
```bash
sudo bash scripts/caos.sh restore bonus
sudo docker exec clab-cafeplanalto-dns ip -br addr show dev eth1
sudo docker exec clab-cafeplanalto-cliente-carga curl -sS --max-time 5 http://loja.cafeplanalto.lab/health
```
3. Mostre `probe_success{job="blackbox_dns"}` retornando a `1` no Prometheus.
**Fala sugerida:** *"Com o CoreDNS parado, a filial não resolve mais loja.cafeplanalto.lab, mas o acesso direto pelo IP 172.20.10.20 continua respondendo HTTP 200, provando que a loja e a rede estão no ar e a falha é exclusivamente de DNS. No Prometheus, probe_success da sonda DNS cai de 1 para 0 e retorna a 1 após religarmos o contêiner."*
