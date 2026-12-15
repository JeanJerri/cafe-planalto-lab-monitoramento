# Café Planalto: roteiro da Lívia (Vídeo até 10 min)

**Guia individual de condução e falas — Novo Barema (2 Máquinas Separadas)**

Use este roteiro em conjunto com o roteiro cronometrado principal em [`Roteiro_Apresentacao_e_Evidencias.md`](Roteiro_Apresentacao_e_Evidencias.md) e o anexo oficial [`Anexo - Atualizacao do barema.pdf`](Anexo%20-%20Atualizacao%20do%20barema.pdf).

> **Modelo de gravação em duas máquinas:** a Lívia grava/apresenta a partir da máquina dela e o Jean a partir da máquina dele (ex.: Google Meet com câmeras ligadas e **no máximo 10 minutos**). Para garantir causalidade real entre cada falha injetada e os painéis/alertas exibidos, cada tarefa roda ponta a ponta em uma única máquina.

| Faixa | Tela | Papel da Lívia no Vídeo |
| --- | --- | --- |
| **0:00 – 0:30** | **[TELA DA LÍVIA — EXECUTAR]** | Apresentar-se na abertura junto com o Jean e mostrar o diagrama da topologia (`README.md`). |
| **0:30 – 2:00** | **[TELA DA LÍVIA — EXECUTAR]** | Na **Tarefa 1**, executar `make down && make up`, `POST /pedidos` *(Jean narra o `201 Created`)* e `traceroute` da filial na própria máquina. |
| **2:00 – 3:25** | **[TELA DA LÍVIA — EXECUTAR]** | Conduzir a **Tarefa 2** inteira (`docker stop clab-cafeplanalto-r-filial`, problema único sem cascata no Zabbix, mapa vermelho, Telegram no celular, `restore t2` e `ip route`). |
| *3:25 – 3:30* | *Transição (~5s)* | **Lívia para de compartilhar**; Jean compartilha a tela dele. |
| **3:30 – 5:00** | **[TELA DO JEAN — acompanhar]** | Acompanhar em silêncio enquanto Jean demonstra erros 500 no Grafana/Prometheus/Loki. |
| **5:00 – 6:30** | **[TELA DO JEAN — só fala no Zabbix]** | **Não roda comandos.** Quando o Jean parar `clab-cafeplanalto-db` e abrir o Zabbix (`:8080`) na máquina dele, apenas narrar a trigger do *simple check* TCP `5432`. |
| *6:30 – 6:35* | *Transição (~5s)* | Jean para de compartilhar; **Lívia compartilha a tela dela**. |
| **6:35 – 8:10** | **[TELA DA LÍVIA — EXECUTAR]** | Na **Tarefa 5**, executar `netem delay 300ms loss 5%` no `r-filial` com `ping` antes/depois, mostrar latência e perda ICMP no Zabbix, abrir o **Grafana `:3000` (`02 - RED`)** na sua máquina *(Jean narra o `p95` subindo)*, remover `netem` e confirmar normalização. |
| *8:10 – 8:15* | *Transição (~5s)* | **Lívia para de compartilhar**; Jean compartilha a tela dele. |
| **8:15 – 9:45** | **[TELA DO JEAN — acompanhar]** | No **Bônus**, acompanhar enquanto Jean demonstra queda e recuperação do DNS e encerrar junto (`9:45`). |

---

## Preparo Rápido Antes de Gravar (Máquina da Lívia)

- Deixe o celular com o **Telegram** pronto para mostrar a notificação chegando na Tarefa 2 (`🔴 CAFÉ PLANALTO | INCIDENTE` e `🟢 CAFÉ PLANALTO | RESOLVIDO` no fuso `America/Bahia`).
- Deixe o terminal WSL2 posicionado em `~/Projeto_Final` (já com a tela compartilhada na abertura) e deixe abertas em `:8080` e `:3000`:
  1. Diagrama da topologia (`README.md`)
  2. `http://127.0.0.1:8080` — **Monitoring → Problems**
  3. `http://127.0.0.1:8080` — **Monitoring → Maps → `Cafe Planalto - Topologia de Rede`**
  4. `http://127.0.0.1:8080` — **Monitoring → Latest data** (pré-filtrado no host `r-filial`, busca `ICMP`, pronto para a Tarefa 5)
  5. `http://127.0.0.1:3000` — **Grafana** na pasta **Cafe Planalto**, dashboard **`02 - Aplicacao (Metodo RED) e Correlacao com Logs`** (refresh `5s`, pronto para mostrar na Tarefa 5)

---

## Falas e Comandos por Trecho

### Abertura (`0:00 – 0:30` | Tela da Lívia — EXECUTAR)
**Fala sugerida:** *"Olá professor, eu sou a Lívia, faço dupla com o Jean, e fiquei responsável pela infraestrutura Containerlab, roteamento estático, DNS, SNMP e monitoramento no Zabbix. Aqui no diagrama temos a Filial em 172.20.20.0/24 ligada via WAN 10.0.0.0/30 à Matriz, que concentra a LAN Serviços em 172.20.10.0/24 e a LAN Gerência em 172.20.99.0/24, mantendo o eth0 isolado só para gestão OOB."*

### Tarefa 1 — Reconstruir do Zero, Pedido e Traceroute (`0:30 – 2:00` | Tela da Lívia — EXECUTAR)
1. Rode na sua máquina:
   ```bash
   make down && make up
   ```
2. Assim que terminar `make verify`, execute o pedido a partir da filial *(enquanto o Jean narra o `201 Created` na tela)* e em seguida o `traceroute`:
   ```bash
   sudo docker exec clab-cafeplanalto-cliente-carga curl -sS -i -X POST http://loja.cafeplanalto.lab/pedidos \
     -H "Content-Type: application/json" \
     -d '{"produto_id":1,"quantidade":1,"cliente":"filial-video"}'

   sudo docker exec clab-cafeplanalto-cliente-carga traceroute -n -m 5 -w 1 -q 1 172.20.10.20
   ```
**Fala sugerida:** *"Rodamos make down e make up em sequência sem editar nada no meio: todos os 23 contêineres sobem com as rotas, IPs, observabilidade e provisionamento Z1 a Z8 automáticos. Depois do pedido criado pelo Jean na narração, o traceroute a partir da filial confirma os três saltos pela rede de dados: 172.20.20.1 no r-filial, 10.0.0.1 no r-matriz e 172.20.10.20 no servidor web."*

### Tarefa 2 — Queda da Filial no Zabbix (`2:00 – 3:25` | Tela da Lívia — EXECUTAR)
1. Com *Problems* e *Maps* abertos lado a lado, execute:
   ```bash
   sudo docker stop clab-cafeplanalto-r-filial
   ```
2. Mostre no Zabbix: apenas **um único problema raiz** (`WAN: Enlace ou comunicacao com a Filial indisponivel` em `r-filial`, sem cascata nos hosts da filial), o mapa **`Cafe Planalto - Topologia de Rede`** mudando para vermelho e a notificação Telegram no celular.
3. Religue o roteador, confira as rotas estáticas e mostre a recuperação:
   ```bash
   sudo bash scripts/caos.sh restore t2
   sudo docker exec clab-cafeplanalto-r-filial ip route
   ```
**Fala sugerida:** *"Com as telas de Problemas e do Mapa abertas, derrubo o r-filial. Graças às dependências entre triggers e à supressão de interface redundante, aparece um único problema no Zabbix sem cascata, o mapa muda de cor e a notificação chega no Telegram no horário da Bahia. Ao religar o roteador, ip route confirma que as rotas estáticas para 172.20.10.0/24 e 172.20.99.0/24 voltaram e o Zabbix envia o alerta de recuperação."*

- **Às `3:25` (Transição):** pare de compartilhar a sua tela para o Jean assumir nas Tarefas 3 e 4.

### Tarefa 4 — Trigger do PostgreSQL no Zabbix (`5:00 – 6:30` | Tela do Jean — só fala)
*(Sem comandos na sua máquina: enquanto o Jean para `clab-cafeplanalto-db` e abre a aba do Zabbix `:8080` dele em **Monitoring → Problems**, apenas narre quando a trigger **`PostgreSQL: Banco de dados indisponivel (porta TCP 5432)`** disparar no host `db` e depois se resolver no `restore t4`.)*

**Fala sugerida:** *"No Zabbix, o simple check TCP na porta 5432 detecta imediatamente a parada do PostgreSQL no host db e dispara o trigger correspondente; ao religar o contêiner, o problema é resolvido automaticamente."*

- **Às `6:30` (Transição):** Jean para de compartilhar; compartilhe novamente a sua tela (terminal + Zabbix `:8080` + Grafana `:3000`).

### Tarefa 5 — Degradar WAN com `netem`, Zabbix e Grafana (`6:35 – 8:10` | Tela da Lívia — EXECUTAR)
1. Execute `ping` baseline, aplique a regra `netem` e confirme com `ping`:
   ```bash
   sudo docker exec clab-cafeplanalto-cliente-carga ping -c 3 172.20.10.20
   sudo docker exec clab-cafeplanalto-r-filial tc qdisc add dev eth1 root netem delay 300ms loss 5%
   sudo docker exec clab-cafeplanalto-cliente-carga ping -c 4 172.20.10.20
   ```
2. Mostre em **Monitoring → Latest data** (host `r-filial`, filtro `ICMP`) o aumento de **`WAN: ICMP response time (10.0.0.2)`** para `~0.3 s` (`~300 ms`) e **`WAN: ICMP loss (10.0.0.2)`** marcando perda (~5%).
3. Alterne para a aba do **Grafana (`http://127.0.0.1:3000`, `02 - RED`)** na sua máquina para mostrar **`Duration (Filial via WAN)`** (`p95`) subindo enquanto o Jean explica o gráfico em voz.
4. Volte ao terminal, remova a regra e confirme a normalização:
   ```bash
   sudo docker exec clab-cafeplanalto-r-filial tc qdisc del dev eth1 root
   sudo docker exec clab-cafeplanalto-cliente-carga ping -c 3 172.20.10.20
   ```
**Fala sugerida:** *"Antes da regra, o ping da filial para a matriz é menor que 1 ms. Aplicando delay de 300 ms e perda de 5% com tc netem na eth1 do r-filial, o ping sobe para ~300 ms, e no Zabbix vemos tanto a latência quanto a perda no ICMP da WAN. Ao remover a regra com tc qdisc del, os valores retornam ao padrão normal."*

- **Às `8:10` (Transição):** pare de compartilhar a sua tela para o Jean conduzir o Bônus (`8:15 – 9:45`) e encerrarem juntos.
