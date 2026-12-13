# Trilha de Estudos — Café Planalto (Novo Escopo)

Estes guias explicam a base conceitual completa do laboratório **Café Planalto** mantendo sempre a mesma didática em **4 passos**:

1. **Por que isso existe?** — o problema real de redes ou observabilidade que aquela peça resolve.
2. **Como funciona?** — o caminho técnico passo a passo.
3. **Onde está no nosso projeto?** — o arquivo exato onde aquela peça mora na branch `novo-escopo`.
4. **Valide em 10 segundos + "E se eu tirasse isso?"** — teste rápido ao vivo e impacto de falha.

> **Para subir e operar o ambiente no WSL2:** use [`docs/Guia_Execucao_e_Testes.md`](../Guia_Execucao_e_Testes.md).
>
> **Novo formato de avaliação ([`Anexo - Atualizacao do barema.pdf`](../Anexo%20-%20Atualizacao%20do%20barema.pdf)):** os requisitos técnicos `I, A, Z, P, O` continuam valendo como base, mas a nota agora é comprovada em **vídeo gravado de até 10 minutos** (com Lívia e Jean aparecendo) executando as **5 tarefas fixas + 1 bônus**, sem arguição individual.

---

## Ordem Recomendada de Leitura

### Base Comum (para entender o mapa todo)
1. [**00 — Visão Geral, Contratos e Regra de Ouro**](00_Visao_Geral_e_Contratos.md)
   - O mapa da Café Planalto, por que temos duas ferramentas de monitoramento e a lógica dos IPs + `eth0` vs. `eth1`.

### Trilha do Integrante A — A Estrada por Onde os Dados Passam
2. [**A1 — Redes, Topologia Containerlab e Roteamento Estático**](integrante_A/01_Redes_Topologia_e_Roteamento.md)
   - Placas `eth0`/`eth1`, MAC vs. IP, CIDR (`/30`, `/24`, `/16`), gateway, bridge Linux vs. roteador, `ip_forward=1`, rotas estáticas, `traceroute` e ciclo de vida dos enlaces ao parar o `r-filial`.
3. [**A2 — DNS (CoreDNS), SNMP v2c e Zabbix**](integrante_A/02_DNS_SNMP_e_Zabbix_Base.md)
   - CoreDNS (`loja.cafeplanalto.lab`), SNMP v2c com descoberta automática (LLD), itens ICMP da WAN, pilha Zabbix e dependências de trigger sem cascata.
4. [**A3 — Integração Macvlan, Zabbix Agent 2, Proxy Telegram e Recuperação**](integrante_A/03_Integracao_Macvlan_Agents_Proxy_e_Recuperacao.md)
   - `wait-data.sh`, `macvlan` (`sw-gerencia`), firewall `DOCKER-USER`, Agent 2 v8 (`:10050`), *Simple Check* TCP `5432`, SNMP dinâmico (`ifIndex`), proxy Squid (`172.20.99.13:3128`) em `America/Bahia`, mapa dinâmico e `start-lab.sh`.

### Trilha do Integrante B — A Loja e os Sensores Modernos
5. [**B1 — Aplicação em 3 Camadas: Nginx, API FastAPI e PostgreSQL**](integrante_B/01_Aplicacao_3_Camadas_Nginx_API_DB.md)
   - HTTP, JSON, `iproute2`, Nginx (`web`), FastAPI (`api`), pool resiliente (`db`), métricas Prometheus, baixa cardinalidade e `/admin/caos`.
6. [**B2 — Gerador de Carga Contínua (`k6`)**](integrante_B/02_Gerador_de_Carga_k6.md)
   - Como o `cliente-carga` na Filial mantém ~10 req/s constantes através da WAN (essencial para visibilidade dos erros 500 na Tarefa 3).
7. [**B3 — Exporters, Sonda Blackbox, Prometheus e Alertmanager (E-mail)**](integrante_B/03_Exporters_Blackbox_Prometheus_Alertmanager.md)
   - Exporters especializados, sonda Blackbox na Filial, Prometheus *Pull* (`prometheus.clab.yml`), PromQL (`histogram_quantile` e `quantile_over_time`) e alertas rápidos `[30s]`/`for: 10s` no Alertmanager.
8. [**B4 — Logs Estruturados no Loki e Correlação de 1 Clique**](integrante_B/04_Loki_Logs_JSON_e_Correlacao.md)
   - Logs JSON no `stdout`, coleta via `/var/run/docker.sock`, LogQL e salto de 1 clique do gráfico de erros 5xx para os logs no Loki.
9. [**B5 — Grafana Provisionado como Código, USE, RED, Negócio e SLOs**](integrante_B/05_Grafana_USE_RED_Negocio_e_SLOs.md)
   - Provisionamento via JSON/bind-mount e os 4 dashboards (destacando `Duration (Matriz)` vs. `Duration (Filial via WAN)` e SLOs/Error Budget).
10. [**B6 — Integração Unificada Containerlab (`macvlan` + Sidecars + `gw_priority`)**](integrante_B/06_Integracao_Unificada_Fase4.md)
    - `macvlan` compartilhada, exporters `.28/.29` resilientes, `gw_priority: 100` + `nsenter`, `web-gateway`, `scripts/acesso-local.sh` (`socat` + `systemd`) e fluxo do `make up`.

### Síntese das Tarefas do Novo Barema
11. [**07 — Teoria das Tarefas do Novo Barema (Causa Raiz vs. Sintoma)**](07_Teoria_das_Tarefas_do_Novo_Barema.md)
    - Como cada uma das **5 tarefas fixas + Bônus** funciona por dentro no Zabbix, Prometheus, Grafana e Loki.

---

## Mapa do Novo Barema (5 Tarefas + Bônus)

| Tarefa | Pontos | Requisitos Base | Módulos Relacionados | Onde mora no repositório |
| --- | --- | --- | --- | --- |
| **1. Reconstruir do zero** (`make down && make up`, `POST /pedidos` e `traceroute` na filial) | 2,0 | `I1–I3`, `A1`, `Z1–Z8` | `00`, `A1`, `A3`, `B1`, `B6`, `07` | `Makefile`, `scripts/{up,down,verify}-integracao.sh`, `scripts/provision-zabbix.py` |
| **2. Queda da filial no Zabbix** (`docker stop r-filial`, problema único, mapa, Telegram e `ip route`) | 2,0 | `Z3`, `Z6–Z8` | `A1`, `A2`, `A3`, `07` | `scripts/provision-zabbix.py`, `integrante_A/zabbix/{maps,telegram-proxy}` |
| **3. Rastrear erros 500 da loja** (`POST /admin/caos taxa_erro=0.2`, RED, alerta, Loki 1-clique e resolução) | 2,0 | `A2–A3`, `P3–P4`, `O1–O2` | `B1`, `B2`, `B3`, `B4`, `B5`, `07` | `integrante_B/api/`, `loadgen/`, `alerts.yml`, `02_aplicacao_red_e_logs.json` |
| **4. Parar o PostgreSQL e achar a causa** (`docker stop db`, trigger Zabbix, Loki, `/health` 200) | 2,0 | `Z2`, `Z6`, `O1` | `A3`, `B1`, `B4`, `B6`, `07` | `scripts/provision-zabbix.py`, `integrante_B/api/src/repository.py`, `docker-compose.integracao.yml` |
| **5. Degradar a WAN e medir impacto** (`tc netem delay 300ms loss 5%`, ICMP Zabbix, `p95` Grafana) | 2,0 | `Z4`, `P2`, `P4` | `A2`, `B3`, `B5`, `07` | `integrante_B/observability/grafana/dashboards/02_aplicacao_red_e_logs.json` |
| **Bônus. Derrubar o DNS** (`docker stop dns`, falha por nome vs. sucesso por IP, `probe_success`) | +2,0 | `I2`, `P2` | `A2`, `B3`, `B6`, `07` | `integrante_A/dns/Corefile.integracao`, `integrante_B/observability/blackbox/` |
