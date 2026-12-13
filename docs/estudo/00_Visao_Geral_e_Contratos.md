# 00 — Visão Geral, Contratos e a Regra de Ouro

Este módulo apresenta o mapa completo da **Café Planalto**, por que usamos duas ferramentas de monitoramento complementares e o contrato de endereços IP e redes que mantém Matriz e Filial isoladas da rede administrativa `eth0`.

---

## 1. A História da Café Planalto (Por que esse trabalho existe?)

A **Café Planalto** vende cafés especiais pela internet em Vitória da Conquista (BA) e tem dois prédios ligados por uma conexão de longa distância (**WAN**):

```text
   PRÉDIO DA FILIAL                         CABO WAN                    PRÉDIO DA MATRIZ
  ┌──────────────────┐                    10.0.0.0/30               ┌────────────────────────┐
  │ • cliente-carga  │                   (.2)     (.1)              │ LAN Serviços (.10.x):  │
  │ • sonda Blackbox ├──[r-filial]════════════════════════[r-matriz]┤   dns, web, api, db    │
  │                  │                                              │ LAN Gerência (.99.x):  │
  └──────────────────┘                                              │   Zabbix, Prometheus,  │
   172.20.20.0/24                                                   │   Alertmanager, Grafana  │
                                                                    └────────────────────────┘
```

**O problema real:** a loja precisa de visibilidade ponta a ponta tanto sobre a infraestrutura física/virtual (roteadores, links WAN, servidores e banco) quanto sobre a experiência real do usuário na filial (taxa de erros 5xx, latência `p95` vista pela filial e logs estruturados).

**Nossa missão:** montar esse ambiente em contêineres Docker orquestrados pelo Containerlab e colocar **dois sistemas de monitoramento** observando o **mesmo ambiente**:

| Ferramenta | Analogia | O que ela vigia melhor | Dono |
| --- | --- | --- | --- |
| **Zabbix 8.0 LTS** | **Médico do prédio e das estradas** | Roteadores (SNMP + LLD), link WAN (ICMP latência/perda), disponibilidade TCP/Agent 2, dependências entre triggers, mapa topológico e alertas Telegram. | **Integrante A** |
| **Prometheus + Grafana + Loki** | **Médico da loja e dos clientes** | Quantos pedidos/seg entram, taxa de erros 5xx, latência `p95` interna e das sondas HTTP pela WAN, logs JSON detalhados, alertas SMTP e SLOs / Error Budget. | **Integrante B** |

---

## 2. Por que os IPs são fixos? (O "Contrato" da Dupla)

Como a **Integrante A** mantém os roteadores, DNS e Zabbix (`integrante_A/`) e o **Integrante B** mantém a loja e a pilha Prometheus/Grafana/Loki (`integrante_B/`), todos os endereços são fixos para os dois lados se comunicarem sem conflito:

| Onde fica | Faixa de IP | Quem mora lá |
| --- | --- | --- |
| **Cabo WAN (entre prédios)** | `10.0.0.0/30` | `r-matriz` = `.1` · `r-filial` = `.2` |
| **LAN Serviços (Matriz)** | `172.20.10.0/24` | Roteador `.1` · `dns` `.10` · `web` (Nginx) `.20` · `api` `.21` · `db` (PostgreSQL) `.22` |
| **LAN Gerência (Matriz)** | `172.20.99.0/24` | Roteador `.1` · Zabbix `.10–.12` · Proxy Telegram `.13` · Prometheus `.20` · Alertmanager `.21` · Grafana `.22` · Loki `.23` · Exporters (`node` `.24`, `cAdvisor` `.25`, `nginx` `.28`, `postgres` `.29`) · Promtail `.26` · `web-gateway` `.27` · `host-gerencia` `.100` |
| **LAN Filial** | `172.20.20.0/24` | Roteador `.1` · `cliente-carga` `.20` · `sonda` (Blackbox) `.30` |
| **Porta dos fundos (`eth0`)** | `172.30.0.0/24` | Todos os nós Containerlab têm — **exclusiva para administração OOB, NUNCA para tráfego da loja ou coleta!** |

> **Nota sobre IPs privados (`172.20.x.x` e `10.0.0.x`):** Todas as redes internas do projeto usam faixas **privadas (RFC 1918)**. Redes isoladas podem repetir endereços privados, mas como Matriz e Filial são **interligadas por roteadores**, cada unidade precisa de sua própria sub-rede (`.10`, `.20`, `.99`) para evitar ambiguidade de roteamento.

---

## 3. A Regra de Ouro (`eth0` vs. `eth1`)

### 1) Por que isso existe?
Quando o Containerlab sobe um nó, o Docker cria automaticamente uma interface **`eth0`** (`172.30.0.0/24`) ligando **todos** os nós diretamente à rede administrativa do host (*gerência fora de banda*: usada apenas para `docker exec`, acesso local ou pacotes de sistema).

### 2) O que acontece se o monitoramento ou a loja usarem a `eth0`?
Na **Tarefa 2** (parar `r-filial`) e na **Tarefa 5** (`tc netem` na `eth1` do `r-filial`):
- Se o tráfego da Filial e a coleta atravessarem a **`eth1`** (o caminho real pela WAN), parar o `r-filial` isola a Filial e aplicar `netem` degrada ICMP e `p95` HTTP exatamente como esperado.
- Se alguma rota vazasse pela **`eth0`**, os pacotes contornariam a WAN e as falhas ficariam invisíveis!

### 3) Onde isso está garantido no projeto?
- Em [`integrante_A/infra/topology.integracao.yml`](../../integrante_A/infra/topology.integracao.yml): cada nó recebe rotas estáticas explícitas para `172.20.0.0/16` e `10.0.0.0/30` via gateway `.1` pela `eth1` (e os nós da loja usam `wait-data.sh` para só iniciar após essas rotas existirem).
- Em [`integrante_A/zabbix/docker-compose.yml`](../../integrante_A/zabbix/docker-compose.yml): a pilha Zabbix usa rede **`macvlan` (`zabbix-gerencia`)** presa à bridge `sw-gerencia`, mantendo o `zabbix-server` sem interface `eth0` fora de banda — e [`start-lab.sh`](../../integrante_A/start-lab.sh) libera as bridges no `iptables DOCKER-USER`.
- Em [`integrante_B/observability/prometheus/prometheus.clab.yml`](../../integrante_B/observability/prometheus/prometheus.clab.yml): todos os alvos usam IPs `172.20.x.x` e `10.0.0.x` (validado automaticamente pelo `pytest`, que falha se detectar `172.30.0.`).

### 4) Como validar na prática (10 segundos)
Ao rodar `make verify` (ou `traceroute -n 172.20.10.20` de dentro de `clab-cafeplanalto-cliente-carga`), os saltos devem ser **`172.20.20.1` → `10.0.0.1` → `172.20.10.20`**, sem nenhum salto `172.30.0.x`.

---

## 4. Cuidados de Ambiente (WSL2 e Linux)

O ambiente roda em **Ubuntu no WSL2** (mantendo compatibilidade com Linux nativo/VM Ubuntu):
- **Docker Engine nativo do Ubuntu:** manter o Docker Desktop fechado no Windows para não sobrescrever `/var/run/docker.sock` nem isolar bridges do Containerlab.
- **Encaminhamento local (`scripts/acesso-local.sh`):** no WSL2, quando portas publicadas na `obs-acesso` precisarem de encaminhamento local, `scripts/acesso-local.sh` usa `socat` + `systemd-run` automaticamente durante o `make up` e encerra no `make down`.
- **Quebra de linha `LF` (`.gitattributes`):** scripts e configs mantêm `\n` puro (`LF`), auditado pelo `pytest`.
- **Execução em `~/Projeto_Final`:** trabalhar na home Linux evita lentidão de I/O e erros de permissão no PostgreSQL (`/mnt/c/`).
- **Suporte a `tc netem`:** a Tarefa 5 (`tc qdisc add dev eth1 root netem delay 300ms loss 5%`) opera diretamente no kernel WSL2 sobre a interface `eth1` do `r-filial`.
