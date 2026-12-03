# Relatório Técnico Comparativo — Café Planalto (Base Estruturada)

> **Status:** Todas as medições, capturas de falha ao vivo e somatórios comparativos de recursos abaixo foram validados no WSL2 em `03/12/2026` e consolidados na versão final de 10 páginas de [`docs/Relatório - Café Planalto (Lívia e Jean).pdf`](Relatório%20-%20Café%20Planalto%20(Lívia%20e%20Jean).pdf).

---

## 1. Visão Geral, Topologia e Plano de Endereçamento (Requisito I4)

A **Café Planalto** opera duas unidades interligadas por enlace WAN dedicado:
- **Matriz (`172.20.10.0/24` e `172.20.99.0/24`):** hospeda a aplicação em 3 camadas (`web` Nginx `.20`, `api` FastAPI `.21`, `db` PostgreSQL `.22`), DNS interno (`dns` CoreDNS `.10`) e toda a LAN de Gerência (Zabbix `.10–.12`, Proxy Squid `.13`, Prometheus `.20`, Alertmanager `.21`, Grafana `.22`, Loki `.23`, Exporters `.24–.25`/`.28–.29`, Promtail `.26`, `web-gateway` `.27` e `host-gerencia` `.100`).
- **Filial (`172.20.20.0/24`):** hospeda o gerador contínuo de carga (`cliente-carga` k6 `.20`) e a sonda remota (`sonda` Blackbox Exporter `.30`).
- **Enlace WAN (`10.0.0.0/30`):** interliga `r-matriz` (`10.0.0.1`) e `r-filial` (`10.0.0.2`).

### Tabela de Rotas Estáticas (`net.ipv4.ip_forward = 1` nos roteadores)

| Equipamento / Grupo | Destino | Próximo Salto (`via`) | Interface |
| --- | --- | --- | --- |
| `r-matriz` | `172.20.20.0/24` (LAN Filial) | `10.0.0.2` | `eth1` (WAN) |
| `r-filial` | `172.20.10.0/24` (LAN Serviços) | `10.0.0.1` | `eth1` (WAN) |
| `r-filial` | `172.20.99.0/24` (LAN Gerência) | `10.0.0.1` | `eth1` (WAN) |
| Hosts LAN Serviços | `172.20.0.0/16` e `10.0.0.0/30` | `172.20.10.1` | `eth1` |
| Hosts LAN Filial | `172.20.0.0/16` e `10.0.0.0/30` | `172.20.20.1` | `eth1` |
| Gerência (`host-gerencia` + pilha `macvlan`) | `172.20.0.0/16` e `10.0.0.0/30` (ou `default`) | `172.20.99.1` | `eth1` / `macvlan` |

### Diagrama da Topologia
```text
  [Filial 172.20.20.0/24]                 [WAN 10.0.0.0/30]              [Matriz 172.20.10.0/24 + .99.0/24]
  cliente-carga (.20) ─┐                                               ┌─ sw-servicos ─ dns(.10), web(.20), api(.21), db(.22)
                       ├─ sw-filial ─ [r-filial (.2)] ════ [r-matriz (.1)]
  sonda Blackbox (.30) ┘                                               └─ sw-gerencia ─ Zabbix (.10-.13) + Obs B (.20-.29)
```

---

## 2. Principais Decisões de Projeto

1. **Garantia da Regra de Ouro (`eth0` vs. rede de dados):** rotas específicas `/16` e `/30` nos nós Containerlab sobrepõem o `/0` da `eth0` (*Longest Prefix Match*), e toda a gerência (`Zabbix` + `Prometheus/Grafana/Loki`) opera conectada na `macvlan` `zabbix-gerencia` presa à `sw-gerencia`, mantendo `gw_priority: 100` para garantir `default via 172.20.99.1` no Prometheus.
2. **Sincronismo `wait-data.sh` e firewall `DOCKER-USER`:** o script `wait-data.sh` impede que Nginx/API/DB/k6 iniciem antes do Containerlab subir a `eth1`, e regras `iptables DOCKER-USER` liberam comutação nas bridges `sw-servicos`, `sw-filial` e `sw-gerencia`.
3. **Resiliência de saída de alertas:** no Zabbix, o `telegram-proxy` (Squid `172.20.99.13:3128`) autoriza estritamente `CONNECT` de `172.20.99.10 -> api.telegram.org:443`. No Alertmanager, `gw_priority: 100` na `obs-acesso` + `dns: [8.8.8.8, 1.1.1.1]` assegura envio SMTP mesmo na queda do DNS interno (Falha 7).
4. **Exporters dedicados na `macvlan`:** posicionar `nginx-exporter` (`.28`) e `postgres-exporter` (`.29`) na `macvlan` em vez de acoplados ao namespace do banco garante que `pg_up == 0` continue reportado mesmo após `docker stop clab-cafeplanalto-db` (Falha 4).
5. **Provisionamento como Código (IaC):** regras, dashboards Grafana JSON, datasources, template SNMP customizado (`template_net_generic_snmp_custom.yaml` com filtro `^eth[1-9][0-9]*$` e chaves dinâmicas `wan.rx/tx[eth1]`), mapa YAML e o provisionamento completo do Zabbix (`scripts/provision-zabbix.py`: 8 hosts, templates oficiais, LLD `2m`, ICMP `15s`, cenário web 2 passos, dependências e dashboard) são versionados no Git, além de retenção TSDB de `7d` no Prometheus e Loki.

---

## 3. SLOs Definidos e Justificados (Requisito O3)

| SLO | Indicador (SLI) | Meta & *Error Budget* | Justificativa de Negócio |
| --- | --- | --- | --- |
| **Disponibilidade HTTP** | Proporção de requisições na API sem erro `5xx` (`http_requests_total{status!~"5.."}` / total) | **99,5%** (Orçamento de erro: **0,5%** ≈ `3,6 h` em 30 dias) | Evita perda silenciosa de vendas mantendo margem realista para manutenções planejadas sem fadiga de alertas. |
| **Latência de Resposta (`p95`)** | Percentil 95 de duração nas rotas `/produtos` e `/pedidos` (`le="0.3"`) | **p95 < 300 ms** em pelo menos **95%** das janelas (Orçamento: **5%**) | Garante navegação fluida no catálogo e finalização rápida de pedidos mesmo atravessando o enlace WAN Filial–Matriz. |

---

## 4. Resultado dos Ensaios do Catálogo de Falhas (7 Cenários)

> *Valores abaixo medidos no ambiente integrado no WSL2 via `scripts/caos.sh inject <1..7>`; ao gerar a versão final do PDF, confirme com seus próprios prints em [`docs/Roteiro_Apresentacao_e_Evidencias.md`](Roteiro_Apresentacao_e_Evidencias.md).*

| # | Falha Simulada | Comportamento no Zabbix | Comportamento no Prometheus / Grafana / Loki | Tempo Detecção | Causa Raiz Identificada |
| --- | --- | --- | --- | --- | --- |
| **1** | Queda WAN (`eth1 down`) | SNMP `DOWN`, `WAN: Enlace ou comunicacao com a Filial indisponivel`, mapa vermelho, dependência evita cascata em `cliente-carga`/`sonda`, alerta Telegram | `EnlaceWANOuSondaIndisponivel` (`up==0`), `inhibit_rules` suprime sintomas, recuperação automática em `14s` após restore | Prom: `30,5s` · Zabbix: `32s` (evento 77) / `< 40s` | Interface `eth1` da WAN inativa |
| **2** | Rota removida (`ip route del`) | SNMP de `r-matriz`/`r-filial` continua `UP`; falha `ICMP Ping` em `cliente-carga` e `sonda` | `EnlaceWANOuSondaIndisponivel` (`up==0`); tráfego de volta da Matriz para `.20.x` cai; recuperação em `16s` | Prom: `33,5s` · Zabbix: `< 40s` | Rota `172.20.20.0/24` ausente em `r-matriz` |
| **3** | Latência/perda WAN (`tc netem`) | `icmppingsec` sobe para `~300ms` e `icmppingloss` para `~5–8%` | `LatenciaAltaSondaHTTP` (`>0.3s`); `duracao_ms` na API Matriz segue normal; recuperação em `16s` | Prom: `44,0s` · Zabbix: `~44s` | Congestionamento/perda no link WAN |
| **4** | DB parado (`docker stop db`) | Cenário web `Loja Cafe Planalto` falha (`503`) + host `db` indisponível | `BancoPostgreSQLFora` (`pg_up==0`) e `LojaIndisponivelHTTP`, `5xx` sobe, Loki mostra `status >= 500` de erro de conexão PG | Prom: `28,0s` · Zabbix: `< 38s` | Banco PostgreSQL indisponível |
| **5** | API lenta (`latencia_ms=800`) | Cenário web acusa `~0,81s` por passo; ICMP/SNMP normais | `LatenciaP95AcimaDoSLO` e `LatenciaAltaSondaHTTP`; `Error Budget` cai; `/health` 200; recuperação em `60s` | Prom: `48,0s` · Zabbix: `~48s` | Lentidão interna na API FastAPI |
| **6** | Erros 500 (`taxa_erro=0.2`) | Cenário web falha intermitentemente | `TaxaDeErros5xxAlta` dispara (~20% 5xx); 1-clique do RED abre logs `"status":500` no Loki; disponibilidade cai a `90,37%` e **`Error Budget` zera (`0,0%`)** | Prom: `~58–67s` | Exceções HTTP 500 na API |
| **7** | DNS fora (`docker stop dns`) | Trigger `net.dns` em `web` e cenário web falham | `DNSInternoFalhando` (`blackbox_dns == 0`) e `LojaIndisponivelHTTP`, `:8088/health` segue `200 OK` por IP, recuperação em `10s` | Prom: `20,0s` · Zabbix: `< 38s` | Serviço CoreDNS (`.10:53`) parado |

> **Evidências visuais incorporadas no relatório PDF:** `integrante_A/evidencias/z7-mapa-wan-indisponivel.png` (Mapa Z7 em Falha 1), `integrante_B/evidencias/falha6_alertmanager.png` (`TaxaDeErros5xxAlta`), `integrante_B/evidencias/falha6_grafana_red_loki.png` (Dashboard `02 - RED` + logs 500 no Loki) e `integrante_B/evidencias/falha6_grafana_slos_budget.png` (Error Budget em `0,0%`).

---

## 5. Comparação Crítica: Zabbix 8.0 vs. Prometheus + Grafana + Loki

| Dimensão | Zabbix 8.0 LTS | Prometheus + Alertmanager + Grafana + Loki |
| --- | --- | --- |
| **Modelo de coleta** | Híbrido (**Pull** via SNMP/Agent passivo/ICMP + **Push** via Agent ativo/traps) | Predominantemente **Pull** (`/metrics` HTTP em intervalo fixo `15s`) + Blackbox para sondas externas |
| **Agente vs. Exporter** | 1 único daemon (`zabbix_agent2`) com plugins embutidos (`PostgreSQL`, etc.) | Aplicação instrumentada (`/metrics`) + exporters modulares por tecnologia (`nginx`, `postgres`, `node`, `cadvisor`) |
| **Modelo de dados** | Relacional (PostgreSQL: itens, hosts, triggers, histórico e *trends*) | Séries temporais multidimensionais por labels (TSDB v2 Prometheus) + logs JSON indexados por stream (Loki TSDB v13) |
| **Monitoramento de rede** | **Excelente:** LLD nativo para SNMP v2c/v3, mapas de topologia e ICMP nativo | Básico via Blackbox (`icmp`/`dns`) ou `snmp_exporter` adicional; não possui mapas nativos equivalentes |
| **Aplicação, logs e SLOs** | Focado em disponibilidade sintética (cenário web); sem PromQL/histogramas nativos nem correlação fluida com logs | **Excelente:** histogramas `p95`, métricas de negócio, PromQL, SLOs/Error Budget e salto de 1 clique de pico HTTP para logs JSON no Loki |
| **Alertas e supressão** | Triggers ricas com **árvore de dependências** entre hosts (evita cascata) | Regras declarativas em YAML (`for:`) + agrupamento e `inhibit_rules` baseadas em labels no Alertmanager |
| **Curva de aprendizado e IaC** | Interface web intuitiva no início; para reprodutibilidade plena em código combina exportação YAML + script de provisionamento via API | Curva inicial maior (YAML + PromQL/LogQL), mas **100% Provisionamento como Código (GitOps)** nativo e reprodutível |
| **Consumo de recursos** *(mediana de 3 amostras `docker stats` em `03/12/2026` sob carga `k6` 10 req/s)* | **4 contêineres** (`postgres`, `zabbix-server`, `zabbix-web`, `telegram-proxy`): **`6,91%` CPU · `286,79 MiB` RAM** | **11 contêineres** (`prometheus`, `alertmanager`, `grafana`, `loki`, `promtail`, 4 exporters, `web-gateway`, `sonda`): **`4,88%` CPU · `456,76 MiB` RAM** (`444,39 MiB` sem `sonda`) |

> **Comando pronto para coletar a tabela de recursos no WSL2:**
> `docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}"`

---

## 6. Recomendação Final à Diretoria da Café Planalto

Nenhuma das ferramentas deve substituir integralmente a outra no ambiente da **Café Planalto**. A arquitetura mais eficiente para produção combina **as duas de forma complementar**:
- **Zabbix 8.0 LTS** como sistema principal de **Infraestrutura e Redes** (roteadores via SNMP + LLD, links WAN via ICMP, mapa topológico de noc e prevenção de tempestade de alertas por dependências físicas).
- **Prometheus + Alertmanager + Grafana + Loki** como plataforma principal de **Observabilidade da Aplicação e Experiência do Usuário** (métricas RED e de Negócio, latência real `p95`, *SLOs / Error Budget*, sondas ponta a ponta na Filial e correlação imediata de erros 5xx com logs JSON estruturados).
