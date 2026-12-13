# Café Planalto — Aplicação 3 Camadas, Carga e Observabilidade (Integrante B)

Stack do Integrante B para a loja virtual **Café Planalto**, integrada ao Containerlab e à pilha Zabbix via [`docker-compose.integracao.yml`](docker-compose.integracao.yml) e orquestrada pela raiz do repositório (`make up` / `make verify` / `make test`).

## Estrutura de Pastas

- [`api/`](api): API REST em Python + FastAPI (catálogo, pedidos, `/health`, `/metrics` Prometheus, `/admin/caos`, logs JSON e pool PostgreSQL resiliente).
- [`web/`](web): Proxy reverso Nginx (`loja.cafeplanalto.lab`), página HTML autocontida da loja e endpoint `stub_status` (`:8080/nginx_status`).
- [`db/`](db): Banco PostgreSQL 16 (`postgres:16-alpine` + `iproute2`) com [`init.sql`](db/init.sql).
- [`loadgen/`](loadgen): Gerador de carga contínuo em `k6` (`cliente-carga` na filial a `~10 req/s`).
- [`observability/`](observability):
  - [`blackbox/`](observability/blackbox): Blackbox Exporter (`http_2xx`, `dns_cafeplanalto`, `icmp`) na filial (`172.20.20.30`).
  - [`prometheus/`](observability/prometheus): [`prometheus.clab.yml`](observability/prometheus/prometheus.clab.yml) (100% nas redes de dados `172.20.x.x` / `10.0.0.x`) e [`rules/alerts.yml`](observability/prometheus/rules/alerts.yml) com retenção `7d`.
  - [`alertmanager/`](observability/alertmanager): template SMTP (`alertmanager.yml.tmpl`) com agrupamento, `inhibit_rules` e `send_resolved: true`.
  - [`loki/`](observability/loki) e [`promtail/`](observability/promtail): coleta de logs JSON via `/var/run/docker.sock` e armazenamento TSDB v13 (`7d`).
  - [`grafana/`](observability/grafana): datasources e 4 dashboards JSON provisionados com bind-mount (`01_infraestrutura_use`, `02_aplicacao_red_e_logs` com p95 interno e p95 das sondas WAN HTTP + salto 1-clique para Loki, `03_negocio` e `04_slos`).
  - [`web-gateway/`](observability/web-gateway): proxy Nginx na `macvlan` expondo a loja localmente em `127.0.0.1:8088` e `stub_status` em `127.0.0.1:8089`.
  - [`tests/`](observability/tests): suíte automatizada `pytest` validando configurações e dashboards.

## Uso

Consulte os pré-requisitos (`.env` SMTP + `socat`) e os comandos das tarefas do novo barema em [`../docs/Guia_Execucao_e_Testes.md`](../docs/Guia_Execucao_e_Testes.md) e [`../docs/Roteiro_Apresentacao_e_Evidencias.md`](../docs/Roteiro_Apresentacao_e_Evidencias.md).
