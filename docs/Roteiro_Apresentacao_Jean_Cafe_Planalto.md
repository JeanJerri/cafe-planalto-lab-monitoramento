# Café Planalto: roteiro do Jean (Vídeo até 10 min)

**Guia individual de condução e falas — Novo Barema (2 Máquinas Separadas)**

Use este roteiro em conjunto com o roteiro cronometrado principal em [`Roteiro_Apresentacao_e_Evidencias.md`](Roteiro_Apresentacao_e_Evidencias.md) e o anexo oficial [`Anexo - Atualizacao do barema.pdf`](Anexo%20-%20Atualizacao%20do%20barema.pdf).

> **Modelo de gravação em duas máquinas:** a Lívia grava/apresenta a partir da máquina dela e o Jean a partir da máquina dele (ex.: Google Meet com câmeras ligadas). Para manter **100% de causalidade real** entre falha, Zabbix, Prometheus, Grafana e Loki, cada tarefa roda ponta a ponta em uma única máquina. **Você NÃO roda `make down && make up` durante o vídeo** — deixe o ambiente da sua máquina **já ligado e aquecido antes de começar a gravar** e execute comandos **apenas em T3 (`3:30–5:00`), T4 (`5:00–6:30`) e Bônus (`8:15–9:45`)**.

| Faixa | Tela | O que o Jean faz |
| --- | --- | --- |
| **0:00 – 0:30** | **[TELA DA LÍVIA — só fala]** | Apresentar-se na abertura com a Lívia e resumir a Parte B no diagrama (sem comandos). |
| **0:30 – 2:00** | **[TELA DA LÍVIA — só fala no pedido]** | **Não roda comandos.** Enquanto Lívia executa `make down && make up`, `POST /pedidos` e `traceroute` na máquina dela, você apenas narra o fluxo do `POST /pedidos` → `201 Created`. |
| **2:00 – 3:25** | **[TELA DA LÍVIA — acompanhar]** | Acompanhar em silêncio enquanto Lívia conduz Zabbix (`r-filial`) e já deixar terminal + navegador prontos. |
| *3:25 – 3:30* | *Transição (~5s)* | Lívia para de compartilhar; **Jean compartilha a tela dele**. |
| **3:30 – 5:00** | **[TELA DO JEAN — EXECUTAR]** | Conduzir a **Tarefa 3** inteira (erros 500 via `/admin/caos`, painel RED, `TaxaDeErros5xxAlta` `Firing` e salto 1-clique no Loki). |
| **5:00 – 6:30** | **[TELA DO JEAN — EXECUTAR]** | Sem trocar de tela, conduzir a **Tarefa 4** (`/health` `200` → `docker stop clab-cafeplanalto-db` → `503`, abrir a **aba Zabbix `:8080` da sua máquina** para a Lívia narrar a trigger TCP `5432`, mostrar erros PG no Loki, `restore t4`, `eth1` e `/health` `200`). |
| *6:30 – 6:35* | *Transição (~5s)* | **Jean para de compartilhar**; Lívia compartilha a tela dela. |
| **6:35 – 8:10** | **[TELA DA LÍVIA — só fala no `p95`]** | **Não roda comandos.** Lívia aplica `netem`, mostra Zabbix ICMP e abre o **Grafana `:3000` da máquina dela** (`02 - RED`); você apenas explica o salto do `p95` Filial via WAN vs. Matriz estável. |
| *8:10 – 8:15* | *Transição (~5s)* | Lívia para de compartilhar; **Jean compartilha a tela dele**. |
| **8:15 – 9:45** | **[TELA DO JEAN — EXECUTAR]** | Conduzir o **Bônus** inteiro (`docker stop clab-cafeplanalto-dns`, falha por nome vs. sucesso por IP, `probe_success{job="blackbox_dns"}` `1 → 0`, `restore bonus`, `eth1` e volta para `1`). Encerram juntos (`9:45`). |

---

## Preparo Rápido Antes de Gravar (Máquina do Jean)

- Feche o **Docker Desktop** no Windows e confirme Docker Engine nativo Ubuntu (`Ubuntu 24.04`), `socat` e `docker-compose-plugin` instalados.
- **Antes de iniciar a gravação**, suba e aqueça o ambiente da sua máquina e confira tudo verde:
  ```bash
  sudo systemctl start docker.socket docker.service
  cd ~/Projeto_Final
  make up
  make caos-status   # Confirme todas as falhas normais e /health=200
  ```
- Deixe o terminal WSL2 posicionado em `~/Projeto_Final` (pronto para compartilhar às `3:25`) e deixe estas **5 abas já logadas e abertas em ordem**:
  1. `http://127.0.0.1:3000` — Grafana na pasta **Cafe Planalto**, dashboard **`02 - Aplicacao (Metodo RED) e Correlacao com Logs`** (refresh `5s`)
  2. `http://127.0.0.1:9090/alerts` — Prometheus Alerts
  3. `http://127.0.0.1:8080` — **Zabbix (`Monitoring → Problems`)** já logado *(usado na Tarefa 4 sem precisar trocar de compartilhamento)*
  4. `http://127.0.0.1:9090/graph?g0.expr=probe_success%7Bjob%3D%22blackbox_dns%22%7D&g0.tab=1` — Prometheus Graph pronto para o **Bônus**
  5. `http://127.0.0.1:9093` — Alertmanager

---

## Falas e Comandos por Trecho

### Abertura (`0:00 – 0:30` | Tela da Lívia — só fala)
**Fala sugerida:** *"Olá professor, eu sou o Jean e faço dupla com a Lívia. Eu fiquei responsável pela aplicação em três camadas da loja Café Planalto, gerador de carga k6 na filial e a pilha de observabilidade com Prometheus, Blackbox Exporter, Alertmanager, Loki e Grafana."*

### Tarefa 1 — Pedido a partir da Filial (`0:30 – 2:00` | Tela da Lívia — só fala)
*(Sem comandos na sua máquina: a Lívia executa `make down && make up`, o `POST /pedidos` e o `traceroute` na tela dela. Assim que ela rodar o `POST /pedidos`, narre o resultado exibido na tela dela:)*

**Fala sugerida:** *"Com o ambiente reconstruído do zero, esse pedido está saindo diretamente do contêiner cliente-carga na filial. A requisição resolve loja.cafeplanalto.lab no CoreDNS, atravessa r-filial e r-matriz e retorna HTTP 201 Created gravado no PostgreSQL."*

### Tarefa 2 — Queda da Filial no Zabbix (`2:00 – 3:25` | Tela da Lívia — acompanhar)
- Fique em silêncio acompanhando a Lívia no Zabbix e Telegram.
- **Às `3:25` (Transição):** assim que a Lívia encerrar a T2 e parar de compartilhar, compartilhe a sua tela (terminal + navegador já em `:3000`).

### Tarefa 3 — Rastrear Erros 500 no Grafana (`3:30 – 5:00` | Tela do Jean — EXECUTAR)
1. Mostre no painel **Rate** do `02 - RED` que o `cliente-carga` (`k6`) já está gerando ~10 req/s continuamente.
2. Injete 20% de erro 500:
   ```bash
   sudo docker exec clab-cafeplanalto-cliente-carga curl -sS -X POST http://loja.cafeplanalto.lab/admin/caos \
     -H "Content-Type: application/json" -d '{"latencia_ms": 0, "taxa_erro": 0.2}'
   ```
3. Mostre **Errors — Taxa de Erros 5xx (%)** subindo para ~20% e abra a aba **`http://127.0.0.1:9090/alerts`** mostrando **`TaxaDeErros5xxAlta`** entrando em **Firing** (janela `[30s]`, `for: 10s`).
4. Volte ao Grafana, clique no pico de **Errors** → **Abrir logs HTTP 500 da API no Loki (este intervalo)** para abrir os logs JSON `"status": 500` com `trace_id`.
5. Desligue o caos e mostre a taxa zerando e o alerta saindo de `Firing`:
   ```bash
   sudo docker exec clab-cafeplanalto-cliente-carga curl -sS -X POST http://loja.cafeplanalto.lab/admin/caos \
     -H "Content-Type: application/json" -d '{"latencia_ms": 0, "taxa_erro": 0.0}'
   ```
**Fala sugerida:** *"Com o cliente-carga mantendo cerca de 10 req/s, envio taxa_erro=0.2 para /admin/caos. A taxa de 5xx sobe para 20% no painel RED, dispara a regra TaxaDeErros5xxAlta e, com um clique no Data Link, abrimos no Loki os logs JSON com status 500 e trace_id. Ao zerar o caos, o alerta se resolve automaticamente."*

### Tarefa 4 — Banco Parado, Zabbix e Loki (`5:00 – 6:30` | Tela do Jean — EXECUTAR, sem trocar de tela)
1. Mostre `/health` retornando `200`, pare o banco na sua máquina e mostre `503`:
   ```bash
   curl -i http://127.0.0.1:8088/health
   sudo docker stop clab-cafeplanalto-db
   curl -i http://127.0.0.1:8088/health
   ```
2. Alterne rapidamente para a sua aba do **Zabbix (`http://127.0.0.1:8080` → *Monitoring → Problems*)** para exibir **`PostgreSQL: Banco de dados indisponivel (porta TCP 5432)`** disparada no host `db` *(deixe a Lívia explicar o simple check TCP 5432 em voz enquanto aparece na sua tela)*.
3. Volte ao **Grafana (`02 - RED` painel Loki / *Explore*)** e mostre os logs JSON de erro de conexão ao PostgreSQL (`status: 503`).
4. Religue o banco (restaurando interface/rotas/Agent2) e confirme `eth1` e `/health` voltando a `200`:
   ```bash
   sudo bash scripts/caos.sh restore t4
   sudo docker exec clab-cafeplanalto-db ip -br addr show dev eth1
   curl -i http://127.0.0.1:8088/health
   ```
**Fala sugerida:** *"Antes de parar o banco, /health retorna HTTP 200. Ao parar clab-cafeplanalto-db, a API passa a responder 503, o Zabbix detecta a porta 5432 fora do ar e os logs no Loki registram a falha de conexão com o PostgreSQL. Ao religar e restaurar a rede de dados, /health volta imediatamente a HTTP 200."*

- **Às `6:30` (Transição):** pare de compartilhar a sua tela para a Lívia assumir na Tarefa 5.

### Tarefa 5 — Impacto da Degradação da WAN no Grafana (`6:35 – 8:10` | Tela da Lívia — só fala)
*(Sem comandos na sua máquina: a Lívia aplica `netem delay 300ms loss 5%` no `r-filial` dela, mostra o ICMP no Zabbix e abre a aba do **Grafana `:3000` (`02 - RED`)** na máquina dela. Assim que ela abrir o Grafana, narre os dois painéis exibidos na tela dela:)*

**Fala sugerida:** *"No Grafana da máquina da Lívia, o p95 das sondas HTTP da filial atravessando a WAN sobe acima de 900 ms, enquanto o p95 interno da API na matriz continua estável — isolando que a lentidão está no enlace WAN. Ao remover a regra netem, a latência volta ao normal."*

- **Às `8:10` (Transição):** assim que a Lívia encerrar a T5 e parar de compartilhar, compartilhe novamente a sua tela (terminal + Prometheus Graph `:9090/graph`).

### Tarefa Bônus — Derrubar DNS (`8:15 – 9:45` | Tela do Jean — EXECUTAR)
1. Pare o CoreDNS e comprove falha por nome vs. sucesso direto por IP:
   ```bash
   sudo docker stop clab-cafeplanalto-dns
   sudo docker exec clab-cafeplanalto-cliente-carga curl -sS --max-time 5 http://loja.cafeplanalto.lab/health || true
   sudo docker exec clab-cafeplanalto-cliente-carga curl -sS --max-time 5 -H 'Host: loja.cafeplanalto.lab' http://172.20.10.20/health
   ```
2. Mostre na aba do Prometheus (`:9090/graph`) que `probe_success{job="blackbox_dns"}` caiu de `1` para `0`.
3. Religue o DNS, confirme `eth1` e o retorno da resolução por nome:
   ```bash
   sudo bash scripts/caos.sh restore bonus
   sudo docker exec clab-cafeplanalto-dns ip -br addr show dev eth1
   sudo docker exec clab-cafeplanalto-cliente-carga curl -sS --max-time 5 http://loja.cafeplanalto.lab/health
   ```
4. Mostre `probe_success{job="blackbox_dns"}` retornando a `1` no Prometheus e encerre com a Lívia (`9:45`).

**Fala sugerida:** *"Com o CoreDNS parado, a filial não resolve mais loja.cafeplanalto.lab, mas o acesso direto pelo IP 172.20.10.20 continua respondendo HTTP 200, provando que a loja e a rede estão no ar e a falha é exclusivamente de DNS. No Prometheus, probe_success da sonda DNS cai de 1 para 0 e retorna a 1 após religarmos o contêiner. Obrigado, professor!"*
