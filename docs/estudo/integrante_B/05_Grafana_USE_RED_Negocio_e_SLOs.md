# B5 — Grafana Provisionado como Código, USE, RED, Negócio e SLOs

Este módulo explica como os **4 dashboards JSON** são carregados automaticamente sem cliques manuais e como interpretar cada painel — com foco especial na separação entre `p95` interno da Matriz e `p95` visto pela Filial na **Tarefa 5**.

---

## 1. Provisionamento como Código (Por que NÃO criamos painéis clicando?)

Pelas regras do trabalho, configuração feita apenas clicando na interface e não versionada no Git vale metade.
- [`datasources.yml`](../../../integrante_B/observability/grafana/provisioning/datasources/datasources.yml): cadastra **Prometheus** (`uid: prometheus`) e **Loki** (`uid: loki`).
- [`dashboards.yml`](../../../integrante_B/observability/grafana/provisioning/dashboards/dashboards.yml): aponta para `/etc/grafana/dashboards` na pasta **"Cafe Planalto"**.
- [`Dockerfile`](../../../integrante_B/observability/grafana/Dockerfile) e [`docker-compose.integracao.yml`](../../../integrante_B/docker-compose.integracao.yml): além de embutir na imagem, os diretórios `provisioning/` e `dashboards/` são montados como bind-mount *read-only* no container Grafana, garantindo que `make down && make up` sempre carregue a versão mais recente dos JSONs sem exigir `--build`.

---

## 2. Os 4 Dashboards Explicados

### Dashboard 1 — `01 - Infraestrutura (Metodo USE) e Sondas` (Requisito P4)
Baseado no método **USE** de Brendan Gregg:
- **U (*Utilization*):** % de CPU e RAM do host (`node_exporter`) e por contêiner (`cAdvisor`).
- **S (*Saturation*):** *Load Average*, conexões ativas/em espera do Nginx e conexões do PostgreSQL.
- **E (*Errors*):** erros de interface de rede do host, além de `probe_success` e duração + **`p95` HTTP (1m)** das sondas Blackbox na Filial.

### Dashboard 2 — `02 - Aplicacao (Metodo RED) e Correlacao com Logs` (Requisitos P4, O1, O2 + Tarefas 3, 4 e 5)
Atualizado com `refresh: "5s"` para resposta rápida durante a gravação:
- **R (*Rate*):** requisições por segundo por rota (evidenciando os ~10 req/s do `cliente-carga` exigidos na **Tarefa 3**).
- **E (*Errors*):** taxa de erros `5xx` em janela `[30s]` com **Data Links de 1 clique** para `{service="api"} | json | status == 500` e `status >= 500` no Loki.
- **D (*Duration*) em dois painéis complementares (chave da Tarefa 5):**
  1. **`Duration (Matriz) — Latencia Interna da API p50/p95/p99 (ms)`:** `histogram_quantile(0.95, ...)` medindo o tempo de resposta da API dentro da Matriz.
  2. **`Duration (Filial via WAN) — Latencia p95 da Loja nas Sondas HTTP (ms)`:** `quantile_over_time(0.95, probe_duration_seconds{job="blackbox_http"}[1m]) * 1000` (mais a série atual `probe_duration_seconds * 1000`). Quando aplicamos `tc netem delay 300ms loss 5%` no `r-filial` (**Tarefa 5**), esse painel dispara para `~900–1900 ms` enquanto `Duration (Matriz)` permanece baixo — provando que o problema está na WAN.
- **Dependências & Logs:** status HTTP por código (`200`, `201`, `500`, `503`), `db_pool_conexoes_em_uso`, `pg_up` e os 2 painéis de logs do Loki (ao vivo e erros `>= 500`).

### Dashboard 3 — `03 - Negocio (Pedidos e Faturamento)` (Requisito P4)
- **Pedidos por minuto**, **faturamento por minuto (R$)**, totais acumulados, ticket médio e proporção catálogo (`GET /produtos`) vs. compras (`POST /pedidos`).

---

## 3. Dashboard 4 — SLI, SLO e Orçamento de Erro (*Error Budget*) (Requisito O3)

- **SLI (*Indicator*):** métrica observada (disponibilidade sem 5xx e fração de requisições `<= 300ms`).
- **SLO (*Objective*):**
  1. **Disponibilidade `>= 99,5%`** (folga / *Error Budget* de **`0,5%`**).
  2. **Latência `>= 95% <= 300 ms`** usando o bucket exato `le="0.3"` (folga / *Error Budget* de **`5%`**).
- **Seletor `Janela do SLO ($slo_window)` (`15m`, `1h`, `6h`, `24h`):** permite visualizar rapidamente a queima do *Error Budget* em testes curtos (como na **Tarefa 3**, em que 20% de erros 500 consomem o orçamento de `0,5%` imediatamente).
