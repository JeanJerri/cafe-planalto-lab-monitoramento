# B4 — Logs Estruturados no Loki e Correlação de 1 Clique

Este módulo explica como os eventos da API e do Nginx chegam ao **Grafana Loki** e como saltamos em **1 clique** de um pico de erros 500 no gráfico para os logs daquela requisição (**Requisitos O1 e O2**, aplicados nas **Tarefas 3 e 4**).

---

## 1. Métricas vs. Logs — Por que precisamos dos dois?

| Sinal | O que responde | Exemplo na Café Planalto |
| --- | --- | --- |
| **Métrica (Prometheus)** | *"Quando piorou e qual a proporção?"* | `taxa_erro = 20%` (dispara `TaxaDeErros5xxAlta`) |
| **Log (Loki)** | *"Qual requisição falhou, com qual `status` e qual erro?"* | `{"rota": "/pedidos", "status": 500, "duracao_ms": 1.4, "trace_id": "abc"}` |

---

## 2. Caminho dos Logs (`stdout` → Promtail → Loki)

### 1) Por que `stdout` em JSON?
Contêineres Docker são descartáveis. Em vez de gravar arquivos dentro do contêiner, [`logging_json.py`](../../../integrante_B/api/src/logging_json.py) (API) e [`nginx.conf`](../../../integrante_B/web/nginx.conf) (Nginx) emitem **1 linha JSON por requisição na saída padrão (`stdout`)**.

### 2) Fluxo até o Grafana
```text
  [clab-cafeplanalto-api] e [clab-cafeplanalto-web] imprimem JSON no stdout
                 │
                 ▼  (Docker captura automaticamente)
  [promtail] lê via /var/run/docker.sock
                 │  extrai label service="api" / "web" / "db"
                 ▼  HTTP POST :3100/loki/api/v1/push
  [loki] armazena no índice TSDB v13 (retenção 7 dias)
                 │
                 ▼  LogQL no Grafana (painel integrado + Explore 1-clique)
```

### 3) Onde está no projeto?
- [`integrante_B/observability/promtail/promtail-config.yml`](../../../integrante_B/observability/promtail/promtail-config.yml): usa `docker_sd_configs` conectado em `/var/run/docker.sock` (portável entre WSL2 e Linux nativo) e extrai o label limpo `service` dos contêineres `clab-cafeplanalto-*`.
- [`integrante_B/observability/loki/loki-config.yml`](../../../integrante_B/observability/loki/loki-config.yml): usa `schema: v13` (`tsdb`) com retenção de **7 dias (`168h`)**.

### 4) Valide em 10 segundos + "E se eu tirasse isso?"
No Grafana (`http://127.0.0.1:3000` → **Explore** → datasource **Loki**), execute:
```logql
{service="api"} | json | status >= 500
```
Sem o Promtail, os gráficos numéricos do Prometheus continuariam funcionando, mas os painéis e consultas de causa raiz nos logs ficariam vazios.

---

## 3. Consultas LogQL Essenciais

1. **Todos os logs da API em tempo real:**
   ```logql
   {service="api"} | json
   ```
2. **Apenas erros HTTP 500 da Tarefa 3 (`POST /admin/caos taxa_erro=0.2`):**
   ```logql
   {service="api"} | json | status == 500
   ```
3. **Erros 500 e 503 (Tarefa 3 + Tarefa 4 com banco parado):**
   ```logql
   {service="api"} | json | status >= 500
   ```
4. **Rastrear um pedido pelo `trace_id` entre Nginx e API:**
   ```logql
   {service=~"web|api"} | json | trace_id != ""
   ```

---

## 4. Correlação de 1 Clique: Do Gráfico de Erros aos Logs (Tarefa 3 / O2)

No vídeo gravado de até **10 minutos**, o salto direto economiza tempo e comprova **O2**:
1. Em [`02_aplicacao_red_e_logs.json`](../../../integrante_B/observability/grafana/dashboards/02_aplicacao_red_e_logs.json), o painel **"Errors — Taxa de Erros 5xx (%)"** define **`dataLinks`** apontando para `/explore` no datasource **`loki`** com `${__from}` e `${__to}`.
2. Ao clicar em qualquer pico do gráfico de erros e escolher **"Abrir logs HTTP 500 da API no Loki (este intervalo)"** (ou **"Abrir logs de erro (>= 500)"**), o Grafana abre o *Explore* exatamente na janela clicada exibindo os logs JSON com `status: 500` e `trace_id`.
3. Abaixo no mesmo dashboard, há ainda dois painéis de logs lado a lado: **Logs Recentes da API** (`{service="api"} | json`) e **Logs de Erro 5xx da API** (`{service="api"} | json | status >= 500`, preenchido ao vivo nas Tarefas 3 e 4).
