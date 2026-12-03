# Integrante A — Infraestrutura, Redes, DNS, SNMP e Zabbix

Entrega consolidada da **Integrante A (v3)** para o projeto **Café Planalto — Monitoramento e Observabilidade**, cobrindo os blocos **I (I1–I4)** e **Z (Z1–Z8)** do enunciado.

---

## 1. Arquitetura Implantada

### Topologia Containerlab ([`infra/topology.integracao.yml`](infra/topology.integracao.yml))
- **Roteadores Linux (`cafeplanalto/netlab:1.1`):**
  - `r-matriz`: WAN `10.0.0.1/30` (`eth1`), LAN Serviços `172.20.10.1/24` (`eth2`), LAN Gerência `172.20.99.1/24` (`eth3`), `ip_forward=1`, `snmpd` ativo na `172.20.99.1:161`.
  - `r-filial`: WAN `10.0.0.2/30` (`eth1`), LAN Filial `172.20.20.1/24` (`eth2`), `ip_forward=1`, `snmpd` ativo na `10.0.0.2:161` (coleta atravessa a WAN).
- **Switches Bridge Linux:** `sw-servicos`, `sw-filial` e `sw-gerencia` (com regras `iptables DOCKER-USER` permitindo tráfego intra-bridge).
- **Nós de Serviços, Loja e Filial (9 contêineres):**
  - `dns` (`172.20.10.10`) — CoreDNS (`dns/Corefile.integracao`) + Zabbix Agent 2 v8
  - `web` (`172.20.10.20`) — Nginx + Zabbix Agent 2 v8
  - `api` (`172.20.10.21`) — FastAPI + Zabbix Agent 2 v8
  - `db` (`172.20.10.22`) — PostgreSQL + Zabbix Agent 2 v8 + plugin PostgreSQL
  - `cliente-carga` (`172.20.20.20`) — gerador de carga `k6` apontando para `http://loja.cafeplanalto.lab`
  - `sonda` (`172.20.20.30`) — Blackbox Exporter
  - `host-gerencia` (`172.20.99.100`) — host administrativo para testes (`snmpwalk`, `ping`, etc.)

### Pilha Zabbix na LAN Gerência ([`zabbix/docker-compose.yml`](zabbix/docker-compose.yml) + [`docker-compose.override.yml`](zabbix/docker-compose.override.yml))
Conectada fisicamente à bridge `sw-gerencia` via rede **`macvlan` (`zabbix-gerencia`)** (garantindo que o `zabbix-server` **não** possua `eth0` fora de banda, respeitando a Regra de Ouro):
- `cafeplanalto-zabbix-server` (`172.20.99.10`) — Zabbix Server 8.0 (`ZBX_STARTPINGERS: "3"`, DNS `172.20.10.10`)
- `cafeplanalto-zabbix-web` (`172.20.99.11`) — interface web em `http://127.0.0.1:8080`
- `cafeplanalto-postgres` (`172.20.99.12`) — PostgreSQL 17 com volume persistente `cafeplanalto-zabbix-postgres-data`
- `cafeplanalto-telegram-proxy` (`172.20.99.13:3128`) — proxy HTTP Squid restrito apenas a `172.20.99.10 -> api.telegram.org:443` via rede de saída controlada `cafeplanalto-telegram-egress`

---

## 2. Principais Recursos Entregues

- **Sincronismo de rede (`app/config/wait-data.sh`):** os contêineres da aplicação aguardam a interface `eth1` (`172.20.x.x`) e a rota `172.20.0.0/16` antes de subir Nginx/API/DB/k6/Blackbox.
- **Zabbix Agent 2 v8 (`zabbix/agents/`):** receitas dedicadas para Alpine (`dns`, `web`), PostgreSQL (`db` com `zabbix-agent2-plugin-postgresql`) e Debian 13 (`api`), além do inicializador `start-agent2.sh`.
- **SNMP customizado (`zabbix/templates/template_net_generic_snmp_custom.yaml`):**
  - Filtro LLD anti-`eth0` (`^eth[1-9][0-9]*$`).
  - Descoberta a cada 2 minutos (`120s`), alertas controlados por macros contextuais e coleta dinâmica de interface (`wan.rx[eth1]`, `wan.tx[eth1]`, `lan.status[eth2/eth3]`).
- **Mapa de Topologia (`zabbix/maps/cafeplanalto-topologia.yaml`):** mapa completo com status de enlaces WAN/LAN em tempo real (`linktriggers` e valores de RX/TX/perda/latência).
- **Recuperação automática e evidências:** [`start-lab.sh`](start-lab.sh) + [`RECUPERACAO.md`](RECUPERACAO.md) e evidências de ensaios Z7/Z8/I3 em [`evidencias/`](evidencias/).

---

## 3. Como Subir

### Primeira implantação do zero (build + deploy + validação)
Certifique-se de ter configurado os arquivos ignorados (`zabbix/.env`, `snmp/.community`, `snmp/snmpd-*.conf` — veja o Passo 4.1 de [`docs/Guia_Execucao_e_Testes.md`](../docs/Guia_Execucao_e_Testes.md)) e execute:
```bash
cd ~/Projeto_Final/integrante_A
sudo bash bootstrap-integracao.sh
```
> Na primeira inicialização sem volume pré-populado do Zabbix, aguarde ~30–90s até o `zabbix-server` criar as tabelas e execute `python3 ../scripts/provision-zabbix.py` (ou suba diretamente pela raiz com **`make up`**, que já executa o provisionamento Z1–Z8 automaticamente via API: 8 hosts, templates, LLD `2m`, ICMP `15s`, cenário web 2 passos, dependências anti-cascata, mapa [`cafeplanalto-topologia.yaml`](zabbix/maps/cafeplanalto-topologia.yaml) e dashboard).

### Reinicializações seguintes (ambiente já criado)
```bash
cd ~/Projeto_Final/integrante_A
sudo bash start-lab.sh
```

> **Topologia isolada (checkpoint inicial sem loja/agentes):** ainda preservada em [`infra/topology.yml`](infra/topology.yml) e [`dns/Corefile`](dns/Corefile).
