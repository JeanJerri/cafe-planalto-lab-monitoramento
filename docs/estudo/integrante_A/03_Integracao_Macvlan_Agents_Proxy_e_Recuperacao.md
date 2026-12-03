# A3 — Integração Containerlab, Macvlan, Zabbix Agent 2, Proxy e Recuperação (Do Zero)

No guia A1 e A2 vimos os roteadores, o DNS e o Zabbix rodando separados. Neste módulo você entende as **6 peças avançadas** que a Integrante A criou na entrega final (`v3`) para ligar **loja + roteadores + Zabbix** na mesma topologia respeitando a Regra de Ouro.

---

## 1. Sincronismo de Subida com `wait-data.sh`

### 1) Por que isso existe?
No Containerlab, o contêiner liga **primeiro** com o comando principal (ex.: Nginx, FastAPI, PostgreSQL, k6) e **depois** o Containerlab roda os comandos `exec:` (`ip addr add 172.20.10.x` e `ip route add 172.20.0.0/16`).
Se a API ou o `cliente-carga` tentassem conectar no banco `172.20.10.22` antes de a `eth1` existir, quebrariam na hora (*condição de corrida* / *race condition*).

### 2) Como funciona?
Em [`integrante_A/app/config/wait-data.sh`](../../../integrante_A/app/config/wait-data.sh), o script segura o início do programa principal usando um `while` de 1 em 1 segundo até confirmar **duas coisas**:
1. A placa `eth1` já recebeu um IP `172.20.x.x`.
2. A rota `172.20.0.0/16 via ...` já apareceu na tabela de rotas.

Só então ele executa `exec "$@"` para ligar o Nginx, API, PostgreSQL, k6 ou Blackbox.

### 3) Onde está no projeto e como validar + "E se eu tirasse isso?"
Em [`integrante_A/infra/topology.integracao.yml`](../../../integrante_A/infra/topology.integracao.yml), todos os nós da aplicação usam `entrypoint: /bin/sh /opt/wait-data.sh`.
- **Valide:** ao subir a topologia, rode `docker logs clab-cafeplanalto-api | head -n 5` e veja `[startup] Aguardando rede de dados...` seguido de `[startup] Rede de dados configurada`.
- **Se tirasse:** o `cliente-carga` (`k6`) e a `api` iniciariam sem rota para `172.20.10.22` ou `172.20.10.20`, falhando logo nos primeiros segundos.

---

## 2. Rede `macvlan` (`zabbix-gerencia`) e Firewall `DOCKER-USER`

### 1) Por que isso existe?
O Zabbix Server (`172.20.99.10`), Zabbix Web (`.11`), PostgreSQL do Zabbix (`.12`) e o Proxy (`.13`) sobem via **Docker Compose** (e não dentro do YAML do Containerlab). Se usassem uma rede `bridge` comum do Docker, ficariam isolados do `sw-gerencia` ou ganhariam uma saída alternativa violando a Regra de Ouro!

### 2) Como funciona?
- **Driver `macvlan` ligado à bridge real do lab:**
  Ao criar a rede com `-o parent=sw-gerencia` (`172.20.99.0/24`, `--gateway 172.20.99.1`), cada contêiner do Zabbix ganha uma interface conectada **direto dentro do switch `sw-gerencia`**. Para os pacotes, é como se o Zabbix estivesse plugado num cabo físico da LAN Gerência — e o `zabbix-server` **nem sequer tem `eth0` fora de banda**!
- **Por que precisamos de `iptables -I DOCKER-USER 1 -i "$BRIDGE" -o "$BRIDGE" -j ACCEPT`?**
  Por padrão de segurança, o Docker coloca regras na cadeia `FORWARD` do firewall Linux bloqueando pacotes que tentam entrar e sair entre interfaces ligadas a bridges Linux. Sem essa regra na cadeia `DOCKER-USER`, o tráfego morreria dentro da própria `sw-servicos`, `sw-filial` ou `sw-gerencia`.

### 3) Onde está e como validar + "E se eu tirasse isso?"
Em [`integrante_A/start-lab.sh`](../../../integrante_A/start-lab.sh) (seções 6 e 10) e [`integrante_A/zabbix/docker-compose.yml`](../../../integrante_A/zabbix/docker-compose.yml).
```bash
sudo docker network inspect zabbix-gerencia --format '{{.Driver}} -> {{index .Options "parent"}}'
# Esperado: macvlan -> sw-gerencia
sudo iptables -S DOCKER-USER | grep sw-
```
- **Se tirasse o `DOCKER-USER ACCEPT`:** os nós plugados nos switches Linux não conseguiriam pingar o gateway nem atravessar a bridge mesmo com os IPs certos.

---

## 3. Zabbix Agent 2 (`:10050`), Plugin PostgreSQL e Agent vs. Exporter

### 1) Por que isso existe?
SNMP serve muito bem para **roteadores**, mas em **servidores** (`dns`, `web`, `api`, `db`) queremos enxergar processos, CPU, memória, arquivos e queries internas do PostgreSQL. Para isso existe o **Zabbix Agent 2** (porta **TCP `10050`**).

### 2) Como funciona no projeto?
- **Construção multi-estágio (`:agent2-v8`):** como cada contêiner da loja tem uma base diferente (`alpine` no `dns`, `web`, `db`; `debian` no `api`), a pasta [`integrante_A/zabbix/agents/`](../../../integrante_A/zabbix/agents/) gera imagens derivadas instalando o `zabbix-agent2` v8 e, no caso do `db`, o pacote **`zabbix-agent2-plugin-postgresql`** (`Dockerfile.postgresql`).
- **Configuração anti-`eth0` (`ListenIP`):** em [`agents/config/*.conf`](../../../integrante_A/zabbix/agents/config/), cada agente trava `Server=172.20.99.10` e **`ListenIP=172.20.10.x`**. Ele recusa conexões pela `eth0`!
- **Diferença central para a Arguição (Relatório Comparativo):**
  - No **Zabbix**, instalamos **1 programa único (`zabbix_agent2`) dentro de cada servidor** (com plugins embutidos como PostgreSQL) respondendo na porta `10050`.
  - No **Prometheus**, deixamos cada aplicação limpa e colocamos **um tradutor HTTP especializado ao lado (*exporter*)**: `nginx-exporter` (`:9113`), `postgres-exporter` (`:9187`), `node-exporter` (`:9100`), `cadvisor` (`:8080`).

### 3) Onde está e como validar + "E se o Agent 2 parar?"
Em [`integrante_A/zabbix/agents/`](../../../integrante_A/zabbix/agents/) e [`start-agent2.sh`](../../../integrante_A/zabbix/agents/start-agent2.sh) (que testa a sintaxe com `zabbix_agent2 -T` antes de subir em background como usuário `zabbix`).
```bash
sudo docker exec cafeplanalto-zabbix-server zabbix_get -s 172.20.10.21 -k agent.ping
# Esperado: 1
```
- **Se parasse no `api`:** o ícone `ZBX` ficaria vermelho na UI e o Zabbix perderia métricas de SO/processos da API, mas a loja continuaria no ar para o cliente.

---

## 4. SNMP Avançado: Filtro Anti-`eth0` e Índices Dinâmicos (`ifIndex`)

### 1) Por que isso existe?
Em roteadores Linux dentro do Containerlab, acontecem **dois problemas sutis**:
1. A placa `eth0` também aparece no SNMP — se não filtrarmos, o Zabbix monitora a rede proibida!
2. Toda vez que você derruba e recria interfaces no Containerlab/WSL2, o número interno da placa no Linux (**`ifIndex`**) pode mudar (ex.: `eth1` era `ifIndex 19` e vira `20`). Se o item SNMP gravasse `.19` fixo, pararia de coletar após reiniciar!

### 2) Como funciona em [`template_net_generic_snmp_custom.yaml`](../../../integrante_A/zabbix/templates/template_net_generic_snmp_custom.yaml)?
- **Filtro LLD Anti-`eth0`:** a regra `net.if.discovery` filtra `{#IFNAME}` com a regex **`^eth[1-9][0-9]*$`** — só entram `eth1`, `eth2`, `eth3`... a `eth0` fica de fora! Além disso, o intervalo de redescoberta foi ajustado para **2 minutos (`2m`)** e o Zabbix Server sobe com **`ZBX_STARTPINGERS: "3"`** para agilizar testes ICMP.
- **Chaves com índice dinâmico por nome (`wan.rx[eth1]`, `wan.tx[eth1]`, `lan.status[eth2/eth3]`):** os itens customizados e o mapa buscam a interface pelo nome lógico (`eth1`, `eth2`, `eth3`) em vez de chumbar o número `ifIndex`.
- **Macros contextuais:** permitem ajustar limiares por interface/contexto sem duplicar templates.

### 3) Valide em 10 segundos
```bash
# Veja o ifIndex atual das interfaces dentro do roteador:
sudo docker exec clab-cafeplanalto-r-matriz sh -c 'for i in /sys/class/net/eth*; do echo "$(basename $i): $(cat $i/ifindex)"; done'
```
E confira o ensaio real gravado em [`integrante_A/evidencias/validacao-pos-reinicio-z8.txt`](../../../integrante_A/evidencias/validacao-pos-reinicio-z8.txt).

---

## 5. Proxy Squid para Alertas no Telegram (`172.20.99.13:3128`)

### 1) Por que isso existe?
Como o `zabbix-server` está conectado **apenas na `macvlan` `zabbix-gerencia` (`172.20.99.10`)** e **não tem `eth0`**, ele não consegue sair direto para a internet para avisar no Telegram (`api.telegram.org`) quando a WAN cai! Mas dar internet aberta para o Zabbix violaria o isolamento da LAN Gerência.

### 2) Como funciona?
A Integrante A criou um micro-contêiner **proxy Squid (`cafeplanalto-telegram-proxy`)** com **duas pernas**:
1. Perna interna na LAN Gerência: `172.20.99.13:3128` (`zabbix-gerencia`).
2. Perna de saída (`cafeplanalto-telegram-egress`): com acesso externo.

No arquivo [`integrante_A/zabbix/telegram-proxy/squid.conf`](../../../integrante_A/zabbix/telegram-proxy/squid.conf), o firewall ACL bloqueia **tudo** (`http_access deny all`), liberando **exclusivamente**:
- Origem: `172.20.99.10` (`zabbix-server`)
- Destino: `api.telegram.org` na porta HTTPS `443` (`CONNECT`).

### 3) Valide em 10 segundos + "E se o proxy cair?"
O passo 15 do `start-lab.sh` testa o túnel `172.20.99.13:3128 -> api.telegram.org:443` (esperando HTTP `200`/`302`).
- **Se cair:** todo o monitoramento interno e coleta SNMP/Agent continuam funcionando normalmente, apenas a notificação externa para o Telegram não sai.

---

## 6. Mapa Dinâmico (`Z7`) e Recuperação Pós-Reinício (`start-lab.sh`)

- **Mapa [`cafeplanalto-topologia.yaml`](../../../integrante_A/zabbix/maps/cafeplanalto-topologia.yaml) e Provisionamento IaC ([`scripts/provision-zabbix.py`](../../../scripts/provision-zabbix.py)):** o `make up` provisiona automaticamente os 8 hosts, templates, LLD `2m`, ICMP `15s`, cenário web 2 passos, dependências anti-cascata, o mapa dinâmico `Cafe Planalto - Topologia de Rede` (`linktriggers` que mudam a linha da WAN de verde para vermelho e mostram `RX`, `TX`, `Perda` e `Latência` em tempo real) e o dashboard `Cafe Planalto - Infraestrutura`.
- **Recuperação após reiniciar o Windows/WSL2 (`start-lab.sh`):** ao desligar o PC, bridges Linux e enlaces Containerlab somem da memória. O script [`integrante_A/start-lab.sh`](../../../integrante_A/start-lab.sh) automatiza em 16 passos: religar contêineres, recriar as 3 bridges, validar enlaces, restaurar IPs/rotas, reaplicar `DOCKER-USER`, religar `snmpd` e `zabbix_agent2`, reconciliar a rede `macvlan` **preservando o volume `cafeplanalto-zabbix-postgres-data`** e rodar testes de ponta a ponta.
  - **Primeira vez do zero:** use [`integrante_A/bootstrap-integracao.sh`](../../../integrante_A/bootstrap-integracao.sh).
  - **Dia seguinte após reiniciar:** use `sudo bash start-lab.sh` (e **nunca** `docker compose down -v` na pasta `zabbix/`).

---

## 7. Simulado Rápido (Perguntas Clássicas de Arguição)
1. **Como garantem que o Zabbix Server não trapaceie usando a `eth0`?** *(Ele sobe numa rede Docker `macvlan` conectada direto na bridge `sw-gerencia`, sem `eth0`; e os agentes travam `ListenIP=172.20.10.x` + `Server=172.20.99.10`.)*
2. **Qual a diferença prática entre Zabbix Agent 2 e os Exporters do Prometheus?** *(O Agent 2 concentra métricas de sistema e plugins como PostgreSQL em um único daemon na porta `10050`; o Prometheus usa um exporter HTTP dedicado para cada tecnologia: `9100`, `9113`, `9187`, `8080`.)*
3. **Por que existe um Squid proxy em `172.20.99.13:3128`?** *(Porque a `macvlan` isola o `zabbix-server` da internet; o Squid permite exclusivamente conexões `CONNECT` do IP `172.20.99.10` para `api.telegram.org:443`.)*
4. **O que o `wait-data.sh` resolve no Containerlab?** *(Evita que Nginx, API, DB, k6 e Blackbox tentem abrir conexões antes de o Containerlab terminar de configurar a `eth1` e a rota `172.20.0.0/16` via `exec:`.)*
