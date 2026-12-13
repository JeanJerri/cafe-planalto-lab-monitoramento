# B1 — Aplicação em 3 Camadas: Nginx, API FastAPI e PostgreSQL

Este módulo explica a arquitetura da loja virtual **Café Planalto** seguindo o caminho completo de um clique no botão **"Fazer Pedido"** (`http://127.0.0.1:8088`).

---

## 1. O Básico: Cliente, Servidor, HTTP, JSON e Raio-X

Toda comunicação HTTP entre o navegador (ou `cliente-carga`) e a loja envolve 4 elementos:
1. **IP + Porta:** onde cada camada atende (Nginx na porta `80`, API FastAPI na porta `8000`, PostgreSQL na porta `5432`).
2. **Método (verbo):**
   - **`GET`:** consulta/leitura (`GET /produtos`, `GET /health`, `GET /metrics`).
   - **`POST`:** criação ou configuração (`POST /pedidos`, `POST /admin/caos`).
3. **Status Code:**
   - **`200 OK`:** requisição atendida com sucesso (ou `/health` com PostgreSQL ativo).
   - **`201 Created`:** novo pedido gravado no PostgreSQL (comprovado na **Tarefa 1**).
   - **`404 Not Found`:** recurso inexistente (ex.: `produto_id` inválido).
   - **`500 Internal Server Error`:** exceção simulada dentro da API (`taxa_erro=0.2` na **Tarefa 3**).
   - **`503 Service Unavailable`:** API viva, mas PostgreSQL inacessível (`docker stop clab-cafeplanalto-db` na **Tarefa 4**).
4. **JSON:** formato estruturado `"chave": valor` usado nos corpos de pedido e nos logs.

### Veja funcionando em 10 segundos
1. Abra **`http://127.0.0.1:8088`**.
2. Clique para comprar qualquer café e abra a aba **"Laboratório de Caos & Raio-X HTTP"**: ali ficam visíveis o método, o status (`201`), o tempo em `ms`, o **`X-Trace-Id`** e o JSON devolvido pela API.

---

## 2. Docker e por que instalamos `iproute2`

- **VM vs. Contêiner Docker:** contêineres compartilham o kernel Linux do host e sobem em segundos consumindo poucos MB.
- **Por que `iproute2` está nos Dockerfiles (`web`, `api`, `db`, `loadgen`)?** Imagens enxutas (`alpine`, `python:slim`) não trazem o comando `ip`. O Containerlab precisa dele para executar `ip addr add` e `ip route add` dentro dos nós na topologia integrada.

---

## 3. Arquitetura em 3 Camadas (`web → api → db`)

```text
  Navegador / Filial (172.20.20.20)
         │  HTTP :80 (loja.cafeplanalto.lab)
         ▼
  [1] WEB — Nginx (172.20.10.20)  ── Front-end + Proxy Reverso
         │  Entrega index.html no "/", repassa /produtos e /pedidos, injeta X-Trace-Id
         ▼  HTTP :8000
  [2] API — FastAPI + Uvicorn (172.20.10.21)  ── Back-end
         │  Regras da loja, métricas Prometheus, logs JSON e /admin/caos
         ▼  TCP :5432
  [3] DB — PostgreSQL (172.20.10.22)  ── Banco de Dados
            Armazena produtos e pedidos com persistência
```

### Camada 1: `web` — Front-end + Proxy Reverso Nginx ([`integrante_B/web/`](../../../integrante_B/web/))
- Na porta `80`, entrega o front-end autocontido ([`index.html`](../../../integrante_B/web/html/index.html)) em `/` e encaminha `/produtos`, `/pedidos`, `/health`, `/metrics` e `/admin/caos` para `172.20.10.21:8000` ([`default.conf.template`](../../../integrante_B/web/templates/default.conf.template)).
- Carimba o cabeçalho **`X-Trace-Id`** em cada requisição e expõe `stub_status` na porta `8080/nginx_status` (visível via `web-gateway` em `http://127.0.0.1:8089/nginx_status`).

### Camada 2: `api` — Back-end FastAPI ([`integrante_B/api/`](../../../integrante_B/api/))
- **FastAPI** define as rotas; **Pydantic** ([`models.py`](../../../integrante_B/api/src/models.py)) valida payloads; **Uvicorn** atende conexões concorrentes.
- **`observability_and_chaos_middleware` ([`main.py`](../../../integrante_B/api/src/main.py)):** mede duração da requisição, aplica injeção de caos configurada em `/admin/caos` (aceita JSON, query string e form-urlencoded), incrementa os contadores/histogramas Prometheus e emite 1 linha de log JSON no `stdout` (incluindo `trace_id` e `duracao_ms`).

### Camada 3: `db` — PostgreSQL ([`integrante_B/db/`](../../../integrante_B/db/))
- [`init.sql`](../../../integrante_B/db/init.sql) cria as tabelas `produtos` e `pedidos` com os 5 cafés iniciais.
- **Pool resiliente ([`repository.py`](../../../integrante_B/api/src/repository.py)):** configurado com `pool_timeout=3.0s` e `ConnectionPool.check_connection`. Na **Tarefa 4** (`sudo docker stop clab-cafeplanalto-db`), a API devolve **`HTTP 503`** rapidamente em `/health` sem travar e, após `sudo bash scripts/caos.sh restore t4`, reconecta automaticamente retornando **`HTTP 200`** sem precisar reiniciar a API.

---

## 4. Métricas, Baixa Cardinalidade e Rotas Imunes ao Caos

### 4.1 Os 3 tipos de métricas em [`metrics.py`](../../../integrante_B/api/src/metrics.py)
| Tipo | Analogia | Nossa métrica | Para que serve |
| --- | --- | --- | --- |
| **`Counter`** | Hodômetro (só sobe) | `http_requests_total`, `pedidos_criados_total`, `pedidos_valor_reais_total` | Taxa de requisições, taxa de 5xx (`rate()`) e faturamento. |
| **`Histogram`** | Baldes de duração | `http_request_duration_seconds` (com bucket `0.3s`) | Calcular **`p95`** interno da API sem mascarar *outliers* pela média. |
| **`Gauge`** | Velocímetro (sobe/desce) | `db_pool_conexoes_em_uso` | Conexões simultâneas do pool em uso no instante. |

### 4.2 Por que `pedido_id` e `trace_id` NÃO são labels no Prometheus?
Cada combinação única de labels cria uma nova série temporal na RAM do Prometheus (*explosão de cardinalidade*). Identificadores únicos ficam exclusivamente nos **logs JSON** coletados pelo Loki, enquanto o Prometheus usa apenas labels limitados (`rota`, `metodo`, `status`).

### 4.3 Por que `/health`, `/metrics` e `/admin/caos` são imunes ao caos ([`chaos.py`](../../../integrante_B/api/src/chaos.py))?
1. **`/admin/caos`:** garante que sempre seja possível desligar a injeção de erro (`taxa_erro=0.0` na **Tarefa 3**).
2. **`/metrics`:** mantém o Prometheus raspando normalmente para enxergar a taxa de erros subindo e caindo.
3. **`/health`:** testa diretamente a saúde do PostgreSQL (`200` com DB ativo, `503` com DB parado na **Tarefa 4**), diferenciando falha de API vs. falha de banco.
