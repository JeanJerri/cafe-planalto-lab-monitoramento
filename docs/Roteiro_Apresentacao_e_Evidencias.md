# Roteiro de Apresentação, Guia de Execução e Coleta de Evidências — Café Planalto

Este guia unifica, em ordem cronológica e sem ficar alternando falas o tempo todo:
1. **Guia de execução do projeto** (subida no WSL2, validação `make verify`, coleta de recursos e preparo da banca);
2. **Roteiro cronometrado dos 20 minutos de apresentação** com blocos contínuos longos para **Integrante A (Lívia)** e **Integrante B (Jean)** — complementado pelos roteiros individuais de fala em Markdown: [`Roteiro_Apresentacao_Livia_Cafe_Planalto.md`](Roteiro_Apresentacao_Livia_Cafe_Planalto.md) (Lívia) e [`Roteiro_Apresentacao_Jean_Cafe_Planalto.md`](Roteiro_Apresentacao_Jean_Cafe_Planalto.md) (Jean);
3. **Playbook dos testes de falhas ao vivo que o professor irá conduzir** (7 falhas do catálogo + falha combinada), com **resultados esperados**, **causa raiz vs. sintoma**, protocolo de narração e **restauração segura**;
4. **Sinalização exata de prints e registros** (`📸` e `📝`) para fechar todas as pendências do relatório final em PDF (`6 a 10 páginas`).

---

## Divisão Contínua das Falas (Zero "Ping-Pong")

| Faixa de Tempo | Bloco | Responsável | O que cobre (Barema) | Regra de passagem |
| --- | --- | --- | --- | --- |
| **0:00 – 7:00** *(7 min seguidos — 40 pts)* | **Bloco A — Infraestrutura + Zabbix** | **Integrante A (Lívia)** | Topologia/IPs/Rotas (`I4`), Infra ao vivo (`I1`, `I2`, `I3`) e Zabbix completo (`Z1`–`Z8`) | Conduz sozinha do minuto 0 ao 7; passa o bastão **1 única vez** para o Jean |
| **7:00 – 14:00** *(7 min seguidos — 40 pts)* | **Bloco B — Aplicação + Observabilidade** | **Integrante B (Jean)** | Loja 3 camadas/Métricas/Logs/Carga (`A1`–`A3`), Prometheus/Blackbox/Alertmanager (`P1`–`P3`) e Grafana 4 dashboards/Loki 1-clique/SLOs (`P4`, `O1`–`O3`) | Conduz sozinho do minuto 7 ao 14 |
| **14:00 – 18:00** *(4 min)* | **Bloco C — Falhas ao Vivo (Professor)** | **Líder por camada** *(1 troca por falha)* | 2 falhas sorteadas (ou combinada) — **12 pts** | Falhas de rede (`1, 2, 3, 7`): **A** inicia e passa **1x** para **B**. Falhas de app/DB (`4, 5, 6`): **B** inicia e passa **1x** para **A**. |
| **18:00 – 20:00** *(2 min)* | **Bloco D — Arguição Individual** | **Cruzada** *(A sobre B; B sobre A)* | Fator individual **`0,5` a `1,0`** | Responder com segurança **e provar na tela/terminal** |

### Legenda das marcações neste guia
- **`✅ Resultado esperado:`** o que obrigatoriamente precisa aparecer na tela/terminal para pontuar no barema.
- **`📸 [PRINT XX — Relatório: Seção ...]`:** captura de tela para salvar e colocar (ou substituir) no relatório PDF.
- **`📝 [REGISTRO — Relatório: Tabela ...]`:** números, horários ou respostas para anotar durante o ensaio e preencher o relatório.

---

## 1. Guia de Execução do Projeto (Subida, Validação e Preparo)

### 1.1 Conferência inicial no Windows + WSL2 (15 min antes da apresentação ou no ensaio)
1. **Feche o Docker Desktop** no Windows (bandeja do relógio), para ele não sobrescrever `/var/run/docker.sock`.
2. Abra o terminal do **Ubuntu (WSL2)** com fonte legível para o projetor (`Ctrl` + `+`), confira o Docker nativo, o relógio e o `.env`:
   ```bash
   sudo systemctl start docker.socket docker.service
   docker info --format "{{.OperatingSystem}}"   # Esperado: Ubuntu 24.04 (NUNCA "Docker Desktop")
   date                                          # Conferir se data/hora batem com o Windows
   cd ~/Projeto_Final
   ```
   > *(O `entrypoint.sh` do Alertmanager já remove espaços automaticamente de Senhas de App do Gmail, e manter sem espaços no `integrante_B/.env` segue como boa prática.)*

### 1.2 Subir todo o ambiente e rodar a auditoria integrada
Execute **um comando por vez** (não cole `make stop` ou `make down` junto!):
```bash
cd ~/Projeto_Final
make up-build      # Na apresentação, se as imagens já estiverem prontas, basta: make up
make caos-status   # Garante que nenhuma das 7 falhas está ativa antes de começar
make test          # Roda a suíte pytest automatizada (API + Observabilidade)
```

- **`✅ Resultado esperado (de `make up` / `make verify`):**
  1. `OK: Todos os 23 conteineres integrados estao ativos.` (os 9 nós Containerlab `r-matriz`, `r-filial`, `dns`, `web`, `api`, `db`, `cliente-carga`, `sonda`, `host-gerencia` + 4 contêineres Zabbix + 10 contêineres Parte B, **com `cafeplanalto-clab-promtail` em `running`, sem reiniciar**).
  2. `Anti-eth0 ...: OK` em todos os serviços, `Rota default Prometheus: via 172.20.99.1 (OK)`, `Traceroute Filial -> Matriz` e `DNS Filial` validados.
  3. `OK: Todos os 10 jobs Prometheus estao UP (13 alvos).`
  4. `OK: Todas as 6 sondas Blackbox (HTTP/DNS/ICMP) retornando probe_success=1.` e `cAdvisor` retornando séries de memória para os contêineres `cafeplanalto`.
  5. `OK: ... HTTP 200` / `HTTP 302` para Loja (`:8088/health` e `:8088/metrics`), Zabbix (`:8080` com `Z1–Z8` e itens SNMP dinâmicos validados), Grafana (`:3000` com 4 dashboards), Loki (`:3100/ready` com logs `{service="api"}`) e Alertmanager (`:9093/-/ready`).
  6. No `make test`: **`22 passed`** (7 API + 15 Observabilidade).
  7. No `make caos-status`: WAN `UP`, rota `172.20.20.0/24 via 10.0.0.2` presente, qdisc `noqueue`/`pfifo_fast` (sem `netem`), `db` e `dns` em `running`, `/admin/caos` com `latencia_ms: 0` e `taxa_erro: 0.0`, `/health` retornando `200`.

> **`📸 [PRINT 01 — Relatório: Seção 2 / Seção 5]`:** Tire um print do final do `make verify` mostrando `23 conteineres ativos`, `Anti-eth0 OK`, `10 jobs Prometheus UP` e `6 sondas probe_success=1`. Isso comprova que a **Parte B integrada** foi validada no mesmo laboratório da **Parte A**.

### 1.3 Coletar consumo real de CPU e RAM (Tabela 9 do Relatório)
Com o ambiente estabilizado há pelo menos **2 minutos** e o `cliente-carga` (`k6`) gerando ~10 req/s normalmente, execute **3 vezes** (com ~30s de intervalo) e use a mediana:
```bash
date +"%H:%M:%S"
docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}"
```
- **Quais contêineres somar (fiel ao método da Seção 4.7 do relatório):**
  - **Pilha Zabbix (4 contêineres):** `cafeplanalto-postgres` + `cafeplanalto-zabbix-server` + `cafeplanalto-zabbix-web` + `cafeplanalto-telegram-proxy`.
  - **Pilha Moderna (11 contêineres de observabilidade):** `cafeplanalto-clab-prometheus` + `cafeplanalto-clab-alertmanager` + `cafeplanalto-clab-grafana` + `cafeplanalto-clab-loki` + `cafeplanalto-clab-promtail` + `cafeplanalto-clab-node-exporter` + `cafeplanalto-clab-cadvisor` + `cafeplanalto-clab-nginx-exporter` + `cafeplanalto-clab-postgres-exporter` + `cafeplanalto-clab-web-gateway` + `clab-cafeplanalto-sonda` (Blackbox na Filial).
  - *Fora da soma (ambiente monitorado em comum):* `r-matriz`, `r-filial`, `dns`, `web`, `api`, `db`, `cliente-carga` e `host-gerencia`.
- **`📝 [REGISTRO — Relatório: Tabela 9]` + `📸 [PRINT 02]`:** Anote os totais de CPU (%) e RAM (MiB) das duas pilhas (e registre que o ensaio ocorreu sob carga `k6` de ~10 req/s).

### 1.4 Preparo rápido antes de começar os 20 minutos na frente do professor
Deixe **7 abas abertas em ordem** no navegador do Windows (para não perder tempo digitando URL ao vivo):
1. **Aba 1:** Diagrama / Tabela de Endereçamento e Rotas ([`README.md`](../README.md) ou o PDF do relatório na página da Figura 1 e Tabelas 2–3)
2. **Aba 2:** `http://127.0.0.1:8080` — **Zabbix** (logado como `Admin` / `zabbix`, já com *Monitoring → Maps* ou *Hosts* fácil no menu)
3. **Aba 3:** `http://127.0.0.1:8088` — **Loja Café Planalto** (com a aba **Caos & Raio-X** visível)
4. **Aba 4:** `http://127.0.0.1:9090/targets` — **Prometheus Targets**
5. **Aba 5:** `http://127.0.0.1:9090/alerts` — **Prometheus Alerts** (e deixe `/graph` numa consulta rápida ou favorito)
6. **Aba 6:** `http://127.0.0.1:9093` — **Alertmanager**
7. **Aba 7:** `http://127.0.0.1:3000` — **Grafana** (logado `admin` / `admin`, pasta **Cafe Planalto** aberta)

Deixe também **no celular (ou na segunda janela)**: **Telegram** aberto na conversa com o bot do Zabbix e **Gmail** aberto na caixa de entrada dos alertas do Alertmanager.

---

## 2. Roteiro Cronometrado da Apresentação (0:00 a 14:00)

> **Regra de ouro de palco (50% / 50% no tempo e nos pontos):** o **Integrante A (Lívia)** conduz **7 minutos seguidos** (`40 pts`); depois o **Integrante B (Jean)** conduz **7 minutos seguidos** (`40 pts`). Só há **1 troca de fala** nessa primeira metade!

---

### BLOCO A — INTEGRANTE A (Lívia Modesto) · `0:00` a `7:00` *(7 min contínuos)*

> **Apoio silencioso durante `0:00 – 7:00` (Jean):** mantenha abertas as abas `:8088`, `:9090/targets`, `:9090/alerts`, `:9093`, `:3000` e Gmail, com o terminal pronto para o pedido da filial no minuto `7:00` — sem disputar navegação na tela.

#### Parte A1 (`0:00 – 1:30`): Arquitetura, Endereçamento e Rotas (`I4` — 2 pts)
- **Onde mostrar ("Na tela"):** **Aba 1** (Figura 1 + Tabelas 2 e 3 do Relatório / [`README.md`](../README.md)) e mencionar [`integrante_A/infra/topology.integracao.yml`](../integrante_A/infra/topology.integracao.yml). Aponte primeiro Matriz e Filial, depois as três LANs e o enlace WAN `/30`.
- **Micro-tempos e falas sugeridas:**
  1. **`0:00 – 0:20` (Objetivo):** *"Nosso projeto representa a Café Planalto, uma empresa com matriz e filial ligadas por uma WAN. O objetivo foi acompanhar a rede e a loja virtual, identificar falhas e avisar a equipe. Eu vou apresentar a infraestrutura e o Zabbix; depois, o Jean apresenta a aplicação e a observabilidade."*
  2. **`0:20 – 1:00` (Segmentação e caminho ponta a ponta):**
     - **WAN (`10.0.0.0/30`):** `r-matriz .1`, `r-filial .2`.
     - **LAN Serviços (`172.20.10.0/24`):** gateway `.1`, `dns .10` (CoreDNS), `web .20` (Nginx), `api .21` (FastAPI), `db .22` (PostgreSQL).
     - **LAN Filial (`172.20.20.0/24`):** gateway `.1`, `cliente-carga .20` (k6 contínuo), `sonda .30` (Blackbox Exporter).
     - **LAN Gerência (`172.20.99.0/24` via `macvlan`):** gateway `.1`, Zabbix (`.10–.12`), Squid `.13`, pilha Prometheus/Alertmanager/Grafana/Loki/Exporters/Gateway (`.20–.29`) e `host-gerencia .100`.
     - *Fala sugerida:* *"Na matriz, a LAN Serviços contém DNS, Web, API e banco de dados. A LAN Gerência reúne as ferramentas de monitoramento. Na filial ficam o gerador de carga e a sonda. O cliente consulta o DNS e acessa o Web atravessando os dois roteadores. O Web encaminha a requisição à API, que consulta ou grava no banco."*
  3. **`1:00 – 1:30` (Ferramentas, rotas e `eth0` vs. dados):**
     - `172.30.0.0/24` (`eth0`) existe apenas para gestão OOB do Containerlab. Todas as rotas de laboratório (`172.20.0.0/16` e `10.0.0.0/30`) usam `eth1` via gateway `.1`, e a gerência fica na `macvlan` (`sw-gerencia`, `gw_priority: 100` / `default via 172.20.99.1`).
     - Sincronismo IaC: `wait-data.sh` segura os serviços até o Containerlab subir `eth1` + rotas; `DOCKER-USER` libera comutação nas 3 bridges (`sw-servicos`, `sw-filial`, `sw-gerencia`).
     - *Fala sugerida:* *"O Docker executa os contêineres. O Containerlab cria a topologia e seus enlaces. O Compose organiza as pilhas de serviços. Usamos rotas estáticas entre as redes, e a coleta usa apenas os endereços das redes de dados, para que uma falha na WAN seja percebida."*
- **`✅ Resultado esperado:`** Documentação e endereços IPs conferem exatamente com o ambiente em execução.

#### Parte A2 (`1:30 – 3:00`): Verificação da Infraestrutura Ao Vivo (`I1`, `I2`, `I3` — 13 pts)
- **Onde mostrar:** **Terminal WSL2**. Rode estes comandos curtos em sequência (consulte a Seção 3 para alternativas `nslookup`/`wget` caso precise):
  ```bash
  # 1:30–1:55 | I1: Rotas estáticas nos dois roteadores + ip_forward
  sudo docker exec clab-cafeplanalto-r-matriz ip route
  sudo docker exec clab-cafeplanalto-r-filial ip route
  sudo docker exec clab-cafeplanalto-r-matriz sysctl net.ipv4.ip_forward

  # 1:55–2:20 | I1: Caminho real Filial -> WAN -> Matriz (sem passar por eth0!)
  sudo docker exec clab-cafeplanalto-cliente-carga traceroute -n -m 5 -w 1 -q 1 172.20.10.20

  # 2:20–3:00 | I2 e conectividade: DNS interno + catálogo pela Filial
  sudo docker exec clab-cafeplanalto-cliente-carga dig @172.20.10.10 loja.cafeplanalto.lab A +noall +answer +time=2 +tries=1
  sudo docker exec clab-cafeplanalto-cliente-carga curl -sS --connect-timeout 2 --max-time 5 http://loja.cafeplanalto.lab/produtos | head -c 260
  ```
- **Sobre o item `I3` (Ambiente reproduzível — 5 pts | Alinhamento pós-unificação):**
  - Mostre o [`Makefile`](../Makefile) / [`scripts/up-integracao.sh`](../scripts/up-integracao.sh) / [`scripts/provision-zabbix.py`](../scripts/provision-zabbix.py) e explique: *"Com um único comando (`make up`), o ambiente recria bridges, topologia, rotas estáticas, firewall `DOCKER-USER`, agentes, pilha Prometheus/Grafana e executa o provisionamento idempotente do Zabbix via API (`Z1–Z8`)."*
  - *(Nota de alinhamento para a dupla: a ressalva antiga presente no rascunho anterior sobre "só termos validado recuperação com `start-lab.sh`" já foi superada no repositório integrado — `make down` seguido de `make up` foi testado do zero em `~70s` recriando todas as configurações sem passo manual!)*
- **`✅ Resultado esperado:`**
  - `r-matriz`: contém `172.20.20.0/24 via 10.0.0.2 dev eth1`.
  - `r-filial`: contém `172.20.10.0/24 via 10.0.0.1 dev eth1` e `172.20.99.0/24 via 10.0.0.1 dev eth1`.
  - `net.ipv4.ip_forward = 1`.
  - `traceroute` mostra **3 saltos exatos:** `172.20.20.1` → `10.0.0.1` → `172.20.10.20` (zero `172.30.0.x`).
  - `dig` retorna `172.20.10.20`; `curl /produtos` retorna JSON dos produtos (HTTP 200). *(Lembrando que este GET prova conectividade/leitura; o POST de criação de pedido pela Filial é mostrado pelo Jean logo na abertura do Bloco B!)*

#### Parte A3 (`3:00 – 7:00`): Zabbix 8.0 LTS Completo (`Z1` a `Z8` — 25 pts)
- **Onde mostrar ("Na tela"):** **Aba 2 (`http://127.0.0.1:8080`)**, seguindo esta ordem exata de telas dentro do Zabbix 8.0 (sem editar/salvar regras durante a fala):
  1. **`3:00–3:25` (`Z1` e `Z2`) — *Monitoring → Hosts* (ou *Data collection → Hosts*):** Mostre `dns`, `web`, `api`, `db` com **`ZBX` verde** (Agent 2 + templates Linux, Nginx e PostgreSQL) e `r-matriz` / `r-filial` com **`SNMP` verde**.
  2. **`3:25–4:05` (`Z3`) — *Discovery* (`r-matriz`) + *Monitoring → Latest data*:**
     - **Na regra LLD:** vá em **Data collection → Hosts** → linha `r-matriz` → coluna **Discovery** → abra `Network interfaces discovery` (`2m`) → aba **Filters** mostrando `^eth[1-9][0-9]*$` (exclui `eth0`).
     - **No *Latest data* (atenção ao filtro do Zabbix 8.0!):** se você clicar direto no menu lateral **Monitoring → Latest data**, o Zabbix 8.0 abre a tela vazia pedindo filtro (*"Specify some filter condition to see the values"*). Para preencher na hora, ou clique no link **Latest data** direto na linha de `r-matriz` em **Monitoring → Hosts**, ou em **Monitoring → Latest data** preencha **Hosts = `r-matriz`, `r-filial`** e clique em **Apply**. Filtre **Name** por `Interface eth` (mostra RX/TX, erros e `Operational status` descobertos pelo LLD) e depois por `WAN:` (mostra `wan.rx[eth1]` e `wan.tx[eth1]` usados no mapa mesmo se `ifIndex` mudar). Confira o horário recente da coluna **Last check**.
  3. **`4:05–4:30` (`Z4`) — Gráficos ICMP (`r-filial`, `cliente-carga`, `sonda`):** Como o template `ICMP Ping` não cria gráficos separados na aba *Graphs*, abra **Monitoring → Latest data** → **Hosts = `r-filial`, `cliente-carga`, `sonda`** e **Name = `ICMP`** → **Apply** → clique em **Graph** à direita de `ICMP response time` (`< 1 ms`) e `ICMP loss` (`0%`). Explique que ICMP complementa SNMP (uma interface pode estar UP e faltar rota).
  4. **`4:30–5:00` (`Z5`) — *Web scenarios* (`Loja Cafe Planalto` no host `web`):** Configuração em **Data collection → Hosts → `web` → Web → `Loja Cafe Planalto` → aba Steps** (`GET /produtos` `200` + `POST /pedidos` `201`); resultado ao vivo em **Monitoring → Hosts → `web` → Web → `Loja Cafe Planalto`**.
     - *Salvaguardas técnicas:* o cenário Web parte da LAN Gerência (`172.20.99.10`), por isso seus pedidos sintéticos aparecem nas métricas de negócio; e `Last failed step` indica o **número do passo que falhou** (`0` = OK), não uma contagem de erros.
  5. **`5:00–5:40` (`Z6`) — *Triggers* e *Dependencies*:** Trigger principal em **Data collection → Hosts → `r-filial` → Triggers → `WAN: Enlace ou comunicacao com a Filial indisponivel`**; depois abra **Data collection → Hosts → `cliente-carga` (ou `sonda`) → Triggers → `ICMP Ping: Unavailable by ICMP ping` → aba Dependencies** para provar o bloqueio de alertas em cascata. *(Foque na trigger customizada principal, sem prometer disparo da trigger genérica `Link down` caso `{$IFCONTROL}` de `eth1` esteja em `0`.)*
  6. **`5:40–6:15` (`Z7`) — *Monitoring → Maps* (`Cafe Planalto - Topologia de Rede`):** Aponte matriz, filial, 3 LANs, WAN com tráfego real RX/TX, perda e latência (sem entrar em edição).
  7. **`6:15–6:45` (`Z8`) — *Dashboards → All dashboards* (`Cafe Planalto - Infraestrutura`) + *Alerts / Action log* + Telegram:** Mostre as páginas `Visao Operacional` e `Topologia de Rede`, deixe acessíveis **Alerts → Actions → Trigger actions**, **Reports → Action log** (envio via Squid `172.20.99.13:3128`) e o **Telegram** pronto para a notificação ao vivo na etapa de falhas. *(Tudo sobe provisionado como código via [`scripts/provision-zabbix.py`](../scripts/provision-zabbix.py).)*
- **`✅ Resultado esperado:`** Todos os agentes `ZBX`/`SNMP` verdes, zero problemas ativos, cenário web `OK`, gráficos preenchidos e dependências/mapa ativos.

- **Frase única de transição (`6:45 – 7:00`):**
  > *"Até aqui mostramos a conectividade e o monitoramento da infraestrutura e do Zabbix. Agora o Jean vai apresentar a aplicação em três camadas, as métricas, os logs e como Prometheus, Grafana e Loki ajudam a investigar o comportamento da loja."*

---

### BLOCO B — INTEGRANTE B (Jean Jerri) · `7:00` a `14:00` *(7 min contínuos)*

> **Apoio silencioso durante `7:00 – 14:00` (Lívia):** mantenha o Zabbix (*Problems* e *Maps*) e o Telegram acessíveis para a etapa de falhas (`14:00`), sem disputar a condução na tela.

#### Parte B1 (`7:00 – 8:30`): Aplicação 3 Camadas, Instrumentação e Carga Contínua (`A1`, `A2`, `A3` — 10 pts)
- **Onde mostrar ("Na tela"):** **Aba 3 (`http://127.0.0.1:8088`)** + **Terminal WSL2**.
- **Micro-tempos e ações ao vivo:**
  1. **`7:00 – 7:35` (`A1` — Loja na UI e pedido originado na Filial):**
     - Na **Aba 3 (`:8088`)**: mostre o badge **`Saúde: ok (postgres)`**, aponte rapidamente a aba **Caos & Raio-X** (`/admin/caos`) e clique em **"Comprar 1 unidade"** em um café para criar um pedido ao vivo pela interface (`#ID`).
     - No **Terminal WSL2**, execute um **`POST /pedidos` diretamente de dentro de `clab-cafeplanalto-cliente-carga` (`172.20.20.20`)** para provar que a criação de pedido atravessa `r-filial → WAN → r-matriz → web → api → db` (não apenas via gateway local):
       ```bash
       sudo docker exec clab-cafeplanalto-cliente-carga curl -sS -i -X POST http://loja.cafeplanalto.lab/pedidos -H "Content-Type: application/json" -d '{"produto_id":1,"quantidade":1,"cliente":"Filial Ao Vivo"}'
       ```
     - *Fala sugerida:* *"A loja roda em três camadas: Nginx na borda, FastAPI na regra de negócio e PostgreSQL na persistência. Este comando parte diretamente do cliente na filial, resolve o DNS interno, atravessa os dois roteadores e grava o pedido no banco com retorno HTTP 201."*
  2. **`7:35 – 8:10` (`A2` — Métricas `/metrics` e logs JSON):**
     ```bash
     # Métricas Prometheus obrigatórias (sem ID de pedido ou trace_id nos labels!)
     curl -s http://127.0.0.1:8088/metrics | grep -E "^(http_requests_total|http_request_duration_seconds_bucket|pedidos_|db_pool)" | head -n 14

     # Logs JSON estruturados com trace_id, rota, status e duracao_ms
     sudo docker logs --tail 3 clab-cafeplanalto-api
     ```
     - *Fala sugerida:* *"Nos `/metrics`, mantemos apenas labels de baixa cardinalidade como método, rota e status, evitando explosão de séries em memória. Detalhes únicos por requisição, como o `trace_id`, vão para os logs JSON estruturados coletados pelo Promtail."*
  3. **`8:10 – 8:30` (`A3` — Carga contínua da Filial):** destaque nos próprios contadores ou no terminal que o contêiner `cliente-carga` (`k6`, `172.20.20.20`) gera tráfego constante (~10 req/s) simulando catálogo e compras da filial.
- **`✅ Resultado esperado:`**
  - UI exibe pedido `#ID` e comando na filial retorna `HTTP/1.1 201 Created`;
  - `/metrics` exibe `http_requests_total`, `http_request_duration_seconds_bucket`, `pedidos_criados_total`, `pedidos_valor_reais_total` e `db_pool_conexoes_em_uso`;
  - `docker logs` exibe linhas JSON com `timestamp`, `nivel`, `rota`, `status`, `duracao_ms` e `trace_id`.
- **`📸 [PRINT 03 — Relatório: Seção 4.2]` (opcional):** Captura curta do `/metrics` + log JSON + página da Loja para documentar a instrumentação da Parte B.

#### Parte B2 (`8:30 – 10:30`): Prometheus, Exporters na `macvlan`, Blackbox e Alertmanager (`P1`, `P2`, `P3` — 14 pts)
- **Onde mostrar ("Na tela"):** **Aba 4 (`:9090/targets`)**, `/graph`, **Aba 5 (`:9090/alerts`)** e **Aba 6 (`:9093`)**.
- **Micro-tempos e falas:**
  1. **`8:30 – 9:10` (`P1` — `:9090/targets`):** Mostre **"todos os 10 jobs / 13 alvos esperados `UP`"** (*não diga número de contêineres Compose como se fosse número de targets*): `api`, `nginx_exporter`, `postgres_exporter`, `node_exporter`, `cadvisor`, `prometheus`, `blackbox_exporter`, `blackbox_http`, `blackbox_dns`, `blackbox_icmp`.
     - *Destaque de arquitetura:* todos os alvos usam exclusivamente `172.20.x.x` / `10.0.0.x` (zero `172.30.0.x`), e `nginx-exporter` (`.28`) + `postgres-exporter` (`.29`) rodam na `macvlan` atravessando o `r-matriz` para que `pg_up == 0` continue reportado se o banco parar!
     - **`📸 [PRINT 04 — Relatório: Seção 4.2]`:** Print dos **10/10 jobs `UP`** em `:9090/targets`.
  2. **`9:10 – 9:45` (`P2` — `:9090/graph`):** Consulte `probe_success` — mostre as **6 séries = `1`** vindas do Blackbox Exporter (`172.20.20.30`) na Filial: HTTP (`/produtos`, `/health`), DNS (`172.20.10.10:53`) e ICMP (`10.0.0.1`, `10.0.0.2`, `172.20.10.20`).
     - *Distinção obrigatória:* `up` mede se o Prometheus conseguiu coletar o Exporter; `probe_success` indica o resultado do teste sintético fim a fim a partir da Filial quando existe amostra válida.
  3. **`9:45 – 10:30` (`P3` — `:9090/alerts` e `:9093`):** Mostre as **10 regras versionadas em [`alerts.yml`](../integrante_B/observability/prometheus/rules/alerts.yml)** (todas com `for:` e `severity`/`tipo`), e no **Alertmanager (`:9093`)** explique o agrupamento (`group_by: [alertname, servico, severity]`), as **2 regras de inibição** (crítico inibe warning do mesmo serviço; `EnlaceWANOuSondaIndisponivel` inibe sintomas Blackbox), `send_resolved: true` e `dns: [8.8.8.8, 1.1.1.1]` para envio SMTP ao Gmail mesmo se o CoreDNS cair.
  - *Fala sugerida:* *"No Prometheus todos os dez jobs estão UP usando apenas endereços das redes de dados. O Blackbox na filial valida HTTP, DNS e ICMP de ponta a ponta. Quando um alerta passa da janela `for`, o Alertmanager agrupa, aplica regras de inibição para suprimir sintomas e envia e-mail SMTP com aviso de recuperação."*

#### Parte B3 (`10:30 – 14:00`): Grafana Provisionado, Loki, Correlação 1-Clique e SLOs (`P4`, `O1`, `O2`, `O3` — 16 pts)
- **Onde mostrar ("Na tela"):** **Aba 7 (`http://127.0.0.1:3000`)**, abrindo os 4 dashboards JSON provisionados da pasta **Cafe Planalto**:
  1. **`10:30 – 11:10` — `01 - Infraestrutura (Metodo USE) e Sondas` (`P4`):** CPU, memória e *load average* (`node_exporter`), CPU/RAM por contêiner (`cAdvisor`), conexões Nginx/PostgreSQL, rede e latência das sondas Blackbox.
  2. **`11:10 – 12:15` — `02 - Aplicacao (Metodo RED) e Correlacao com Logs` (`P4`, `O1`, `O2`):**
     - Mostre **Taxa (~10 req/s → comprova `A3`)**, **Erros 5xx** e **Duração `p95` (`histogram_quantile(0.95, ...)`)** — explicando por que `p95` protege contra *outliers* que a média esconde.
     - Mostre embaixo o **painel de logs do Loki** (`O1`: Promtail lendo `docker.sock` em JSON).
     - Clique ao vivo no **Data Link (`"Abrir logs de erro da API no Loki (este intervalo)"`)** no painel **"Errors — Taxa de Erros 5xx (%)"** (`O2`), caindo no *Explore* do datasource `loki` com `${__from}`..`${__to}` e `{service="api"} | json | status >= 500`.
     - **`📸 [PRINT 05 — Relatório: Seção 4.2 / 4.3]`:** Dashboard `02 - RED` + salto 1-clique abrindo logs no Loki.
  3. **`12:15 – 12:55` — `03 - Negocio (Pedidos e Faturamento)` (`P4`):** Pedidos/min (`rate(pedidos_criados_total[1m]) * 60`), faturamento/min (`R$/min`), totais acumulados, ticket médio e mix (`GET /produtos` vs. `POST /pedidos`).
  4. **`12:55 – 13:45` — `04 - SLOs e Orcamento de Erro (Error Budget)` (`O3`):**
     - **SLO 1 — Disponibilidade HTTP:** meta **`99,5%`** (orçamento **`0,5%`**, sem `5xx` em `/produtos` e `/pedidos`).
     - **SLO 2 — Latência API:** meta **`>= 95%` abaixo de `300 ms`** (`le="0.3"`, orçamento **`5%`**).
     - Mostre o seletor `slo_window` (`15m`, `1h`, `6h`, `24h`) e o orçamento restante em ~100% no estado saudável.
     - **`📸 [PRINT 06 — Relatório: Seção 3.4 / 4.3]`:** Dashboard `04 - SLOs & Orçamento de Erro` (saudável e depois sob falha!).
  5. **`13:45 – 14:00` — Fechamento do bloco:**
     - *Fala sugerida:* *"Com os dashboards do Grafana, os logs no Loki correlacionados em um clique e o acompanhamento de SLOs e orçamento de erro, fechamos a observabilidade da aplicação. Agora estamos prontos para os testes de falhas ao vivo."*
- **`✅ Resultado esperado:`** Todos os 4 dashboards carregados de arquivo JSON (sem "No data"), Loki retornando logs JSON em tempo real e cálculo ao vivo dos 2 SLOs e Error Budgets.

---

## 3. Testes de Falhas Ao Vivo Conduzidos pelo Professor (`14:00` a `18:00` — 12 pts)

### Regras do jogo e protocolo sem ping-pong
- O professor sorteia **2 falhas** do catálogo de 7 (ou combina 2 ao mesmo tempo, ex.: `2 + 4`), valendo **6 pontos cada**:
  - **3 pts:** Detectou nas **duas ferramentas** (Zabbix + Prometheus/Grafana/Loki);
  - **2 pts:** Localizou corretamente a **causa raiz** (separando causa de sintoma);
  - **1 pt:** Mostrou a **recuperação** automática após restaurar.
- **Quem fala primeiro (1 única passagem de bastão por falha):**
  - **Se cair Falha `1`, `2`, `3` ou `7` (Rede/Infra/DNS):** **Integrante A (Lívia)** lidera no Zabbix + terminal de rede → passa **1 vez** para **Integrante B (Jean)** mostrar Prometheus/Grafana/Alertmanager + recuperação.
  - **Se cair Falha `4`, `5` ou `6` (Banco/API):** **Integrante B (Jean)** lidera no Prometheus/Grafana RED/Loki/SLOs/Alertmanager → passa **1 vez** para **Integrante A (Lívia)** mostrar Cenário Web/Agent 2/ICMP normal no Zabbix.

> **Atenção na recuperação:** Para restaurar rápido sem esquecer rotas ou agentes, prefira `sudo bash scripts/caos.sh restore <N>` (ou `make caos-restore`). Se o professor reverter diretamente com `docker start`, lembre que `db` e `dns` perdem a interface `eth1` Containerlab e o `zabbix_agent2`, exigindo `restore 4` / `restore 7` (ou `start-lab.sh`). E na Falha 1, subir `eth1` do `r-filial` apaga as rotas estáticas que dependem dela se você não executar `ip route replace` (que o `restore 1` já faz!).

### Como narrar sem antecipar a conclusão, confirmar recuperação e usar comandos de apoio
- **Frase-modelo ao notar o sintoma (sem "chutar" antes de cruzar os sinais):**
  > *"As ferramentas já estão acusando o sintoma. Vou conferir o horário da última coleta e cruzar o estado da rede e dos serviços no Zabbix com a sonda da filial, métricas RED e logs no Grafana/Loki antes de fechar a causa raiz."*
- **Cuidados conceituais durante o diagnóstico e recuperação:**
  1. **Nunca prometa tempo fixo de disparo ou recuperação** (ex.: dizer que "sempre volta em 32s") — intervalos de scrape/ping, cláusulas `for:` e janelas `rate(...)` determinam a transição; descreva somente o que estiver visível agora.
  2. **Atualizar o navegador (F5) não força coleta nova** — confirme sempre **três pontos**: (a) restauração aplicada, (b) comunicação/requisição voltando a funcionar e (c) **nova coleta** marcando evento resolvido + `[RESOLVED]` no Telegram/Gmail.
  3. **Sinais probabilísticos e de cache:** na Falha 3 (`loss 5%`) e na Falha 6 (`taxa_erro=0.2`), janelas curtas oscilam em torno da taxa configurada; na Falha 7 (`dns stop`), caches ou conexões já abertas podem atrasar o erro em alguns clientes.
- **Comandos cirúrgicos de apoio (use apenas para confirmar uma hipótese após olhar Zabbix/Grafana) e alternativas:**
  ```bash
  # Diagnóstico pontual (não corrigem a falha — só confirmam causa raiz no terminal):
  sudo docker exec clab-cafeplanalto-r-filial ip -br link show dev eth1
  sudo docker exec clab-cafeplanalto-r-matriz ip route get 172.20.20.20
  sudo docker exec clab-cafeplanalto-r-filial tc qdisc show dev eth1
  sudo docker inspect clab-cafeplanalto-db clab-cafeplanalto-dns --format '{{.Name}} | {{.State.Status}}'
  sudo docker logs --since 2m --tail 20 clab-cafeplanalto-api

  # Alternativas caso dig ou curl precisem de substituto rápido na filial:
  sudo docker exec clab-cafeplanalto-cliente-carga nslookup loja.cafeplanalto.lab 172.20.10.10
  sudo docker exec clab-cafeplanalto-cliente-carga wget -S -O - -T 5 http://loja.cafeplanalto.lab/produtos
  ```

---

### Falha 1 — Queda do Enlace WAN *(Líder: A → Complementa: B)*
- **Como o professor injeta:** `docker exec clab-cafeplanalto-r-filial ip link set eth1 down`
- **Atalho de ensaio em casa:** `sudo bash scripts/caos.sh inject 1`
- **✅ Resultado esperado no Zabbix (Lívia):**
  - Interface `eth1` cai para **`DOWN`** via SNMP no `r-filial`; ICMP ping para `r-filial` acusa **100% de perda** (~30–35s).
  - **Dependência de trigger (`Z6`) funciona:** gera apenas **1 problema raiz** (`r-filial` / WAN indisponível), **sem cascata** de alertas para `cliente-carga` e `sonda`.
  - No **Mapa (`Z7`)**, a ligação da WAN fica **vermelha** (`Perda: 100%`).
  - Chega alerta no **Telegram** via Squid (e novo aviso quando recuperar).
- **✅ Resultado esperado no Prometheus / Grafana / Alertmanager (Jean):**
  - `up{job="blackbox_exporter"}` vai para **`0`** em até 15s e dispara **`EnlaceWANOuSondaIndisponivel`** (após `for: 15s`, total ~30–40s).
  - Sintomas (`LojaIndisponivelHTTP`, `DNSInternoFalhando`, `FalhaICMPDestino`) entram em `pending`/`firing`, mas o **Alertmanager** aplica `inhibit_rules` e **envia o e-mail focado no alerta raiz** (`EnlaceWANOuSondaIndisponivel`).
  - No Grafana `02 - RED`, a taxa de requisições vinda da Filial cai para ~0 req/s (e a loja continua acessível localmente pela Matriz via `:8088` se testar `web-gateway` → `r-matriz` → `web`).
- **🎯 Fala obrigatória (Causa vs. Sintoma):** *"A causa raiz é a queda física/virtual da interface `eth1` na WAN do `r-filial`. A perda da sonda Blackbox, a queda do tráfego do `cliente-carga` e a falha HTTP da Filial são apenas sintomas — e o fato de tudo cair prova que nenhum tráfego vaza pela `eth0` (`172.30.0.0/24`)."*
- **🔧 Recuperação:** `sudo bash scripts/caos.sh restore 1` *(sobe `eth1`, reconfigura `10.0.0.2/30` e restaura as rotas `172.20.10.0/24` e `172.20.99.0/24`)* → esperar ~35s e mostrar alerta sumindo + `[RESOLVED]` no Telegram/Gmail.
- **`📝 [REGISTRO — Relatório: Tabela 6 / Seção 3.3 / Tabela 8]` + `📸 [PRINT 07]`:** Anotar o **tempo exato** de detecção na Parte B e **printar o Alertmanager (`:9093`) com o alerta/inibição + e-mail recebido no Gmail**. *(Fecha a pendência de evidência SMTP da Seção 3.3 e Tabela 8!)*

---

### Falha 2 — Rota Estática Removida *(Líder: A → Complementa: B)*
- **Como o professor injeta:** `docker exec clab-cafeplanalto-r-matriz ip route del 172.20.20.0/24`
- **Atalho de ensaio em casa:** `sudo bash scripts/caos.sh inject 2`
- **✅ Resultado esperado no Zabbix (Lívia):**
  - **Grande diferencial no SNMP:** todas as interfaces de `r-matriz` e `r-filial` (`eth1`, `eth2`, `eth3`) **continuam `UP`**!
  - Porém, ICMP para a LAN Filial (`172.20.20.20` e `172.20.20.30`) falha com 100% de perda, e no terminal `sudo docker exec clab-cafeplanalto-r-matriz ip route` mostra a ausência de `172.20.20.0/24`.
- **✅ Resultado esperado no Prometheus / Grafana / Alertmanager (Jean):**
  - `up{job="blackbox_exporter"}` vai para **`0`** (`EnlaceWANOuSondaIndisponivel`), porque o pacote de resposta/sonda não consegue voltar do `r-matriz` para `172.20.20.30`.
  - No Grafana `02 - RED`, a taxa de requisições vinda da Filial zera, enquanto a loja dentro da Matriz (`:8088`) segue 100% normal.
- **🎯 Fala obrigatória (Causa vs. Sintoma):** *"Diferente da Falha 1, o SNMP prova que a interface `eth1` está `UP` nos dois roteadores; logo, não houve queda de enlace. A causa raiz está na tabela de roteamento do `r-matriz`, que perdeu a rota de retorno `172.20.20.0/24 via 10.0.0.2`."*
- **🔧 Recuperação:** `sudo bash scripts/caos.sh restore 2` (equivalente a `ip route replace 172.20.20.0/24 via 10.0.0.2 dev eth1` no `r-matriz`).
- **`📝 [REGISTRO — Relatório: Tabela 6, linha 2]`:** Anotar horários e tempos reais de detecção no Zabbix e no Prometheus *(atualmente marcado como "Não comprovado" no PDF)*.

---

### Falha 3 — Latência e Perda na WAN (`tc netem`) *(Líder: A → Complementa: B)*
- **Como o professor injeta:** `docker exec clab-cafeplanalto-r-filial tc qdisc add dev eth1 root netem delay 300ms loss 5%`
- **Atalho de ensaio em casa:** `sudo bash scripts/caos.sh inject 3`
- **✅ Resultado esperado no Zabbix (Lívia):**
  - Gráficos ICMP de `r-filial` / Filial (`icmppingsec`) sobem de `< 1 ms` para **`~300 ms`** (ou ~600 ms ida e volta se medido em ambos os sentidos) e `icmppingloss` sobe para **`~5%`**.
  - Cenário Web (`Z5`) continua `OK` porém opcionalmente mais lento/com retries se a janela coincidir.
- **✅ Resultado esperado no Prometheus / Grafana / Loki (Jean):**
  - `probe_duration_seconds{job="blackbox_http"}` ultrapassa `0.3s`, disparando **`LatenciaAltaSondaHTTP`** (`for: 30s` + scrape ~15s = ~45s).
  - **Prova matadora na API/Loki:** nos logs JSON do Loki (`{service="api"} | json`) e na métrica interna `http_request_duration_seconds` da API, **`duracao_ms` continua baixo (< 20 ms)**! Isso prova que a lentidão está na **WAN** e **não** no código Python nem no PostgreSQL!
- **🎯 Fala obrigatória (Causa vs. Sintoma):** *"A causa raiz é degradação na WAN (`netem` em `r-filial:eth1`: 300 ms de atraso e 5% de perda). O cliente na Filial e a sonda Blackbox sofrem lentidão (> 300 ms), mas o tempo de processamento interno da API na Matriz segue normal."*
- **🔧 Recuperação:** `sudo bash scripts/caos.sh restore 3` (remove a `qdisc netem` da `eth1` do `r-filial`).
- **`📝 [REGISTRO — Relatório: Tabela 6, linha 3]`:** Anotar o tempo de detecção no Zabbix (`icmppingsec`) e no Prometheus (`LatenciaAltaSondaHTTP`), confirmando que `duracao_ms` na API permaneceu baixo.

---

### Falha 4 — Banco de Dados Parado *(Líder: B → Complementa: A)*
- **Como o professor injeta:** `docker stop clab-cafeplanalto-db`
- **Atalho de ensaio em casa:** `sudo bash scripts/caos.sh inject 4`
- **✅ Resultado esperado no Prometheus / Grafana / Loki (Jean):**
  - Graças ao `postgres-exporter` na `macvlan` (`172.20.99.29`), **`pg_up` cai para `0`** e dispara **`BancoPostgreSQLFora`** (`for: 15s`, ~20–35s) e **`LojaIndisponivelHTTP`** (porque `blackbox_http` consulta `/health`, que devolve **HTTP `503`**!).
  - **`TaxaDeErros5xxAlta`** dispara porque `/pedidos` e `/health` retornam `503`.
  - No dashboard **`02 - RED`**, a curva de erros 5xx explode; ao usar a **Correlação 1-clique** para o Loki (`O2`), aparecem os logs JSON da `api` com `"status": 503` / erro de conexão PostgreSQL!
  - O *Error Budget* de disponibilidade começa a cair no dashboard **`04 - SLOs`**.
- **✅ Resultado esperado no Zabbix (Lívia):**
  - Host `db` fica indisponível (`ZBX` / ICMP falha), trigger do PostgreSQL/DB dispara, e o cenário web **`Loja Cafe Planalto`** falha no passo 2 (`POST /pedidos`) ou na resposta `503`. Ping ICMP dos roteadores e da Filial segue **100% normal**.
- **🎯 Fala obrigatória (Causa vs. Sintoma):** *"A causa raiz é a parada do PostgreSQL (`pg_up == 0`). Os erros HTTP `503` na API, a falha de `/health` e a perda de pedidos são sintomas diretos da perda de conectividade com o banco; toda a rede e a WAN estão saudáveis."*
- **🔧 Recuperação:** **Obrigatório usar `sudo bash scripts/caos.sh restore 4`** (ou `start-lab.sh`), pois `docker start clab-cafeplanalto-db` sozinho volta sem `eth1` do Containerlab nem `zabbix_agent2`!
- **`📝 [REGISTRO — Relatório: Tabela 6, linha 4]` + `📸 [PRINT 08]`:** Anotar tempos reais nas duas ferramentas e tirar **print do salto 1-clique RED → logs de falha PostgreSQL no Loki**.

---

### Falha 5 — API Lenta (`latencia_ms=800`) *(Líder: B → Complementa: A)*
- **Como o professor injeta:** `POST /admin/caos` com `{"latencia_ms": 800, "taxa_erro": 0.0}` (via `curl` ou aba **Caos & Raio-X** em `:8088`)
- **Atalho de ensaio em casa:** `sudo bash scripts/caos.sh inject 5`
- **✅ Resultado esperado no Prometheus / Grafana / Loki (Jean):**
  - No **`02 - RED`**, `p95` da API dispara para **`> 0.8s`** (`> 300 ms`), disparando **`LatenciaP95AcimaDoSLO`** (`for: 30s`) e **`LatenciaAltaSondaHTTP`**.
  - No **`04 - SLOs`**, o SLI de latência (`<= 300ms`) cai e o **Orçamento de Erro de Latência** despenca ao vivo (enquanto disponibilidade segue ~100% e `pg_up == 1`).
  - Nos logs JSON do Loki (`{service="api"} | json`), o campo **`duracao_ms` passa de `800` ms** dentro da própria aplicação! (Diferente da Falha 3, onde `duracao_ms` ficava baixo!).
  - **`/health` continua `200 OK`!**
- **✅ Resultado esperado no Zabbix (Lívia):**
  - O cenário web **`Loja Cafe Planalto`** acusa tempo de resposta alto (`> 800 ms`), enquanto **ICMP na WAN e SNMP nas interfaces continuam normais (`< 1 ms`, 0% perda)** e todos os agentes `ZBX` seguem verdes.
- **🎯 Fala obrigatória (Causa vs. Sintoma):** *"A causa raiz está dentro da aplicação (`api`, com atraso artificial de 800 ms visível em `duracao_ms` nos logs do Loki). Rede WAN, DNS e PostgreSQL estão íntegros — inclusive `/health` retorna `200 OK`."*
- **🔧 Recuperação:** `sudo bash scripts/caos.sh restore 5` (ou botão **Normalizar** na aba Caos & Raio-X em `:8088`).
- **`📝 [REGISTRO — Relatório: Tabela 6, linha 5]`:** Anotar detecção no cenário Web Zabbix + `LatenciaP95AcimaDoSLO` + queda do orçamento de latência no Grafana *(atualmente marcado como "não comprovado" no PDF)*.

---

### Falha 6 — Erros 500 na API (`taxa_erro=0.2`) *(Líder: B → Complementa: A)*
- **Como o professor injeta:** `POST /admin/caos` com `{"latencia_ms": 0, "taxa_erro": 0.2}`
- **Atalho de ensaio em casa:** `sudo bash scripts/caos.sh inject 6`
- **✅ Resultado esperado no Prometheus / Grafana / Loki (Jean):**
  - **`TaxaDeErros5xxAlta`** (`> 5%` por `20s`, disparando ~35s) entra em **`FIRING`** e dispara e-mail no Alertmanager (`severity="critical"`).
  - No **`02 - RED`**, o gráfico de erros `5xx` sobe para ~20% das requisições; **clique no Data Link (`O2`)** para cair direto no Explore do Loki mostrando `status >= 500` com `trace_id` de cada falha!
  - No **`04 - SLOs`**, a Disponibilidade HTTP cai para ~80% (muito abaixo da meta `99,5%`) e o **Orçamento de Erro de Disponibilidade zera (`0%`)**.
  - `pg_up` continua **`1`** e `/health` continua **`200 OK`**.
- **✅ Resultado esperado no Zabbix (Lívia):**
  - O cenário web **`Loja Cafe Planalto`** passa a falhar de forma **intermitente** (quando uma das requisições do passo 1 ou 2 recebe HTTP `500`), enquanto PostgreSQL, SNMP e ICMP seguem normais.
- **🎯 Fala obrigatória (Causa vs. Sintoma):** *"A causa raiz são exceções internas HTTP `500` na API (`20%` das requisições), com o PostgreSQL (`pg_up == 1`) e a rede funcionando perfeitamente. O orçamento de erro de disponibilidade do SLO é consumido em segundos."*
- **🔧 Recuperação:** `sudo bash scripts/caos.sh restore 6` → aguardar ~60s e mostrar o retorno para `OK` + chegada da notificação `[RESOLVED]`.
- **`📝 [REGISTRO — Relatório: Tabela 6, linha 6]` + `📸 [PRINT 09]` + `📸 [PRINT 10]`:** Printar **`02 - RED` + Loki 1-clique (`status: 500`)** e **`04 - SLOs` com o Error Budget consumido** *(melhores prints possíveis para Seções 3.4, 4.2 e 4.3 do PDF!)*.

---

### Falha 7 — DNS Interno Fora *(Líder: A → Complementa: B)*
- **Como o professor injeta:** `docker stop clab-cafeplanalto-dns`
- **Atalho de ensaio em casa:** `sudo bash scripts/caos.sh inject 7`
- **✅ Resultado esperado no Zabbix (Lívia):**
  - Host `dns` cai (`ZBX`/ICMP), item `net.dns` falha para `loja.cafeplanalto.lab`, e o cenário web **`Loja Cafe Planalto`** falha por erro de resolução de nome.
- **✅ Resultado esperado no Prometheus / Grafana / Alertmanager (Jean):**
  - `probe_success{job="blackbox_dns"}` cai para **`0`** → dispara **`DNSInternoFalhando`** (`for: 15s`).
  - `blackbox_http` também falha (`LojaIndisponivelHTTP`), porque as sondas usam `http://loja.cafeplanalto.lab/...`.
  - **Prova de ouro no terminal / targets:** o acesso **por IP direto** (`http://172.20.10.20/health`, `nginx_exporter`, `api` e `:8088`) **continua `UP` e `200 OK`**! E o **Alertmanager ainda consegue enviar e-mail para o Gmail** porque usa `dns: [8.8.8.8, 1.1.1.1]`!
- **🎯 Fala obrigatória (Causa vs. Sintoma):** *"A causa raiz é a queda do CoreDNS (`172.20.10.10:53`). Os serviços da loja (`web`, `api`, `db`) e a rede estão no ar — tanto que respondem por IP —, mas os clientes na Filial não conseguem traduzir `loja.cafeplanalto.lab`."*
- **🔧 Recuperação:** **Usar `sudo bash scripts/caos.sh restore 7`** (religa `clab-cafeplanalto-dns`, restaura `eth1`/rotas Containerlab e sobe `zabbix_agent2`).
- **`📝 [REGISTRO — Relatório: Tabela 6, linha 7]`:** Confirmar parada integral do contêiner (`docker stop clab-cafeplanalto-dns`), diferentemente do teste antigo com `SIGSTOP`.

---

### Cenário Extra — Falha Combinada (Ex.: Falha 2 + Falha 4 simultâneas)
Se o professor aplicar duas falhas juntas (conforme pág. 14 do enunciado):
1. **Integrante A (Lívia) fecha a camada de rede (de baixo para cima / ponta a ponta):** olha SNMP em `r-matriz`/`r-filial` (`eth1` está **`UP`**) + ICMP Filial falhando → prova em `r-matriz ip route` que falta `172.20.20.0/24` → **Causa Raiz 1 = Falha 2 (rota removida)**.
2. **Integrante B (Jean) testa a Matriz isoladamente:** acessa `http://127.0.0.1:8088/health` (ou olha `pg_up` / `02 - RED` + Loki no Grafana) → vê `pg_up == 0`, `503 Service Unavailable` e logs de erro de conexão PostgreSQL → **Causa Raiz 2 = Falha 4 (banco parado)**.
- *Nota de pontuação:* separar duas causas raiz simultâneas usando apenas as ferramentas implantadas garante nota máxima nos critérios de diagnóstico!

---

### 3.1 Plano B de Tempo (`3 + 3 + 4 + 4 min` conforme os blocos originais do enunciado)
Caso o professor exija seguir estritamente os 4 intervalos originais do enunciado em vez de `7 + 7 min`, a dupla apenas comprime o ritmo mantendo todos os itens do barema:

| Intervalo | Bloco / Responsável | Como adaptar sem perder pontos |
| --- | --- | --- |
| **`0:00 – 3:00`** | **Arquitetura (Lívia)** | Amplie topologia, caminho ida/volta Filial ↔ Matriz e separação entre `eth0` (`172.30.0.0/24`) e redes `172.20.x.x` + `macvlan`. |
| **`3:00 – 6:00`** | **Infraestrutura + `I3` (Lívia)** | Execute `ip route`, `traceroute`, `dig`, `curl /produtos` e explique `make up` + `provision-zabbix.py`. |
| **`6:00 – 10:00`** | **Zabbix completo (Lívia)** | Mesma sequência de 4 minutos: `Z1/Z2` Hosts → `Z3` LLD + `wan.rx` → `Z4` ICMP → `Z5` Web 2 passos → `Z6` dependências → `Z7` Mapa → `Z8` Dashboard + Telegram. |
| **`10:00 – 14:00`** | **Aplicação + Observabilidade (Jean condensado em 4 min)** | `10:00–10:50` Loja `:8088` + `POST 201` filial + `/metrics` + log JSON (`A1–A3`); `10:50–12:00` Targets `10/10 UP` (`macvlan`) + `probe_success=1` + Alerts/Alertmanager (`P1–P3`); `12:00–14:00` passagens rápidas pelos 4 dashboards Grafana (`01 USE`, `02 RED` + salto 1-clique Loki, `03 Negócio`, `04 SLOs/Error Budget`). |
| **`14:00 – 20:00`** | **Falhas + Arguição** | Idêntico ao plano principal (`14:00–18:00` falhas; `18:00–20:00` arguição individual cruzada). |

### 3.2 Cola de Ensaio Rápido (Ordem Mental e Checkpoints de Relógio)
- **Ordem mental da Lívia (`0:00 – 7:00`):** `Objetivo → Redes e caminho → Ferramentas → Rotas → Traceroute → DNS → Catálogo → Hosts/Agentes → SNMP/LLD + wan.rx → ICMP → Cenário Web → Triggers/Dependências → Mapa → Dashboard/Telegram → Jean`.
  - *Checkpoints de relógio:* **`1:30`** já no terminal; **`3:00`** já no Zabbix; **`6:45`** passe a fala para o Jean.
- **Ordem mental do Jean (`7:00 – 14:00`):** `Loja :8088 → POST 201 na Filial → /metrics + logs JSON → Carga k6 → Targets 10/10 UP (macvlan) → Blackbox probe_success → Alerts + Alertmanager/inibições → Grafana 01 USE → 02 RED + Loki 1-clique → 03 Negócio → 04 SLOs/Error Budget → Falhas`.
  - *Checkpoints de relógio:* **`8:30`** já no Prometheus (`:9090/targets`); **`10:30`** já no Grafana (`:3000`); **`13:45`** encerre nos SLOs pronto para o professor sortear as falhas.

---

## 4. Cola Rápida de Arguição Individual Cruzada (`18:00` a `20:00` — Fator `1,0`)

> **Regra da nota:** `Nota individual = Nota da dupla × fator`. Para ganhar **`1,0`** (e não `0,8`), responda com segurança **e mostre no terminal ou na interface web**.

### 4.1 Perguntas sobre a Parte A que o professor fará ao Integrante B (Jean)

| Pergunta provável | Resposta direta e segura | Onde provar ao vivo |
| --- | --- | --- |
| **1. Como garantiram que Zabbix e Prometheus não usam a `eth0` (`172.30.0.0/24`)?** | Nos nós Containerlab, rotas específicas (`/16` e `/30`) apontam para `eth1` (Longest Prefix Match vence `/0` da `eth0`). Zabbix e Prometheus ficam na `macvlan` (`172.20.99.x`) com `gw_priority: 100`, usando `default via 172.20.99.1` (`r-matriz`). Ao derrubar `r-filial:eth1`, tudo da Filial cai. | Rodar `sudo docker exec cafeplanalto-clab-prometheus ip route` ou `make verify` (seção Anti-eth0). |
| **2. Por que a WAN usa máscara `/30`?** | $32 - 30 = 2$ bits de host ($2^2 - 2 = 2$ IPs usáveis: `10.0.0.1` e `10.0.0.2`), ideal para enlace ponto a ponto sem desperdício. | Mostrar `10.0.0.1/30` e `10.0.0.2/30` no `ip route` de `r-matriz`/`r-filial`. |
| **3. Como o Zabbix monitora os roteadores via SNMP sem quebrar no reboot do Linux?** | SNMP v2c (UDP `161`, comunidade restrita a `172.20.99.0/24`). O LLD filtra `^eth[1-9][0-9]*$` (exclui `eth0`) e os itens de tráfego/estado usam nomes de interface (`wan.rx[eth1]`), não `ifIndex` fixo que muda ao recriar veths. | Zabbix → *Hosts* → `r-matriz` → *Discovery* / *Latest data* (ou `integrante_A/zabbix/templates/`). |
| **4. Como funciona a dependência de triggers no Zabbix?** | Hosts da Filial (`cliente-carga`, `sonda`) dependem da trigger de queda do `r-filial`: se a WAN cai, o Zabbix mostra 1 problema raiz e evita cascata de notificações. | Zabbix → *Configuration → Hosts → Triggers* (coluna *Dependencies*). |
| **5. Por que existe um Proxy Squid (`telegram-proxy`) para o Zabbix?** | A `macvlan` (`172.20.99.0/24`) isola o `zabbix-server` (`.10`) da internet. O Squid (`.13:3128`) libera estritamente `CONNECT` de `172.20.99.10` para `api.telegram.org:443`. | Mostrar `integrante_A/zabbix/telegram-proxy/squid.conf` e o mapa/`Action log` no Zabbix. |
| **6. Diferença prática entre `zabbix_agent2` e Exporters?** | Um único daemon `zabbix_agent2` (`:10050`) embarca plugins (Linux, Nginx, PostgreSQL) dentro do host monitorado; no Prometheus, cada tecnologia expõe um endpoint HTTP dedicado (`:9100`, `:9113`, `:9187`, `:8080`). | Zabbix *Hosts* (`ZBX` em `web/api/db/dns`) vs. Prometheus `:9090/targets`. |

### 4.2 Perguntas sobre a Parte B que o professor fará à Integrante A (Lívia)

| Pergunta provável | Resposta direta e segura | Onde provar ao vivo |
| --- | --- | --- |
| **1. Diferença entre *Pull* e *Push*, e por que `p95` é melhor que média?** | Prometheus faz **Pull** (puxa `/metrics` a cada 15s — por isso `up == 0` já detecta queda); Zabbix mistura Pull (SNMP/Agent passivo/ICMP) e Push (Agent ativo/traps). O **`p95`** (`histogram_quantile(0.95, ...)`) garante que 95% dos clientes têm latência menor que o limiar, evitando que poucos *outliers* ou médias mascararem degradação real. | Aba `:9090/targets` + expressão do `02 - RED` ou `04 - SLOs` no Grafana. |
| **2. Por que `pedido_id` e `trace_id` não entram como labels no Prometheus?** | Porque cada pedido geraria uma nova série temporal em RAM (**explosão de cardinalidade**). Labels do Prometheus ficam restritas a baixa cardinalidade (`rota`, `metodo`, `status`); IDs únicos vão para os **logs JSON no Loki**. | Mostrar `/metrics` da API vs. linha JSON do Loki no painel `02 - RED`. |
| **3. Como funciona a correlação de 1 clique (`O2`) e a coleta do Loki?** | O **Promtail** lê stdout/stderr dos contêineres via `/var/run/docker.sock` e envia ao **Loki**. No painel de erros do `02 - RED`, um **Data Link** abre o *Explore* no datasource `loki` com `${__from}`..`${__to}` e filtro `{service="api"} | json | status >= 500`. | Clicar no Data Link do dashboard `02 - RED` ao vivo no Grafana `:3000`. |
| **4. Como funcionam os 2 SLOs e o *Error Budget*?** | Meta 1: **99,5% sem erros 5xx** em `/produtos` e `/pedidos` (orçamento de **`0,5%`** das requisições). Meta 2: **95% das respostas `<= 300ms`** (`le="0.3"`, orçamento **`5%`**). Quando a taxa de falha ou lentidão consome a tolerância, o orçamento cai para `0%`. | Abrir dashboard `04 - SLOs` (`:3000`) + mostrar variável `slo_window`. |
| **5. Por que `nginx-exporter` e `postgres-exporter` ficam na `macvlan` (`.28` e `.29`)?** | Para ficarem desacoplados do contêiner `db`/`web` na LAN Gerência: quando `clab-cafeplanalto-db` para na Falha 4, o `postgres-exporter` continua vivo reportando **`pg_up == 0` (`BancoPostgreSQLFora`)** atravessando o `r-matriz`. | Mostrar `:9090/targets` (`172.20.99.28` e `172.20.99.29`) + [`docker-compose.integracao.yml`](../integrante_B/docker-compose.integracao.yml). |
| **6. Por que os dashboards/alertas não somem ao recriar contêineres e como o Alertmanager envia e-mail se o DNS cair?** | Dashboards JSON e datasources são **provisionados como código** (`provisioning/`), não clicados à mão. E o Alertmanager usa `gw_priority: 100` na `obs-acesso` + `dns: [8.8.8.8, 1.1.1.1]`, entregando SMTP mesmo com CoreDNS parado (Falha 7). | Mostrar [`alerts.yml`](../integrante_B/observability/prometheus/rules/alerts.yml) e pasta `integrante_B/observability/grafana/`. |

---

## 5. Guia Prático de Ensaio Final para Fechar o Relatório Hoje (30–40 min)

Siga esta ordem exata hoje em casa para gerar todos os prints e preencher todos os campos hoje pendentes em [`Relatório - Café Planalto (Lívia e Jean).pdf`](Relatorio_Comparativo_Base.md):

### Passo 1 — Subir tudo, testar Zabbix e coletar Tabela 9 (`docker stats`)
1. Rode `make up-build` e `make verify` → tire **`PRINT 01`**. *(O `scripts/provision-zabbix.py` já deixa os 8 hosts, templates, LLD `2m`, ICMP `15s`, cenário web 2 passos, dependências, mapa `Cafe Planalto - Topologia de Rede` e dashboard `Cafe Planalto - Infraestrutura` criados no Zabbix `:8080`!)*
2. Abra `http://127.0.0.1:8080` (`Admin`/`zabbix`): confira os hosts `ZBX`/`SNMP` verdes, o mapa e os itens dinâmicos (`wan.rx[eth1]`, `wan.tx[eth1]`).
3. Após 2 minutos estáveis, rode `docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}"` 3 vezes → anote os totais e tire **`PRINT 02`** (**fecha Tabela 9!**).
   - *Referência medida no WSL2 (carga `k6` de `10 req/s`, mediana de 3 amostras):* **Pilha Zabbix (4 contêineres)** = `1,60%` CPU e `308,3 MiB` RAM; **Pilha Moderna (11 contêineres c/ `sonda`)** = `2,40%` CPU e `492,6 MiB` RAM.
4. Passe pelas abas `:8088`, `:9090/targets` (**`PRINT 04`**) e `:3000` (`02 - RED` **`PRINT 05`**, `04 - SLOs` **`PRINT 06`**).

### Passo 2 — Ensaiar as 7 falhas cronometrando para a Tabela 6
Use o relógio do terminal para anotar os segundos entre a injeção, o disparo do alerta e a recuperação *(referências medidas previamente no WSL2 em `docs/Relatorio_Comparativo_Base.md`: Falha 1 Prom `30,5s`; Falha 2 Prom `33,5s`; Falha 3 Prom `44,0s`; Falha 4 Prom `28,0s`; Falha 5 Prom `48,0s`; Falha 6 Prom `66,7s`; Falha 7 Prom `20,0s`)*:
```bash
# Exemplo de ciclo limpo para cada falha N = 1..7:
date +"INJECAO %H:%M:%S" ; sudo bash scripts/caos.sh inject 1
# Acompanhe Zabbix (:8080), Prometheus (:9090/alerts), Alertmanager (:9093) e Grafana (:3000)
# Anote o horário em que acendeu em cada ferramenta e tire os prints!
date +"RESTORE %H:%M:%S" ; sudo bash scripts/caos.sh restore 1
# Aguarde voltar ao verde + [RESOLVED] antes da próxima falha!
```

### Passo 3 — Lista Consolidada dos Prints e Atualizações no Relatório PDF

| Print / Registro | Quando capturar | O que resolve no relatório atual (`Relatório - Café Planalto (Lívia e Jean).pdf`) |
| --- | --- | --- |
| **`PRINT 01`** (`make verify`) | Logo após `make up-build` | Comprova integração unificada Parte A + Parte B (atualiza Seção 2, eliminando *"ainda não consolidados"*). |
| **`PRINT 02`** + dados (`docker stats`) | Carga estável (~10 req/s) | Preenche os 2 campos *"Sem medição comparável"* da **Tabela 9**. |
| **`PRINT 03`** (`/metrics` + logs JSON + Loja) | Bloco B1 | Ilustra instrumentação real da aplicação na Seção 4.2 (opcional se precisar economizar páginas). |
| **`PRINT 04`** (`:9090/targets` 10/10 `UP`) | Bloco B2 | Evidência objetiva de coleta `172.20.x.x` na Seção 4.2. |
| **`PRINT 05`** (`02 - RED` + Loki 1-clique) | Bloco B3 ou Falha 6 | Evidência de correlação métrica-log (`O1`/`O2`). |
| **`PRINT 06`** (`04 - SLOs` saudável) | Bloco B3 | Evidência dos 2 SLOs e Error Budget na Seção 3.4. |
| **`PRINT 07`** (Alertmanager + Gmail) | **Falha 1** ou **Falha 6** | Fecha pendência *"envio SMTP precisa ser demonstrado"* (Seção 3.3, Tabela 6 linha 1 e Tabela 8!). |
| **`PRINT 08`** (`pg_up==0` / RED → Loki PG erro) | **Falha 4** (`inject 4`) | Fecha pendência de resultados integrados na **Tabela 6, linha 4**. |
| **`PRINT 09` + `PRINT 10`** (RED 5xx + SLOs Error Budget consumido + `[RESOLVED]`) | **Falha 6** (`inject 6`) | Fecha **Tabela 6, linha 6** e comprova consumo ao vivo do Error Budget! |
| **Tempos `Falhas 2, 3, 5, 7`** | `inject 2`, `3`, `5`, `7` | Substituir todos os *"Resultado não comprovado / Previsto / Evidência pendente"* na **Tabela 6** por valores e observações reais! |

> **Atenção ao limite de páginas do PDF (enunciado pág. 14):** o relatório final entregue no Classroom deve ter entre **6 e 10 páginas**. Como a versão atual já está em ~11–12 páginas (com capa/folha de rosto/sumário ocupando as 3 primeiras), ao trocar os textos de *"não consolidado / pendente"* pelas medições reais e enxugar parágrafos repetitivos, mantenha o PDF final rigorosamente dentro da faixa de **6 a 10 páginas**!

### Passo 4 — Treinar o teste surpresa de reprodutibilidade (`I3` — 5 pts)
Antes de encerrar seu ensaio de hoje, valide 1 vez o ciclo completo que o professor pode pedir perto do minuto `2:30`:
```bash
cd ~/Projeto_Final
make down
make up
```
- **`✅ Resultado esperado:`** `make down` desmonta os nós/enlaces sem apagar `cafeplanalto-zabbix-postgres-data`; em seguida `make up` reconstrói bridges, enlaces Containerlab, rotas estáticas, Zabbix e observabilidade B passando `make verify` com **`INTEGRACAO FASE 4 VERIFICADA COM SUCESSO`** sem nenhum ajuste manual.
