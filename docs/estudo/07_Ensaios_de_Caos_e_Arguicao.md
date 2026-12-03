# 07 — Ensaios das 7 Falhas Ao Vivo e Guia de Arguição (Fase 5)

Este guia prepara você e a Integrante A para **os 20 minutos de apresentação ao vivo**: roteiro minuto a minuto, playbook completo das **7 falhas do catálogo** (como cada ferramenta enxerga, causa raiz vs. sintoma e recuperação) e simulado de **arguição individual cruzada** (para garantir fator **`1,0`**).

---

## 1. Roteiro Cronometrado da Apresentação (20 Minutos)

| Tempo | Etapa | Quem conduz e o que mostrar ao vivo |
| --- | --- | --- |
| **0–3 min** | **1. Arquitetura** | Mostrar o diagrama, plano de IPs (`10.0.0.0/30`, `.10.x`, `.20.x`, `.99.x`) e rotas estáticas no [`README.md`](../../README.md) e [`topology.integracao.yml`](../../integrante_A/infra/topology.integracao.yml). |
| **3–6 min** | **2. Infraestrutura (I1–I4)** | No terminal: `ip route` em `r-matriz`/`r-filial`, `traceroute -n 172.20.10.21` a partir de `cliente-carga` (`172.20.20.1 → 10.0.0.1 → 172.20.10.21`), `dig @172.20.10.10 loja.cafeplanalto.lab` e pedido na loja (`:8088`). |
| **6–10 min** | **3. Zabbix (Z1–Z8)** | Abrir `http://127.0.0.1:8080`: hosts com Agent 2 verde (`ZBX`), LLD SNMP nos roteadores (sem `eth0`), gráficos ICMP da WAN, cenário web 2 passos, **Mapa `Cafe Planalto - Topologia de Rede`** e histórico de alertas Telegram. |
| **10–14 min** | **4. Prometheus + Grafana + Loki (P1–P4, O1–O3)** | Abrir `:9090/targets` (`10/10 UP`, `13` alvos), `probe_success`, Alertmanager `:9093`, e no Grafana (`:3000`) passar pelos 4 dashboards: **USE**, **RED** (com Data Link `"Abrir logs de erro da API no Loki (este intervalo)"`), **Negócio** e **SLOs / Error Budget**. |
| **14–18 min** | **5. Falhas ao vivo (2 sorteadas — 12 pts)** | O professor injeta 2 falhas do catálogo (ou combinadas). Narrar: **(1) o que acendeu nas duas ferramentas, (2) qual é a causa raiz vs. sintoma, (3) acompanhar a recuperação após restaurar**. |
| **18–20 min** | **6. Arguição individual (fator `0,5` a `1,0`)** | Cada integrante responde sobre a parte que **não** apresentou — estude a Seção 3 abaixo! |

---

## 2. Playbook das 7 Falhas do Catálogo Oficial

> Para ensaiar em casa sem digitar tudo na mão, use [`scripts/caos.sh`](../../scripts/caos.sh):
> `sudo bash scripts/caos.sh inject <1..7>` · `sudo bash scripts/caos.sh status` · `make caos-restore`

### Falha 1 — Queda do enlace WAN
- **Injeção:** `docker exec clab-cafeplanalto-r-filial ip link set eth1 down`
- **O que aparece no Zabbix:** Interface `eth1` cai (`DOWN`) via SNMP no `r-filial`; ICMP ping para `r-filial` falha; **Dependência de trigger silencia** `cliente-carga` e `sonda` (apenas **1 problema raiz** na tela); linha da WAN no mapa fica **vermelha**; chega alerta no Telegram via Squid.
- **O que aparece no Prometheus/Grafana/Alertmanager:** `EnlaceWANOuSondaIndisponivel` (`up{job="blackbox_exporter"} == 0`), `LojaIndisponivelHTTP`, `DNSInternoFalhando` e `FalhaICMPDestino` disparam, mas o Alertmanager usa `inhibit_rules` e **envia o e-mail focado no enlace/sonda**; no Grafana `RED`, a taxa de requisições vinda da Filial cai para ~0.
- **Causa raiz vs. Sintoma:** Causa = interface física/virtual `eth1` da WAN derrubada (e ausência de rota por `eth0` garante que nada vaze!). Sintoma = Filial, Blackbox e loja inacessíveis a partir da Filial.
- **Recuperação:** `sudo bash scripts/caos.sh restore 1` *(lembrando: `ip link set eth1 down` faz o kernel apagar rotas da `eth1`, então é obrigatório restaurar as rotas estáticas no `up`!)*.

### Falha 2 — Rota estática removida
- **Injeção:** `docker exec clab-cafeplanalto-r-matriz ip route del 172.20.20.0/24`
- **O que aparece no Zabbix:** **Interfaces continuam `UP` no SNMP**, mas `icmpping` para a LAN Filial falha (`172.20.20.20`/`172.20.20.30`). *Diferencial da apresentação:* provar por SNMP que o cabo WAN está `UP` (`eth1`), logo **não é queda de enlace**, e sim perda de rota no `r-matriz`.
- **O que aparece no Prometheus/Grafana/Alertmanager:** `up{job="blackbox_exporter"} == 0` e `probe_success{job="blackbox_icmp", instance="10.0.0.2"}` pode responder do `r-matriz` até `r-filial`, mas tráfego de volta para `172.20.20.0/24` morre no `r-matriz` (`r-matriz` não sabe retornar pacotes da Filial).
- **Causa raiz vs. Sintoma:** Causa = entrada `172.20.20.0/24 via 10.0.0.2` ausente na tabela de roteamento de `r-matriz`. Sintoma = ICMP e sonda Blackbox da Filial falham com interface física saudável.
- **Recuperação:** `docker exec clab-cafeplanalto-r-matriz ip route replace 172.20.20.0/24 via 10.0.0.2 dev eth1` (ou `restore 2`).

### Falha 3 — Latência e perda na WAN (`tc netem`)
- **Injeção:** `docker exec clab-cafeplanalto-r-filial tc qdisc add dev eth1 root netem delay 300ms loss 5%`
- **O que aparece no Zabbix:** Gráficos `icmppingsec` sobem para ~`300ms+` (ou `600ms` ida e volta) e `icmppingloss` marca ~`5%`.
- **O que aparece no Prometheus/Grafana/Loki:** `probe_duration_seconds{job="blackbox_http"}` ultrapassa `0.3s` disparando **`LatenciaAltaSondaHTTP`**; importante: a `api` local na Matriz continua respondendo rápido nos logs JSON (`duracao_ms` baixo!), **provando que a lentidão está na rede WAN e não no código Python!**
- **Causa raiz vs. Sintoma:** Causa = congestionamento/perda no enlace WAN (`netem` em `r-filial:eth1`). Sintoma = cliente na Filial sente `p95 > 300ms` enquanto o backend dentro da Matriz está saudável.
- **Recuperação:** `docker exec clab-cafeplanalto-r-filial tc qdisc del dev eth1 root` (ou `restore 3`).

### Falha 4 — Banco de dados parado
- **Injeção:** `docker stop clab-cafeplanalto-db`
- **O que aparece no Zabbix:** `zabbix-agent2` em `db` para (`PostgreSQL` e host `db` indisponíveis), cenário web retorna erro 503.
- **O que aparece no Prometheus/Grafana/Loki:** **`BancoPostgreSQLFora` (`pg_up == 0`)** dispara rapidamente (graças ao `postgres-exporter` na `macvlan` `.29`, separado do contêiner `db`), `TaxaDeErros5xxAlta` dispara (`/pedidos` e `/health` devolvem HTTP **`503`**), no painel `RED` o pico de 5xx leva em **1 clique** aos logs JSON no Loki com mensagens de falha de conexão ao PostgreSQL!
- **Causa raiz vs. Sintoma:** Causa = processo/contêiner PostgreSQL parado (`pg_up == 0`). Sintoma = API retornando `503 Service Unavailable` no `/health` e falhando ao gravar pedidos.
- **Recuperação:** `sudo bash scripts/caos.sh restore 4` (religa `clab-cafeplanalto-db`, reconecta `eth1`/rotas Containerlab e inicia `zabbix_agent2`).

### Falha 5 — API lenta (`latencia_ms=800`)
- **Injeção:** `POST /admin/caos` com `{"latencia_ms": 800, "taxa_erro": 0.0}` (`scripts/caos.sh inject 5` ou aba **Caos & Raio-X** em `:8088`)
- **O que aparece no Zabbix:** Cenário web (`Z5`) mostra tempo de resposta alto (> 800 ms), enquanto ping ICMP e SNMP na WAN permanecem normais (`< 1 ms`).
- **O que aparece no Prometheus/Grafana/Loki:** `LatenciaP95AcimaDoSLO` e `LatenciaAltaSondaHTTP` disparam; no dashboard **`04 - SLOs`** o SLI de latência (`p95 < 300ms`) cai e consome *Error Budget*; nos logs do Loki, `duracao_ms` aparece acima de `800`. **`/health` continua `200 OK`!**
- **Causa raiz vs. Sintoma:** Causa = processamento lento dentro da aplicação (`api`). Sintoma = sonda da Filial lenta, mas rede/banco/ICMP normais.
- **Recuperação:** `sudo bash scripts/caos.sh restore 5` (zera `latencia_ms=0`).

### Falha 6 — Erros 500 na API (`taxa_erro=0.2`)
- **Injeção:** `POST /admin/caos` com `{"latencia_ms": 0, "taxa_erro": 0.2}` (`scripts/caos.sh inject 6`)
- **O que aparece no Zabbix:** Cenário web (`Z5`) falha intermitentemente esperando HTTP 200; banco PostgreSQL continua verde.
- **O que aparece no Prometheus/Grafana/Loki:** `TaxaDeErros5xxAlta` dispara (> 5% em 1m); no dashboard **`02 - RED`**, a curva de erros 5xx sobe e o **Data Link de 1 clique** abre exatamente os logs JSON `{service="api"} | json | status >= 500` com `trace_id`; no **`04 - SLOs`**, o Error Budget de disponibilidade (`99,5%`) cai ao vivo; Alertmanager dispara e envia `[RESOLVED]` ao normalizar.
- **Causa raiz vs. Sintoma:** Causa = erro interno da aplicação (`status=500`, enquanto `pg_up == 1` e `/health == 200`). Sintoma = quedas de SLA de negócio/pedidos.
- **Recuperação:** `sudo bash scripts/caos.sh restore 6`.

### Falha 7 — DNS interno fora
- **Injeção:** `docker stop clab-cafeplanalto-dns`
- **O que aparece no Zabbix:** Item `net.dns` e host `dns` acusam indisponibilidade; cenário web usando `loja.cafeplanalto.lab` falha por erro de resolução de nome.
- **O que aparece no Prometheus/Grafana/Alertmanager:** `DNSInternoFalhando` (`probe_success{job="blackbox_dns"} == 0`) e `LojaIndisponivelHTTP` (porque a URL usa `loja.cafeplanalto.lab`) disparam. **Detalhe de ouro:** o IP `172.20.10.20:80` e `:8088` continua vivo (e `nginx_exporter` / `api` continuam `UP` por IP), além de o Alertmanager ainda entregar o e-mail porque usa `dns: [8.8.8.8, 1.1.1.1]`.
- **Causa raiz vs. Sintoma:** Causa = CoreDNS (`172.20.10.10:53`) fora do ar. Sintoma = `cliente-carga` e Blackbox não resolvem `loja.cafeplanalto.lab`, embora web/api/db estejam saudáveis por IP.
- **Recuperação:** `sudo bash scripts/caos.sh restore 7` (religa `clab-cafeplanalto-dns`, reconecta `eth1`/rotas e inicia `zabbix_agent2`).

### Falha Combinada (Ex.: Falha 2 + Falha 4 simultâneas)
Como o professor pode combinar 2 falhas (pág. 14 do PDF):
1. Comece olhando **de cima para baixo na rede**: verifique SNMP (`eth1` UP) + Blackbox ICMP / `ip route` → se a Filial não chega nem por IP, há **Falha de Rota (2)** isolando a Filial.
2. Em seguida teste na Matriz (`http://127.0.0.1:8088/health` ou `pg_up` / logs Loki no Prometheus) → `pg_up == 0` e `/health == 503` mostram uma **segunda falha independente (Falha 4: Banco parado)**.
Isso demonstra domínio total para separar duas causas raiz simultâneas!

---

## 3. Banco de Arguição Individual Cruzada (Fator `1,0`)

### Bloco 1 — Perguntas da Parte A que o professor fará a você (Integrante B)
1. **Como garantiram que Zabbix e Prometheus não trapaceiam usando a `eth0` (`172.30.0.0/24`)?**
   - *Resposta:* Os contêineres do Containerlab têm rotas explícitas mandando `172.20.0.0/16` e `10.0.0.0/30` pela `eth1` via gateway `.1` (Longest Prefix Match vence `/0` da `eth0`). O `zabbix-server` e o `prometheus` sobem na `macvlan` `zabbix-gerencia` (`sw-gerencia`), o Prometheus força `gw_priority: 100` nela (`default via 172.20.99.1`), e provamos derrubando `r-filial:eth1` (`100% loss`, `snmpget` timeout e `probe_success=0`).
   - *Mostre no ambiente:* `sudo bash scripts/verify-integracao.sh` ou `sudo docker exec cafeplanalto-clab-prometheus ip route`.
2. **Por que a WAN usa máscara `/30`?**
   - *Resposta:* $32 - 30 = 2$ bits livres → $2^2 = 4$ endereços totais ($4 - 2 = 2$ IPs usáveis: `10.0.0.1` e `10.0.0.2`), ideal para um enlace ponto a ponto entre `r-matriz` e `r-filial` sem desperdício.
3. **Como o Zabbix monitora os roteadores sem instalar agente e como evita quebrar ao reiniciar o Linux?**
   - *Resposta:* Via **SNMP v2c** (porta UDP `161`, `rocommunity` restrita a `172.20.99.0/24`). O template `template_net_generic_snmp_custom.yaml` filtra `^eth[1-9][0-9]*$` (exclui `eth0`) e usa chaves dinâmicas (`wan.rx[eth1]`, `lan.status[eth2]`) para não depender de `ifIndex` fixo.
4. **Como funciona a dependência de trigger no Zabbix e o Proxy Telegram?**
   - *Resposta:* Triggers dos hosts da Filial dependem da trigger de queda do `r-filial`: se a WAN/roteador cai, o Zabbix exibe 1 problema raiz sem tempestade de alertas. E como a `macvlan` isola o `zabbix-server` da internet, o `telegram-proxy` (Squid `172.20.99.13:3128`) libera apenas `CONNECT` de `172.20.99.10` para `api.telegram.org:443`.
5. **Qual a diferença entre Zabbix Agent 2 (`:10050`) e nossos Exporters?**
   - *Resposta:* Um único processo `zabbix_agent2` dentro de cada servidor entrega métricas de SO e plugins (como PostgreSQL), enquanto o Prometheus mantém a aplicação isolada e usa um exporter HTTP dedicado por tecnologia (`9100`, `9113`, `9187`, `8080`).

### Bloco 2 — Perguntas da Parte B (para você fixar e revisar com a Integrante A)
1. **Diferença entre *Push* vs. *Pull* e *Média* vs. *Percentil `p95`*:**
   - *Resposta:* Prometheus faz **Pull** (ele puxa `/metrics` a cada 15s, sabendo na hora via `up == 0` se o alvo caiu); Zabbix mistura Pull (SNMP/Agent passivo) e Push (Agent ativo/Traps). Já o **`p95`** via `histogram_quantile(0.95, ...)` garante que 95% das requisições respondem abaixo do limiar sem que 1 outlier mascare a média.
2. **Por que `pedido_id` não entra como label no Prometheus?**
   - *Resposta:* Explodiria a **cardinalidade** (cada pedido criaria uma nova série temporal na RAM do Prometheus). IDs únicos (`pedido_id`, `trace_id`) vão para os **logs JSON no Loki**, mantendo o Prometheus enxuto para séries agregadas.
3. **Como funciona a correlação de 1 clique entre métrica e log?**
   - *Resposta:* No dashboard `02 - RED`, o gráfico de erros 5xx possui um **Data Link (`"Abrir logs de erro da API no Loki (este intervalo)"`)** que abre o Explore no datasource `loki` herdando `${__from}` e `${__to}` do ponto clicado e executando `{service="api"} | json | status >= 500`.
4. **Por que configuramos `nginx-exporter` (`.28`) e `postgres-exporter` (`.29`) na `macvlan` em vez de dentro do contêiner `db`?**
   - *Resposta:* Para que na **Falha 4** (`docker stop clab-cafeplanalto-db`), o `postgres-exporter` permaneça de pé reportando `pg_up == 0` (`BancoPostgreSQLFora`) através do `r-matriz`, em vez de morrer junto com o banco.
