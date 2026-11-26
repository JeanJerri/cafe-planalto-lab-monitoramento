# B5 — Grafana Provisionado como Código, USE, RED, Negócio e SLOs (Do Zero)

Aqui você entende por que nossos painéis já nascem prontos sem clicar na interface e como ler cada um dos **4 dashboards** (incluindo **SLOs e Orçamento de Erro**).

> **Para abrir no navegador e executar o roteiro de testes**, consulte [`docs/Guia_Execucao_e_Testes.md`](../../Guia_Execucao_e_Testes.md).

---

## 1. Provisionamento como Código (Por que NÃO criamos gráficos clicando?)

### 1) Por que isso existe?
O enunciado da disciplina é bem rígido: *"O que foi feito só clicando na interface e não está versionado vale metade."* Se você montar um painel lindo clicando na tela e destruir o contêiner do Grafana, tudo some!

### 2) Como funciona e onde está no projeto?
- [`datasources.yml`](../../../integrante_B/observability/grafana/provisioning/datasources/datasources.yml): cadastra automaticamente as duas fontes de dados (**Prometheus** `uid: prometheus` e **Loki** `uid: loki`) assim que o Grafana liga.
- [`dashboards.yml`](../../../integrante_B/observability/grafana/provisioning/dashboards/dashboards.yml): manda o Grafana ler todos os `.json` dentro de `/etc/grafana/dashboards`.
- [`Dockerfile`](../../../integrante_B/observability/grafana/Dockerfile): copia `provisioning/` e `dashboards/` para `/etc/grafana/...` (**fora** de `/var/lib/grafana`, garantindo que o volume persistente nunca esconda atualizações dos JSONs!).

### 3) Valide em 10 segundos + "E se eu apagasse o volume do Grafana?"
Mesmo que você rode `docker compose down -v` apagando todos os dados salvos, ao subir de novo todos os 4 dashboards aparecem na pasta **"Cafe Planalto"** sem você digitar nada!

---

## 2. Os 4 Dashboards Explicados sem Mistério

### Dashboard 1 — `01 - Infraestrutura (Metodo USE)` (Requisito P4)
Criado por Brendan Gregg para olhar **recursos de máquina/rede** (CPU, memória, conexões, interface de rede):
- **U (*Utilization* — Uso):** % de CPU e RAM do host e de cada contêiner (`node_exporter` + `cAdvisor`).
- **S (*Saturation* — Saturação/Fila):** *Load Average*, conexões ativas/em espera do Nginx e conexões do PostgreSQL.
- **E (*Errors* — Erros):** erros na placa de rede, mais status `up` dos alvos e `probe_success` / duração das sondas Blackbox na Filial.

### Dashboard 2 — `02 - Aplicacao (Metodo RED)` + Correlação (Requisitos P4 e O2)
Focado no que o **serviço/API** entrega:
- **R (*Rate* — Taxa):** requisições por segundo por rota (`/produtos`, `/pedidos`, `/health`).
- **E (*Errors* — Erros):** porcentagem de HTTP `5xx` (com **Data Link de 1 clique** levando direto aos logs no Loki!).
- **D (*Duration* — Duração):** latências **`p50`**, **`p95`** e **`p99`** em ms com linha vermelha marcando a meta de `300 ms`.
- Painel extra mostrando `db_pool_conexoes_em_uso`, `pg_up` e os **logs de erro do Loki** embaixo.

### Dashboard 3 — `03 - Negocio (Pedidos e Faturamento)` (Requisito P4)
Traduz técnica em **dinheiro da empresa** (o que a diretoria da Café Planalto quer ver):
- **Pedidos por minuto** (`rate(pedidos_criados_total[1m]) * 60`)
- **Faturamento por minuto** (`rate(pedidos_valor_reais_total[1m]) * 60`)
- **Total acumulado**, **Ticket Médio** e comparação entre visitas ao catálogo (`GET /produtos`) e compras confirmadas (`POST /pedidos`).

---

## 3. Dashboard 4 — SLI, SLO e Orçamento de Erro (*Error Budget*) (Requisito O3)

### 1) As 3 siglas explicadas com um exemplo de 1.000 pedidos
- **SLI (*Indicator* — o termômetro):** o que medimos agora (ex.: *"99,8% dos pedidos deram certo e p95 está em 12 ms"*).
- **SLO (*Objective* — a meta combinada):** o contrato de qualidade da loja. Definimos os 2 SLOs sugeridos no roteiro:
  1. **Disponibilidade >= `99,5%`** (requisições `/produtos` e `/pedidos` sem erro `5xx`).
  2. **Latência `p95 < 300 ms`** (pelo menos `95%` das requisições respondidas no bucket `le="0.3"`).
- **Orçamento de Erro (*Error Budget* — a folga que podemos gastar):** é `100% - SLO`.
  - Na disponibilidade de `99,5%`, a folga é **`0,5%`**. Em **1.000 pedidos**, você pode falhar no máximo **5 pedidos**!
  - Se você gastar os 5 erros, o Orçamento de Erro cai para **`0%`** (estourou a meta).
  - Na latência (`95%` abaixo de 300ms), a folga é **`5%`** (até 50 pedidos em 1.000 podem demorar mais que 300ms).

### 2) Por que nosso painel tem o seletor `Janela do SLO ($slo_window)` (`15m`, `1h`, `6h`, `24h`)?
Na vida real, empresas calculam SLO em janelas de **30 dias**. Mas em uma apresentação de **20 minutos** (com 4 minutos de falha ao vivo), uma janela de 30 dias quase não se mexeria!
Usando **`15m`** ou **`1h`** no seletor no topo do dashboard [`04_slos_e_orcamento_de_erro.json`](../../../integrante_B/observability/grafana/dashboards/04_slos_e_orcamento_de_erro.json), quando o professor liga 20% de erro (`taxa_erro=0.2`) ou `800ms` de lentidão (`latencia_ms=800`), você enxerga **ao vivo** o ponteiro do **Orçamento de Erro Restante** despencar para `0%` (vermelho)!

---

## 4. Simulado Rápido (Arguição)
1. **Qual a diferença entre os métodos USE e RED?**
   > **USE** (*Utilization, Saturation, Errors*) mede recursos físicos/virtuais (CPU, RAM, disco, rede, conexões). **RED** (*Rate, Errors, Duration*) mede o serviço visto por quem o chama (req/s, taxa de falhas e latência).
2. **Qual a diferença entre SLI, SLO e Error Budget?**
   > **SLI** é a métrica medida (ex.: 99,7% de sucesso). **SLO** é a meta alvo (ex.: 99,5%). **Error Budget** é a margem tolerável de falha (`100% - 99,5% = 0,5%`); quando a Falha 6 (`taxa_erro=0.2`) é ligada, esse orçamento queima rapidamente.
3. **Por que usamos `le="0.3"` no SLO de latência?**
   > Porque a API cria um bucket exato em `0.3` segundos (300 ms), permitindo contar exatamente qual fração das requisições foi atendida abaixo do SLO de 300 ms.
