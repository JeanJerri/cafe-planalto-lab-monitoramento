# A3 — Integração Containerlab, Macvlan, Zabbix Agent 2, Proxy e Recuperação

Este módulo explica as peças de integração que unem **loja + roteadores + Zabbix** na mesma topologia respeitando a Regra de Ouro e garantindo reprodutibilidade (`make down && make up`).

---

## 1. Sincronismo de Subida com `wait-data.sh`

### 1) Por que isso existe?
No Containerlab, o processo principal do contêiner (Nginx, FastAPI, PostgreSQL, k6, Blackbox) inicia **antes** de os comandos `exec:` adicionarem a interface `eth1` e as rotas `172.20.0.0/16`. Sem sincronismo, a API ou o `cliente-carga` falhariam por falta de rota de rede.

### 2) Como funciona?
Em [`integrante_A/app/config/wait-data.sh`](../../../integrante_A/app/config/wait-data.sh), o script aguarda em loop até confirmar:
1. A interface `eth1` já recebeu um IP `172.20.x.x`.
2. A rota `172.20.0.0/16` já existe na tabela de rotas.

Só então executa `exec "$@"` para iniciar o serviço.

### 3) Onde está e como validar + "E se eu tirasse isso?"
Em [`integrante_A/infra/topology.integracao.yml`](../../../integrante_A/infra/topology.integracao.yml), `web`, `api`, `db`, `cliente-carga` e `sonda` usam `entrypoint: /bin/sh /opt/wait-data.sh`.
- **Valide:** `sudo docker logs clab-cafeplanalto-api | head -n 5` mostra `[startup] Rede de dados configurada`.
- **Se tirasse:** serviços subiriam antes das rotas estáticas, causando erros imediatos de conexão ao iniciar.

---

## 2. Rede `macvlan` (`zabbix-gerencia`) e Firewall `DOCKER-USER`

### 1) Por que isso existe?
Os contêineres do Zabbix (`.10–.13`) sobem por **Docker Compose**, fora do YAML do Containerlab. Ligá-los por uma `bridge` comum impediria o tráfego atravessar `sw-gerencia` → `r-matriz` → WAN.

### 2) Como funciona?
- **Driver `macvlan` preso à bridge `sw-gerencia`:** cada contêiner ganha uma placa conectada diretamente no switch da LAN Gerência (`172.20.99.0/24`, gateway `172.20.99.1`), sem `eth0` administrativa no `zabbix-server`.
- **`iptables -I DOCKER-USER 1 -i "$BRIDGE" -o "$BRIDGE" -j ACCEPT`:** libera o encaminhamento intra-bridge bloqueado por padrão pelo Docker em `sw-servicos`, `sw-filial` e `sw-gerencia`.

### 3) Onde está e como validar + "E se eu tirasse isso?"
Em [`integrante_A/start-lab.sh`](../../../integrante_A/start-lab.sh) e [`integrante_A/zabbix/docker-compose.yml`](../../../integrante_A/zabbix/docker-compose.yml):
```bash
sudo docker network inspect zabbix-gerencia --format '{{.Driver}} -> {{index .Options "parent"}}'
# Esperado: macvlan -> sw-gerencia
sudo iptables -S DOCKER-USER | grep sw-
```
Sem a regra `DOCKER-USER`, os nós nas bridges Linux não conseguiriam alcançar seus gateways.

---

## 3. Zabbix Agent 2 (`:10050`), Simple Check TCP `5432` e Agent vs. Exporter

### 1) Por que isso existe?
Nos servidores (`dns`, `web`, `api`, `db`), o **Zabbix Agent 2** (porta **TCP `10050`**) coleta métricas de sistema operacional, Nginx e PostgreSQL.

### 2) Como funciona no projeto?
- **Imagens `:agent2-v8` (`integrante_A/zabbix/agents/`):** instalam `zabbix-agent2` v8 em Alpine (`dns`, `web`, `db` + `zabbix-agent2-plugin-postgresql`) e Debian (`api`).
- **Configuração anti-`eth0` (`ListenIP`):** em [`integrante_A/zabbix/agents/config/*.conf`](../../../integrante_A/zabbix/agents/config/), cada agente aceita conexões apenas de `Server=172.20.99.10` escutando em `ListenIP=172.20.10.x`.
- **Simple Check TCP `5432` no host `db` (Tarefa 4):** quando executamos `docker stop clab-cafeplanalto-db`, o processo `zabbix_agent2` dentro do contêiner `db` também para. Para garantir disparo rápido do trigger PostgreSQL no Zabbix mesmo com o agente parado, [`scripts/provision-zabbix.py`](../../../scripts/provision-zabbix.py) cria o item `net.tcp.service[tcp,172.20.10.22,5432]` (`type: 3`, `15s`) executado pelo `zabbix-server` pela rede de dados, com a trigger `PostgreSQL: Banco de dados indisponivel (porta TCP 5432)`.
- **Comparação conceitual:** o Zabbix concentra coleta de SO e plugins em 1 daemon (`zabbix_agent2`), enquanto o Prometheus usa exporters HTTP dedicados por tecnologia (`:9100`, `:9113`, `:9187`, `:8080`).

### 3) Valide em 10 segundos
```bash
sudo docker exec cafeplanalto-zabbix-server zabbix_get -s 172.20.10.21 -k agent.ping
# Esperado: 1
```

---

## 4. SNMP Avançado: Filtro Anti-`eth0` e Índices Dinâmicos (`ifIndex`)

### 1) Por que isso existe?
Ao destruir e recriar nós no Containerlab (`make down && make up` na **Tarefa 1**), duas armadilhas ocorrem em roteadores Linux:
1. A placa `eth0` aparece nas tabelas SNMP (precisa ser excluída).
2. O índice numérico da interface no kernel (**`ifIndex`**) pode mudar após recriar enlaces.

### 2) Como funciona em [`template_net_generic_snmp_custom.yaml`](../../../integrante_A/zabbix/templates/template_net_generic_snmp_custom.yaml) e [`scripts/provision-zabbix.py`](../../../scripts/provision-zabbix.py)?
- **Filtro LLD:** `net.if.discovery` aceita apenas `{#IFNAME}` casando `^eth[1-9][0-9]*$` (intervalo `2m`, `lifetime: 0`), removendo itens órfãos automaticamente.
- **Chaves dinâmicas por nome:** itens customizados (`wan.rx[eth1]`, `wan.tx[eth1]`, `lan.status[eth2/eth3]`) resolvem o `ifIndex` dinamicamente pelo nome lógico da interface via OID `["index","1.3.6.1.2.1.31.1.1.1.1","eth1"]`.

### 3) Valide em 10 segundos
```bash
sudo docker exec clab-cafeplanalto-r-matriz sh -c 'for i in /sys/class/net/eth*; do echo "$(basename $i): $(cat $i/ifindex)"; done'
```

---

## 5. Proxy Squid e Mensagens Telegram (`America/Bahia`)

### 1) Por que isso existe?
Como o `zabbix-server` está isolado na `macvlan` (`172.20.99.10`) sem `eth0`, ele usa o contêiner **`cafeplanalto-telegram-proxy`** (Squid em `172.20.99.13:3128`) para alcançar a API do Telegram sem expor a LAN Gerência.

### 2) Como funciona?
- Em [`integrante_A/zabbix/telegram-proxy/squid.conf`](../../../integrante_A/zabbix/telegram-proxy/squid.conf), a ACL autoriza exclusivamente `CONNECT` vindo de `172.20.99.10` para `api.telegram.org:443`.
- Em [`scripts/provision-zabbix.py`](../../../scripts/provision-zabbix.py), a Action **`Cafe Planalto - Alertas Telegram`** cobre os três grupos (`Cafe Planalto/Roteadores`, `Cafe Planalto/Servidores`, `Cafe Planalto/Filial`), configura o usuário `Admin` com fuso **`America/Bahia` (UTC-3)** e envia mensagens personalizadas para incidente (`🔴 CAFÉ PLANALTO | INCIDENTE`) e recuperação (`🟢 CAFÉ PLANALTO | RESOLVIDO`).

---

## 6. Mapa Dinâmico (`Z7`) e Recuperação Pós-Reinício (`start-lab.sh`)

- **Mapa [`cafeplanalto-topologia.yaml`](../../../integrante_A/zabbix/maps/cafeplanalto-topologia.yaml) e Provisionamento IaC ([`scripts/provision-zabbix.py`](../../../scripts/provision-zabbix.py)):** o `make up` provisiona automaticamente os 8 hosts, templates, LLD `2m`, ICMP `15s`, *Simple Check* TCP `5432`, cenário web 2 passos, dependências anti-cascata, o mapa dinâmico `Cafe Planalto - Topologia de Rede` (que muda `r-filial` e o enlace para vermelho na **Tarefa 2**) e o dashboard `Cafe Planalto - Infraestrutura`.
- **Reconstrução do zero (`make down && make up`) e pós-reinício:** [`integrante_A/bootstrap-integracao.sh`](../../../integrante_A/bootstrap-integracao.sh) realiza a primeira implantação do zero e [`integrante_A/start-lab.sh`](../../../integrante_A/start-lab.sh) reconcilia bridges, enlaces, IPs/rotas, `DOCKER-USER`, `snmpd`, `zabbix_agent2`, `macvlan` e pilha Zabbix preservando sempre o volume `cafeplanalto-zabbix-postgres-data`.
