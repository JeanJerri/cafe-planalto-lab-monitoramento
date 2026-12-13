# Café Planalto — Monitoramento (Zabbix) & Observabilidade Moderna (Prometheus / Grafana / Loki)

Laboratório prático integrado em **Containerlab + Docker Compose** simulando o ambiente corporativo da loja fictícia **Café Planalto** (Matriz + Filial via enlace WAN `/30`), comparando na prática duas pilhas de monitoramento sobre a mesma infraestrutura:
- **Monitoramento Clássico (`integrante_A/`):** Zabbix 8.0 LTS + SNMP v2c + Zabbix Agent 2 + Proxy Squid para Telegram.
- **Observabilidade Moderna (`integrante_B/`):** Aplicação em 3 camadas (`web` Nginx → `api` FastAPI → `db` PostgreSQL), carga contínua (`k6`), Blackbox Exporter (na Filial), Exporters (`node`, `cAdvisor`, `nginx`, `postgres`), Prometheus, Alertmanager (SMTP), Loki + Promtail e Grafana provisionado com 4 dashboards (USE, RED + correlação 1-clique para logs, Negócio e SLOs/Error Budget).

---

## 1. Arquitetura Unificada (Fase 4)

```text
   FILIAL (172.20.20.0/24)                   WAN                   MATRIZ (172.20.10.0/24 e 172.20.99.0/24)
  ┌─────────────────────────┐            10.0.0.0/30           ┌─────────────────────────────────────────────┐
  │ • cliente-carga (.20)   │           (.2)     (.1)          │ LAN Servicos (sw-servicos - .10.x):         │
  │ • sonda Blackbox (.30)  ├──[r-filial]════════════[r-matriz]┤   dns (.10), web (.20+nginx-exp),           │
  └─────────────────────────┘                                  │   api (.21), db (.22+pg-exp)                │
                                                               │ LAN Gerencia (sw-gerencia / macvlan .99.x): │
                                                               │   Zabbix (.10-.12) + Squid (.13)            │
                                                               │   Prometheus (.20), Alertmanager (.21),     │
                                                               │   Grafana (.22), Loki (.23), node (.24),    │
                                                               │   cAdvisor (.25), Promtail (.26), gw (.27)  │
                                                               └─────────────────────────────────────────────┘
```

### Tabela de Endereçamento e Serviços

| Sub-rede / Rede | Componentes e IPs Fixos |
| --- | --- |
| **WAN (`/30`)** | `r-matriz` = `10.0.0.1` · `r-filial` = `10.0.0.2` |
| **LAN Serviços (`172.20.10.0/24`)** | Gateway `.1` · `dns` `.10` · `web` `.20` · `api` `.21` · `db` `.22` |
| **LAN Filial (`172.20.20.0/24`)** | Gateway `.1` · `cliente-carga` (`k6`) `.20` · `sonda` (Blackbox Exporter) `.30` |
| **LAN Gerência (`172.20.99.0/24` via `macvlan`)** | Gateway `.1` · `zabbix-server` `.10` · `zabbix-web` `.11` · `postgres` `.12` · `telegram-proxy` `.13` · `prometheus` `.20` · `alertmanager` `.21` · `grafana` `.22` · `loki` `.23` · `node-exporter` `.24` · `cadvisor` `.25` · `promtail` `.26` · `web-gateway` `.27` · `nginx-exporter` `.28` · `postgres-exporter` `.29` · `host-gerencia` `.100` |
| **Gerência fora de banda (`eth0`)** | `172.30.0.0/24` — **Regra de Ouro:** estritamente administrativa; **zero** coleta ou tráfego da loja passa por ela |

---

## 2. Pré-requisitos e Comandos Rápidos (`Makefile`)

Antes de iniciar no Ubuntu (WSL2 ou Linux nativo), configure os arquivos de ambiente locais descritos em [`docs/Guia_Execucao_e_Testes.md`](docs/Guia_Execucao_e_Testes.md):
- `integrante_B/.env` (a partir de `integrante_B/.env.example`)
- `integrante_A/zabbix/.env` (a partir de [`integrante_A/zabbix/.env.example`](integrante_A/zabbix/.env.example)), `integrante_A/snmp/.community` e `integrante_A/snmp/snmpd-*.conf`
- No Ubuntu/WSL2, instale `socat` (`sudo apt install -y socat`) para o [`scripts/acesso-local.sh`](scripts/acesso-local.sh) garantir encaminhamento automático das portas locais quando necessário.

| Comando | O que faz |
| --- | --- |
| `make up` | Sobe **todo o ambiente integrado** (9 nós Containerlab + 4 Zabbix + 10 Parte B), executa [`scripts/provision-zabbix.py`](scripts/provision-zabbix.py) (Z1–Z8 via API, incluindo trigger TCP do PostgreSQL e alertas Telegram `America/Bahia`), garante encaminhamento local via `acesso-local.sh` e roda a auditoria anti-`eth0` |
| `make up-build` | Igual ao `make up`, forçando rebuild das imagens da aplicação, sonda e observabilidade |
| `make verify` | Confere 23 contêineres ativos, ausência de `172.30.0.x`, `traceroute`/`dig` da Filial, `10/10` jobs `UP` (`13` alvos) no Prometheus, Blackbox, Loki, 4 dashboards Grafana e Zabbix Z1–Z8 |
| `make stop` | Pausa pilhas Zabbix/Observabilidade e nós Containerlab (preserva todos os volumes) |
| `make down` | Encerra encaminhamentos locais (`acesso-local.sh down`) e desmonta Zabbix/Observabilidade e enlaces Containerlab (`--cleanup`), **sem apagar volumes (`-v` proibido)** |
| `make caos-status` / `make caos-restore` | Mostra o status das falhas (`1..7` e `r-filial`) e restaura todas as falhas (`scripts/caos.sh inject <1..7|r-filial>` para testar) |
| `make local-up` / `make local-down` | Sobe/derruba apenas a stack de desenvolvimento local da Parte B (`integrante_B/docker-compose.yml`) |
| `make test` | Roda os testes automatizados `pytest` (API + Observabilidade) |

---

## 3. Portas Locais Unificadas no Navegador

| Serviço | URL | Credenciais / Observação |
| --- | --- | --- |
| **Loja Café Planalto (via `web-gateway` → `r-matriz` → `web`)** | `http://127.0.0.1:8088` | Catálogo, pedidos, `/metrics`, Raio-X HTTP e painel de Caos |
| **Nginx `stub_status`** | `http://127.0.0.1:8089/nginx_status` | Estatísticas brutas do Nginx da Matriz |
| **Zabbix Web** | `http://127.0.0.1:8080` | `Admin` / `zabbix` (8 hosts, LLD `2m`, cenário web, mapa e dashboard provisionados via `scripts/provision-zabbix.py`) |
| **Grafana (4 dashboards USE/RED/Negócio/SLOs)** | `http://127.0.0.1:3000` | `admin` / `admin` (ou valores de `integrante_B/.env`) |
| **Prometheus** | `http://127.0.0.1:9090` | `/targets` (`10/10 UP`, `13` alvos), `/alerts`, `/graph` |
| **Alertmanager (E-mail SMTP)** | `http://127.0.0.1:9093` | Regras com agrupamento, `inhibit_rules` e auto-resolução |
| **Loki** | `http://127.0.0.1:3100/ready` | API LogQL integrada ao Grafana e correlação 1-clique |
| **cAdvisor** | `http://127.0.0.1:8085` | Métricas de contêineres sem conflito com `:8080` do Zabbix |

---

## 4. Documentação e Estudos

- **Anexo Oficial — Novo Barema e Vídeo (10 min, 5 tarefas + bônus):** [`docs/Anexo - Atualizacao do barema.pdf`](docs/Anexo%20-%20Atualizacao%20do%20barema.pdf)
- **Roteiro de Gravação (Vídeo até 10 min, 5 tarefas + Bônus):** [`docs/Roteiro_Apresentacao_e_Evidencias.md`](docs/Roteiro_Apresentacao_e_Evidencias.md) (roteiros individuais: [`Lívia`](docs/Roteiro_Apresentacao_Livia_Cafe_Planalto.md) e [`Jean`](docs/Roteiro_Apresentacao_Jean_Cafe_Planalto.md))
- **Manual Operacional Completo (com ensaio das falhas e `acesso-local.sh`):** [`docs/Guia_Execucao_e_Testes.md`](docs/Guia_Execucao_e_Testes.md)
- **Trilha de Estudos Completa (`00`, `A1–A3`, `B1–B6`, `07`):** [`docs/estudo/README.md`](docs/estudo/README.md)
- **Roteiro das 7 Falhas Ao Vivo e Arguição:** [`docs/estudo/07_Ensaios_de_Caos_e_Arguicao.md`](docs/estudo/07_Ensaios_de_Caos_e_Arguicao.md)
- **Base Estruturada para o Relatório Comparativo (PDF):** [`docs/Relatorio_Comparativo_Base.md`](docs/Relatorio_Comparativo_Base.md)
- **Detalhes da Parte A (`A_v3`):** [`integrante_A/README.md`](integrante_A/README.md) e [`integrante_A/RECUPERACAO.md`](integrante_A/RECUPERACAO.md)
