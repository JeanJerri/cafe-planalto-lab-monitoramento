# B4 — Logs Estruturados no Loki e Correlação de 1 Clique (Do Zero)

Este módulo explica como os textos que a API e o Nginx imprimem viram **logs pesquisáveis no Grafana Loki** e como ligamos um pico de erro no gráfico diretamente aos logs daquele exato segundo (**Requisitos O1 e O2**).

> **Para subir e testar passo a passo no WSL2**, consulte [`docs/Guia_Execucao_e_Testes.md`](../../Guia_Execucao_e_Testes.md).

---

## 1. Métricas vs. Logs — Por que precisamos dos dois?

### 1) Por que isso existe?
Imagine que o boletim escolar da loja diz: *"Às 14h20, 20% dos pedidos deram erro 500."* Isso é uma **métrica** (barata para guardar, ótima para desenhar gráficos e disparar alertas).
Mas a métrica **não diz qual café falhou, qual cliente foi afetado nem qual foi o erro técnico**! Quem responde isso são os **logs** (o registro detalhado linha a linha de cada evento).

| Sinal | O que responde | Exemplo na Café Planalto |
| --- | --- | --- |
| **Métrica (Prometheus)** | *"Quando piorou e quanto?"* | `taxa_erro = 20%` às `14:20` |
| **Log (Loki)** | *"O que exatamente aconteceu nessa requisição?"* | `{"rota": "/pedidos", "status": 500, "pedido_id": 42, "trace_id": "abc"}` |

---

## 2. Como os logs saem da API até o Grafana (`stdout` → Promtail → Loki)

### 1) Por que imprimimos JSON no terminal (`stdout`) em vez de gravar arquivo `.log`?
Contêineres Docker são descartáveis: se você recria o contêiner `api`, qualquer arquivo salvo dentro dele some. Por isso, a nossa API ([`logging_json.py`](../../../integrante_B/api/src/logging_json.py)) e o Nginx ([`nginx.conf`](../../../integrante_B/web/nginx.conf)) apenas imprimem **1 linha JSON por requisição na saída padrão (`stdout`)**.

### 2) Como funciona o caminho completo (`Promtail` + `/var/run/docker.sock`)?
```text
  [api] e [web] imprimem JSON no stdout
                 │
                 ▼  (Docker captura automaticamente)
  [promtail] lê via /var/run/docker.sock
                 │  adiciona etiqueta service="api" / "web" / "db"
                 ▼  HTTP POST :3100/loki/api/v1/push
  [loki] guarda no índice TSDB v13 (retenção 7 dias)
                 │
                 ▼  LogQL no Grafana
  Você filtra erros com 1 clique no painel!
```

### 3) Onde está no projeto?
- [`integrante_B/observability/promtail/promtail-config.yml`](../../../integrante_B/observability/promtail/promtail-config.yml): usa `docker_sd_configs` conectado em `/var/run/docker.sock` (funciona idêntico no WSL2 e no Linux nativo!). O `relabel_configs` pega apenas contêineres `cafeplanalto-dev-*` ou `clab-cafeplanalto-*` e extrai o rótulo limpo **`service`** (`api`, `web`, `db`, `dns`...).
- [`integrante_B/observability/loki/loki-config.yml`](../../../integrante_B/observability/loki/loki-config.yml): configura o armazenamento `tsdb` (`schema: v13`) com retenção automática de **7 dias (`168h`)** para não lotar o disco/RAM.

### 4) Valide em 10 segundos + "E se eu tirasse isso?"
No Grafana (`http://127.0.0.1:3000` → menu **Explore** → datasource **Loki**), rode:
```logql
{service="api"} | json | status >= 500
```
**Se o Promtail parar:** a loja continua funcionando e os gráficos numéricos do Prometheus continuam subindo, mas a tela de logs no Grafana para de receber novas linhas (fica cega para a causa raiz).

---

## 3. Consultas LogQL essenciais (para testar e mostrar ao professor)

O Loki indexa apenas **etiquetas leves** (`service`, `container`, `stream`) e deixa você filtrar campos internos do JSON na hora da busca usando `| json`:

1. **Todos os logs da API:**
   ```logql
   {service="api"}
   ```
2. **Apenas erros 5xx da API (Requisito O1 — Falhas 4 e 6):**
   ```logql
   {service="api"} | json | status >= 500
   ```
3. **Requisições lentas acima de 500ms (Falha 5):**
   ```logql
   {service="api"} | json | duracao_ms > 500
   ```
4. **Rastrear um pedido específico pelo `trace_id` atravessando Nginx e API:**
   ```logql
   {service=~"web|api"} | json | trace_id != ""
   ```

---

## 4. Correlação de 1 Clique: Do Gráfico de Erros aos Logs (Requisito O2)

### Por que isso existe?
Na hora de uma falha ao vivo (você terá só **4 minutos** na apresentação!), ficar copiando o horário do gráfico de erros e digitando filtro manual no Loki desperdiça tempo.

### Como funciona no nosso Dashboard `02 - Aplicacao (Metodo RED)`?
1. Em [`02_aplicacao_red_e_logs.json`](../../../integrante_B/observability/grafana/dashboards/02_aplicacao_red_e_logs.json), o painel **"Errors — Taxa de Erros 5xx (%)"** tem **`dataLinks`** configurados apontando para `/explore` no datasource **`loki`** usando as variáveis `${__from}` e `${__to}` do Grafana.
2. Quando você clica em um ponto do pico de erros e escolhe **"Abrir logs de erro da API no Loki (este intervalo)"**, o Grafana abre automaticamente o Loki filtrado em `{service="api"} | json | status >= 500` **exatamente na janela de tempo daquele pico**!
3. Além disso, logo abaixo no mesmo dashboard já existe um painel de **Logs da API** sincronizado com o mesmo intervalo de tempo.

---

## 5. Simulado Rápido (Arguição)
1. **Por que o Loki não indexa `pedido_id` ou `mensagem` inteira como label?**
   > Pelo mesmo motivo da baixa cardinalidade do Prometheus: valores únicos infinitos como labels explodem o índice em memória. No Loki indexamos só `service` e `container`, e filtramos `status`, `duracao_ms` ou `pedido_id` em tempo de leitura com `| json`.
2. **Por que coletar via `/var/run/docker.sock` em vez de ler `/var/lib/docker/containers` direto?**
   > Porque no WSL2 (e entre versões diferentes do Docker) o caminho físico dos logs no host pode mudar, enquanto o socket do Docker funciona de forma idêntica tanto no WSL2 quanto no Linux nativo.
