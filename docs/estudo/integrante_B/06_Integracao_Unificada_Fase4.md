# B6 — Integração Unificada Containerlab (`macvlan` + Sidecars + `gw_priority`)

Este módulo explica como a **Parte A** (Containerlab + Zabbix) e a **Parte B** (loja + Prometheus + Grafana + Loki + Alertmanager) operam juntas na mesma topologia real por meio de um único `make up`.

---

## 1. Zabbix + Prometheus na Mesma `macvlan` (`sw-gerencia`)

Na topologia integrada, Zabbix (`.10–.13`) e a pilha de observabilidade da Parte B (`.20–.29`) compartilham a **LAN Gerência (`172.20.99.0/24`)** via rede Docker **`macvlan` (`zabbix-gerencia`)** presa à bridge `sw-gerencia`:
- **Zabbix:** `172.20.99.10`–`.13`
- **Observabilidade B:** `172.20.99.20`–`.29`

Assim, quando o **Prometheus (`172.20.99.20`)** coleta métricas da **Blackbox (`172.20.20.30`)** na Filial, os pacotes atravessam `sw-gerencia` → `r-matriz` (`172.20.99.1` → `10.0.0.1`) → WAN → `r-filial` (`10.0.0.2`) → `sonda` — sem nenhum IP na rede fora de banda `eth0` (`172.30.0.0/24`).

---

## 2. Exporters na LAN Gerência (Resiliência na Tarefa 4)

Em [`docker-compose.integracao.yml`](../../../integrante_B/docker-compose.integracao.yml), `nginx-exporter` (`.28`) e `postgres-exporter` (`.29`) rodam na `macvlan` atravessando o `r-matriz` para alcançar `web` (`172.20.10.20:8080`) e `db` (`172.20.10.22:5432`):
- Se o `postgres-exporter` compartilhasse o namespace do contêiner `db` (*sidecar* acoplado), ao executar `docker stop clab-cafeplanalto-db` (**Tarefa 4**) o exporter morreria junto.
- Como ele roda separado na `macvlan`, permanece ativo durante a queda do banco reportando **`pg_up == 0`** (`BancoPostgreSQLFora`), e volta para `1` sozinho quando o `db` é religado.

---

## 3. `gw_priority: 100`, `obs-acesso`, `web-gateway` e `acesso-local.sh`

### 1) Duas redes onde há UI ou SMTP (`zabbix-gerencia` + `obs-acesso`)
Uma `macvlan` isolada não publica portas `127.0.0.1:PORTA` para o navegador do host nem acessa a internet para SMTP. Por isso os serviços com porta local ou e-mail conectam-se também à bridge `obs-acesso`, controlando a rota padrão via **`gw_priority: 100`**:
- **Prometheus (`.20`), Grafana (`.22`), Loki (`.23`), cAdvisor (`.25`) e `web-gateway` (`.27`):** `gw_priority: 100` fica na **`zabbix-gerencia`** (reforçado via `nsenter` em [`scripts/up-integracao.sh`](../../../scripts/up-integracao.sh) com `ip route replace default via 172.20.99.1`), garantindo que toda coleta atravesse o `r-matriz`.
- **Alertmanager (`.21`):** `gw_priority: 100` fica na **`obs-acesso`** com `dns: [8.8.8.8, 1.1.1.1]`, permitindo envio de e-mail SMTP mesmo se o CoreDNS interno cair (**Bônus**).

### 2) `web-gateway` (`172.20.99.27`) e `scripts/acesso-local.sh` (`socat` + `systemd`)
- Em [`integrante_B/observability/web-gateway/default.conf`](../../../integrante_B/observability/web-gateway/default.conf), o `web-gateway` publica `:8088` e `:8089` no host e encaminha requisições pela `macvlan` → `r-matriz` → `sw-servicos` → `web` (`172.20.10.20`).
- No WSL2, quando alguma porta publicada do Docker não responde diretamente em `127.0.0.1`, [`scripts/acesso-local.sh`](../../../scripts/acesso-local.sh) (executado automaticamente em `up-integracao.sh` e encerrado em `down-integracao.sh`) cria unidades transitórias `systemd-run` com **`socat`** encaminhando `127.0.0.1:<porta>` para o IP do contêiner na rede `obs-acesso`.

---

## 4. Orquestração (`make up`, `make verify`, `make down`) e Preservação de Volumes

Para nunca quebrar o `start-lab.sh` original da Integrante A (que verifica membros existentes antes de recriar a `zabbix-gerencia` após reboot do WSL2):
1. [`scripts/up-integracao.sh`](../../../scripts/up-integracao.sh) encerra eventuais encaminhamentos `acesso-local.sh down` e remove temporariamente os contêineres da Parte B (**sem `-v`**).
2. Sobe/reconcilia os 9 nós Containerlab e os 4 contêineres Zabbix (`bootstrap-integracao.sh` na 1ª vez, ou `containerlab deploy` + `start-lab.sh`), garantindo `chown 70:70` em `integrante_A/app/data/postgres`.
3. Executa [`scripts/provision-zabbix.py`](../../../scripts/provision-zabbix.py) (`Z1–Z8`, *Simple Check* TCP `5432`, Action Telegram `America/Bahia`, `{$IFCONTROL:"eth1"}=0`).
4. Sobe os 10 contêineres de [`docker-compose.integracao.yml`](../../../integrante_B/docker-compose.integracao.yml), aplica a rota default `172.20.99.1`, ativa `scripts/acesso-local.sh up` e executa [`scripts/verify-integracao.sh`](../../../scripts/verify-integracao.sh) (23 contêineres, anti-`eth0`, `traceroute`/`dig`, `10/10` jobs `UP`, 6 sondas Blackbox `= 1`, `/metrics`, Loki, 4 dashboards Grafana e Zabbix Z1–Z8).
5. `make down` (`scripts/down-integracao.sh`) nunca usa `-v`, preservando o volume `cafeplanalto-zabbix-postgres-data` entre reconstruções (**Tarefa 1**).
