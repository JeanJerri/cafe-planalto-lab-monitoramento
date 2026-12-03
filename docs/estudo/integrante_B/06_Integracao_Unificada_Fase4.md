# B6 — Integração Unificada Containerlab (`macvlan` + Sidecars + `gw_priority`) (Fase 4)

Nos módulos `B1–B5` testamos a loja e o Prometheus/Grafana no modo local simples (`docker-compose.yml`). Na **Fase 4**, tiramos as "rodinhas" do Compose local e plugamos **toda a Parte B** dentro da **topologia real com roteadores, WAN e Zabbix (`v3`)** — tudo subindo junto com um único `make up`.

---

## 1. Zabbix + Prometheus na Mesma `macvlan` (`sw-gerencia`)

### 1) Por que isso existe?
Na rede real da empresa, a equipe de Zabbix (`.10–.13`) e a equipe de Prometheus/Grafana/Loki (`.20–.27`) moram na mesma **LAN Gerência (`172.20.99.0/24`)**. Se subíssemos a Parte B em uma bridge separada, o Prometheus não conseguiria atravessar o `r-matriz` e o cabo WAN para medir a `sonda` Blackbox na Filial (`172.20.20.30`).

### 2) Como funciona?
A Integrante A cria a rede Docker **`zabbix-gerencia`** com driver **`macvlan` presa à bridge `sw-gerencia`** (`--ip-range 172.20.99.128/25`), deixando os IPs `.2` até `.127` livres para uso fixo:
- **Zabbix** ocupa `172.20.99.10`–`.13`
- **Observabilidade (Parte B)** ocupa `172.20.99.20`–`.27`

Assim, quando o **Prometheus (`172.20.99.20`)** coleta métricas da **Blackbox (`172.20.20.30`)**, o pacote entra em `sw-gerencia` → passa pelo `r-matriz` (`172.20.99.1` → `10.0.0.1`) → atravessa o cabo WAN → passa pelo `r-filial` (`10.0.0.2`) → chega na `sonda`! E nenhum deles possui IP na `eth0` proibida (`172.30.0.x`).

### 3) Onde está no projeto?
Em [`integrante_B/docker-compose.integracao.yml`](../../../integrante_B/docker-compose.integracao.yml), todos os serviços de gerência entram na rede externa `zabbix-gerencia`.

---

## 2. Exporters na LAN Gerência (Resiliência na Falha 4) vs. Sidecars

### 1) Por que isso existe?
O `web` (Nginx) e o `db` (PostgreSQL) já rodam como nós Containerlab definidos pela Integrante A em [`topology.integracao.yml`](../../../integrante_A/infra/topology.integracao.yml), sem expor os exporters do Prometheus lá dentro. Como monitorar Nginx (`:9113`) e PostgreSQL (`:9187`) sem alterar os arquivos da Integrante A e **sem quebrar na Falha 4**?

### 2) Como funciona na prática?
- Se prendêssemos o `postgres-exporter` dentro da rede do contêiner `db` (*sidecar*), ao rodar `docker stop clab-cafeplanalto-db` (Falha 4) a rede dele morreria junto — o Prometheus veria só `up == 0` em vez do alerta específico **`BancoPostgreSQLFora` (`pg_up == 0`)**!
- Por isso, em [`docker-compose.integracao.yml`](../../../integrante_B/docker-compose.integracao.yml), subimos os dois na **`zabbix-gerencia` (`macvlan`)** com `gw_priority: 100`:
  - **`nginx-exporter` (`172.20.99.28:9113`):** consulta `http://172.20.10.20:8080/nginx_status` atravessando o `r-matriz`.
  - **`postgres-exporter` (`172.20.99.29:9187`):** consulta `172.20.10.22:5432` atravessando o `r-matriz`.
- Assim, quando o banco para na Falha 4, o `postgres-exporter` **continua vivo** reportando **`pg_up == 0`** e volta a `1` sozinho quando o banco reinicia!
- O [`prometheus.clab.yml`](../../../integrante_B/observability/prometheus/prometheus.clab.yml) aponta exatamente para `172.20.99.28:9113` e `172.20.99.29:9187`.

---

## 3. O Segredo do `gw_priority: 100` (Prometheus vs. Alertmanager) e o `web-gateway`

### 1) Por que precisamos de duas redes nos serviços com porta web (`zabbix-gerencia` + `obs-acesso`)?
No Docker, uma rede **`macvlan` isolada** não permite mapear portas `127.0.0.1:PORTA` para o navegador do Windows e impede saída direta para a internet externa. Por isso, serviços que têm painel web ou precisam enviar e-mail ganham uma segunda perna na bridge **`obs-acesso`**.

### 2) O perigo resolvido pelo `gw_priority: 100`
Quando um contêiner tem **2 redes**, o Docker escolhe qual vira a **rota `default`**. Se ele escolhesse a `obs-acesso` no Prometheus, o pacote poderia errar o caminho! Então configuramos **`gw_priority: 100`** de forma inteligente:
- **No Prometheus (`.20`), Grafana (`.22`), Loki (`.23`), cAdvisor (`.25`) e `web-gateway` (`.27`):** `gw_priority: 100` vai na **`zabbix-gerencia`** → garante `default via 172.20.99.1` (`r-matriz`), obrigando toda consulta interna a passar pelos roteadores reais! *(Para compatibilidade também com Docker Engine 27.x, [`scripts/up-integracao.sh`](../../../scripts/up-integracao.sh) reforça `ip route replace default via 172.20.99.1` via `nsenter` logo após subir o Compose.)*
- **No Alertmanager (`.21`):** `gw_priority: 100` vai na **`obs-acesso`** + `dns: [8.8.8.8, 1.1.1.1]` → garante saída rápida para o servidor SMTP do Gmail enviar alertas **mesmo se a WAN ou o CoreDNS interno (Falha 7) caírem**!

### 3) Para que serve o `web-gateway` (`172.20.99.27`)?
Em [`integrante_B/observability/web-gateway/default.conf`](../../../integrante_B/observability/web-gateway/default.conf), o `web-gateway` publica `:8088` e `:8089` no seu navegador e repassa tudo **por dentro da LAN Gerência → `r-matriz` → `sw-servicos` → `web` (`172.20.10.20`)**. Quando você abre `http://127.0.0.1:8088`, seu clique literalmente viaja pelo roteador da Matriz!

---

## 4. Orquestração (`make up`, `make verify`, `make down`) e Proteção Anti-`down -v`

### Como o `make up` concilia Parte A e Parte B?
O `start-lab.sh` original da Integrante A recria a rede `zabbix-gerencia` após um reboot do WSL2 e **aborta por segurança** se encontrar outros contêineres plugados nela (`MEMBERS`).
Para nunca alterar o `start-lab.sh` dela, o [`scripts/up-integracao.sh`](../../../scripts/up-integracao.sh) segue esta ordem exata:
1. Pausa `docker-compose.yml` local (se estiver no ar) e remove temporariamente os contêineres da Parte B integrada (**sem `-v`**, preservando todos os volumes), além de limpar eventual rede `zabbix-gerencia` obsoleta após reboot.
2. Detecta automaticamente se é a **1ª subida do zero** (chama `bootstrap-integracao.sh`), se é **pós-`make down`** (recria apenas bridges + `containerlab deploy --reconfigure` usando imagens locais) ou se é **retomada após reinício** (chama `start-lab.sh`), e em seguida roda [`scripts/provision-zabbix.py`](../../../scripts/provision-zabbix.py).
3. Sobe os 10 contêineres de [`docker-compose.integracao.yml`](../../../integrante_B/docker-compose.integracao.yml) na `zabbix-gerencia` já pronta e reforça a rota padrão `via 172.20.99.1`.
4. Roda [`scripts/verify-integracao.sh`](../../../scripts/verify-integracao.sh) para auditar os 23 contêineres, confirmar que **zero** deles recebeu `172.30.0.x`, confirmar `default via 172.20.99.1` no Prometheus, `traceroute` e `dig` pela Filial, **10/10 jobs `UP` (`13` alvos)**, **6 sondas Blackbox = `1`**, séries `cAdvisor`, `/metrics`, logs no Loki, 4 dashboards no Grafana e objetos `Z1–Z8` no Zabbix!

### Valide em 10 segundos (quando rodar no WSL2)
```bash
cd ~/Projeto_Final
make up       # Na 1a vez faz bootstrap completo; nas seguintes recupera tudo!
make verify   # Audita Regra de Ouro anti-eth0, 23 conteineres e Prometheus 10/10 UP
```
E confira também que o Promtail agora coleta logs usando os mesmos nomes `service="api"`, `service="web"`, `service="db"` tanto no Compose local quanto nos contêineres Containerlab ([`promtail-config.yml`](../../../integrante_B/observability/promtail/promtail-config.yml)).
