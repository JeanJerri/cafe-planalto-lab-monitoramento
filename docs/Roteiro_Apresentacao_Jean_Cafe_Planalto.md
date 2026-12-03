# Café Planalto: apresentação do Jean

**Roteiro de fala, navegação e demonstração**

Use as falas sugeridas durante o ensaio. As instruções, comandos, resultados esperados e observações servem de apoio; não precisam ser lidos ao professor.

Plano principal: sete minutos contínuos da Lívia (0:00-7:00) e sete minutos contínuos seus (7:00-14:00), conforme o acordo da dupla para evitar trocas excessivas. Caso o professor prefira o recorte rígido do enunciado (3 min Arquitetura, 3 min Infraestrutura, 4 min Zabbix e 4 min Prometheus/Grafana), use o Plano B da seção 7. Os seis minutos finais são conduzidos pelo professor.

| Quando | Sua atuação |
| --- | --- |
| 0:00-7:00 | Lívia apresenta arquitetura, rede, infraestrutura e Zabbix; você acompanha com o terminal e as abas da Parte B prontos. |
| 7:00-8:30 | Demonstrar a loja em 3 camadas, pedido na interface e pela filial (POST 201), /metrics, logs JSON e carga contínua k6. |
| 8:30-10:30 | Mostrar Prometheus (10/10 jobs e 13 alvos UP), Exporters na macvlan, sondas Blackbox na filial e Alertmanager (inibições + SMTP). |
| 10:30-14:00 | Apresentar os 4 dashboards JSON no Grafana: USE, RED + Loki com salto em 1 clique, Negócio e 2 SLOs com Error Budget. |
| 14:00-18:00 | Liderar o diagnóstico nas falhas de aplicação e banco (4, 5 e 6) e complementar nas falhas de rede/DNS (1, 2, 3, 7) e combinadas. |
| 18:00-20:00 | Responder à arguição individual sobre a Parte A (Containerlab, endereçamento, rotas, SNMP/LLD, Squid e Zabbix). |

### Antes do cronômetro

- Feche o Docker Desktop no Windows para não sobrescrever /var/run/docker.sock e confira no Ubuntu (WSL2) se docker info retorna Ubuntu 24.04.
- Suba e valide o ambiente integrado antes da banca com make up (ou make verify), make caos-status (zero falhas ativas) e make test (22 passed).
- Deixe abertas em ordem no navegador: Loja (:8088 com aba Caos & Raio-X visível), Prometheus Targets (:9090/targets), Prometheus Alerts (:9090/alerts), Alertmanager (:9093), Grafana pasta Cafe Planalto (:3000) e Gmail.
- Deixe o comando de criação de pedido a partir de clab-cafeplanalto-cliente-carga engatilhado no terminal e faça uma passagem prévia completa pelos painéis.
- Alinhamento I3: a reconstrução do zero já foi validada no repositório unificado (make down && make up recria topologia, rotas, observabilidade e provisiona Z1-Z8 via API em cerca de 70s).

Base: repositório integrado Projeto_Final (Makefile, scripts/, integrante_A/ e integrante_B/) validado ao vivo no WSL2.

## 1. Aplicação e instrumentação - 7:00 a 8:30

Lívia encerra o Zabbix perto de 6:45-7:00 e passa a palavra uma única vez para você. Comece na aba da Loja (:8088) e alterne rapidamente para o terminal.

### 7:00-7:35: Mostre a loja em 3 camadas e crie um pedido pela filial - A1

Na tela: Aba 3 (http://127.0.0.1:8088). Aponte o badge Saúde: ok (postgres), a aba Caos & Raio-X e clique em Comprar 1 unidade em um café para mostrar a resposta visual (#ID).

Em seguida, no terminal, execute o POST /pedidos diretamente de dentro do cliente da filial para comprovar que o pedido atravessa r-filial, WAN e r-matriz até a matriz (sem depender apenas do web-gateway local):

```bash
sudo docker exec clab-cafeplanalto-cliente-carga curl -sS -i \
  -X POST http://loja.cafeplanalto.lab/pedidos \
  -H "Content-Type: application/json" \
  -d '{"produto_id":1,"quantidade":1,"cliente":"Filial Ao Vivo"}'
```

Resultado esperado: resposta HTTP/1.1 201 Created com o JSON do pedido criado no PostgreSQL.

**Fala sugerida:** *“A loja funciona em três camadas: Nginx na borda, API FastAPI na lógica de negócio e PostgreSQL na persistência. Além da interface web, este comando parte do cliente na filial, resolve loja.cafeplanalto.lab no CoreDNS, atravessa os dois roteadores e grava um pedido real com retorno 201.”*

| Camada / Nó | Endereço na rede | Papel na Parte B |
| --- | --- | --- |
| Web / API / DB | 172.20.10.20 / .21 / .22 | Nginx (:80), FastAPI (:8000 com /metrics e /admin/caos) e PostgreSQL (:5432). |
| Filial | 172.20.20.20 / .30 | cliente-carga (k6 a ~10 req/s) e sonda Blackbox Exporter (:9115). |
| Gerência B | 172.20.99.20 a .29 | Prometheus (.20), Alertmanager (.21), Grafana (.22), Loki (.23), Exporters (.24-.29) e web-gateway (.27). |
| Acesso Host | 127.0.0.1:8088 | web-gateway encaminha navegador e /metrics para a LAN Serviços passando pelo r-matriz. |

### 7:35-8:10: Comprove métricas Prometheus e logs JSON estruturados - A2

```bash
curl -s http://127.0.0.1:8088/metrics | grep -E \
  "^(http_requests_total|http_request_duration_seconds_bucket|pedidos_|db_pool)" | head -n 12
sudo docker logs --tail 3 clab-cafeplanalto-api
```

Aponte: no /metrics aparecem os contadores http_requests_total, histogramas _bucket, métricas de negócio (pedidos_criados_total, pedidos_valor_reais_total) e pool do banco (db_pool_conexoes_em_uso). Nos logs aparecem timestamp, nivel, rota, status, duracao_ms e trace_id.

**Fala sugerida:** *“Instrumentamos métricas Prometheus e logs JSON estruturados. Repare que não colocamos ID de pedido nem trace_id nos labels das métricas para evitar explosão de cardinalidade; identificadores únicos ficam nos logs JSON para correlação no Loki.”*

### 8:10-8:30: Evidencie a carga contínua na filial - A3

Mostre rapidamente que os contadores pedidos_criados_total e http_requests_total continuam subindo entre duas chamadas ou siga direto para o Prometheus, onde a taxa de ~10 req/s fica visível nos gráficos.

**Fala sugerida:** *“O contêiner cliente-carga roda k6 continuamente a partir da filial gerando cerca de dez requisições por segundo, mantendo métricas e logs alimentados em tempo real.”*

## 2. Prometheus, Blackbox e Alertmanager - 8:30 a 10:30

Mude para as abas do Prometheus e do Alertmanager. Use sempre os nomes reais dos jobs e nunca confunda número de contêineres do Compose com número de targets.

### 8:30-9:10: Targets nas redes de dados e Exporters na macvlan - P1

Na tela: Aba 4 (http://127.0.0.1:9090/targets). Mostre todos os 10 jobs esperados (13 alvos) no estado UP: api, nginx_exporter, postgres_exporter, node_exporter, cadvisor, prometheus, blackbox_exporter, blackbox_http, blackbox_dns e blackbox_icmp.

**Fala sugerida:** *“Aqui estão os dez jobs e treze alvos esperados no estado UP. Nenhum alvo usa a rede administrativa eth0 172.30.0.0/24: toda coleta ocorre pelas redes de dados 172.20.x.x e 10.0.0.x. O nginx-exporter e o postgres-exporter ficam na macvlan de gerência atravessando o r-matriz; assim, se o contêiner do banco cair, o exporter continua no ar reportando pg_up igual a zero.”*

Nota de segurança técnica: no up-integracao.sh garantimos a rota default do Prometheus via 172.20.99.1 (gw_priority) e bloqueamos qualquer coleta fora das redes de dados.

### 9:10-9:45: Sondagem sintética a partir da filial - P2

Na tela: abra /graph rapidamente e consulte probe_success. Mostre as 6 séries retornando 1 a partir da sonda em 172.20.20.30: duas HTTP (/produtos e /health), uma DNS (172.20.10.10:53) e três ICMP (10.0.0.1, 10.0.0.2 e 172.20.10.20).

**Fala sugerida:** *“Diferenciamos coleta de teste sintético: a métrica up mostra se o Prometheus conseguiu raspar o exporter; já probe_success mostra o resultado real da sondagem HTTP, DNS e ICMP executada a partir da filial até a matriz.”*

### 9:45-10:30: Regras de alerta, inibição e notificação SMTP - P3

Na tela: Aba 5 (:9090/alerts) mostrando as 10 regras versionadas em alerts.yml com cláusula for: e severidade, depois Aba 6 (Alertmanager :9093).

**Fala sugerida:** *“Versionamos dez regras de alerta com janela for para evitar ruído momentâneo. No Alertmanager, agrupamos por alerta, serviço e severidade, e aplicamos duas regras de inibição: alertas críticos suprimem warnings do mesmo serviço, e EnlaceWANOuSondaIndisponivel suprime sintomas HTTP, DNS e ICMP derivados. O envio é feito por SMTP para o Gmail com aviso de resolução e DNS externo 8.8.8.8 e 1.1.1.1, funcionando mesmo se o CoreDNS interno cair.”*

## 3. Grafana: dashboards, Loki e SLOs - 10:30 a 14:00

Mude para a Aba 7 (http://127.0.0.1:3000) com a pasta Cafe Planalto aberta. Os 4 dashboards são provisionados automaticamente via arquivos JSON sem cliques manuais.

### 10:30-11:10: Dashboard 01 - Infraestrutura (Método USE) e Sondas - P4

Abra 01 - Infraestrutura (Metodo USE) e Sondas. Aponte CPU, memória e load average do host (node_exporter), uso por contêiner (cAdvisor), conexões de Nginx/PostgreSQL e status/duração das sondas Blackbox.

**Fala sugerida:** *“Todo o Grafana sobe provisionado como código em arquivos JSON. No primeiro painel aplicamos o método USE para utilização, saturação e erros de infraestrutura, junto das conexões do Nginx e PostgreSQL e da latência das sondas.”*

### 11:10-12:15: Dashboard 02 - Aplicação (RED), Loki e salto 1-clique - P4/O1/O2

Abra 02 - Aplicacao (Metodo RED) e Correlacao com Logs. Mostre a taxa (~10 req/s vindos do k6 na filial), a taxa de erros 5xx, o histograma p95 e o painel inferior com os logs JSON no Loki.

Demonstre O2 ao vivo: passe o mouse sobre o painel Errors — Taxa de Erros 5xx (%) e clique no Data Link Abrir logs de erro da API no Loki (este intervalo), abrindo o Explore exatamente no intervalo ativo com {service="api"} | json | status >= 500.

**Fala sugerida:** *“No método RED acompanhamos taxa de requisições, erros 5xx e duração no percentil 95, porque a média esconde picos que já prejudicam os clientes. O Promtail coleta os logs JSON via socket do Docker para o Loki. E com o Data Link do painel de erros saltamos em um clique para os logs filtrados exatamente na janela selecionada.”*

### 12:15-12:55: Dashboard 03 - Negócio (Pedidos e Faturamento) - P4

Abra 03 - Negocio (Pedidos e Faturamento). Aponte pedidos por minuto, faturamento por minuto em reais, ticket médio, totais acumulados e mix entre consultas ao catálogo e compras.

**Fala sugerida:** *“No painel de negócio transformamos as métricas técnicas em visão operacional da loja: pedidos por minuto, faturamento, ticket médio e proporção de leitura versus compra, refletindo tanto o k6 da filial quanto o cenário web do Zabbix e o pedido que criamos há pouco.”*

### 12:55-13:45: Dashboard 04 - SLOs e Orçamento de Erro - O3

Abra 04 - SLOs e Orcamento de Erro. Aponte a variável slo_window (15m, 1h, 6h, 24h) e os dois medidores de SLI e Error Budget restante.

**Fala sugerida:** *“Por fim, definimos dois SLOs objetivos: disponibilidade de 99,5% sem erros 5xx, com orçamento de erro de 0,5%, e latência de 95% das respostas da API em até 300 milissegundos, com orçamento de 5%. No estado saudável os orçamentos ficam próximos de 100%, e veremos eles sendo consumidos ao vivo durante a simulação de falhas.”*

### 13:45-14:00: Encerramento do bloco e prontidão para as falhas

**Fala sugerida:** *“Com as métricas, os logs correlacionados e os SLOs configurados, encerramos a apresentação da observabilidade e ficamos à disposição para os testes de falhas ao vivo.”*

## 4. Acompanhamento da Parte A e atuação conjunta

### Enquanto Lívia apresenta - 0:00 a 7:00

- Acompanhe em silêncio sem disputar mouse ou navegação; deixe Loja (:8088), Prometheus (:9090), Alertmanager (:9093), Grafana (:3000) e Gmail pré-abertos.
- Deixe o comando POST /pedidos dentro de clab-cafeplanalto-cliente-carga pronto no histórico do terminal para disparar em segundos quando ela passar a fala aos 7:00.
- Lembre que o Cenário Web do Zabbix também cria pedidos sintéticos que aparecem nas métricas de negócio — cite isso com naturalidade no painel 03 se o professor notar a variação.

### Protocolo de liderança nas falhas ao vivo (sem ping-pong)

Para manter fluidez, há apenas uma passagem de fala por falha. Nas falhas de rede/DNS (1, 2, 3 e 7), Lívia lidera no Zabbix + terminal de rede e passa 1 vez para você mostrar Prometheus, Grafana e Alertmanager. Nas falhas de banco e aplicação (4, 5 e 6), você lidera primeiro no Prometheus, RED, Loki, SLOs e Alertmanager, e passa 1 vez para Lívia confirmar o impacto no Zabbix.

## 5. Falhas ao vivo - 14:00 a 18:00

O professor sorteia e injeta duas falhas (ou combina duas ao mesmo tempo). Pontuação de cada falha (6 pts): 3 pts para detecção nas duas ferramentas, 2 pts para causa raiz separando sintoma, e 1 pt para recuperação comprovada.

| Falha | O que você mostra e explica |
| --- | --- |
| 1. WAN desligada<br>(Complementa A) | up{job="blackbox_exporter"} vai a 0 e dispara EnlaceWANOuSondaIndisponivel. No Alertmanager, mostre que inhibit_rules suprimem sintomas HTTP/DNS/ICMP e mandam e-mail focado na causa raiz. No 02-RED a taxa da filial cai a zero, mas a matriz (:8088) segue ok — provando zero vazamento pela eth0. |
| 2. Rota removida<br>(Complementa A) | up{job="blackbox_exporter"} e blackbox_http falham porque o pacote não retorna do r-matriz para 172.20.20.30. Diferencie da Falha 1 junto com Lívia: lá eth1 caía via SNMP; aqui eth1 segue UP e o bloqueio está na tabela de rotas do r-matriz. |
| 3. Latência e perda<br>(Complementa A) | probe_duration_seconds{job="blackbox_http"} sobe acima de 0.3s e dispara LatenciaAltaSondaHTTP. Prova decisiva no Loki/02-RED: duracao_ms interno da API segue baixo (<20ms), provando que a lentidão está na WAN (netem) e não no código Python nem no PostgreSQL. |
| 4. Banco parado<br>(Líder: Você -> A) | postgres_exporter na macvlan (.29) reporta pg_up == 0 e dispara BancoPostgreSQLFora + LojaIndisponivelHTTP (/health retorna 503). No 02-RED explodem erros 5xx; use o salto 1-clique para o Loki e mostre logs JSON com status 503 e falha de conexão ao PostgreSQL. |
| 5. API lenta (800ms)<br>(Líder: Você -> A) | No 02-RED, p95 dispara acima de 0.8s (dispara LatenciaP95AcimaDoSLO); no 04-SLOs o Error Budget de latência despenca enquanto pg_up == 1 e /health segue 200 OK. No Loki, duracao_ms interno passa de 800ms (oposto da Falha 3, onde duracao_ms ficava baixo). |
| 6. Erros 500 (20%)<br>(Líder: Você -> A) | TaxaDeErros5xxAlta (>5% por 20s) entra em FIRING e notifica por e-mail. No 02-RED erros sobem a ~20%; clique no Data Link para abrir no Loki linhas status >= 500 com trace_id. No 04-SLOs o Error Budget de disponibilidade cai a 0%, com pg_up == 1 e /health 200 OK. |
| 7. DNS parado<br>(Complementa A) | probe_success{job="blackbox_dns"} cai a 0 (DNSInternoFalhando) e blackbox_http falha ao resolver loja.cafeplanalto.lab. Prova de causa raiz: acesso direto por IP (172.20.10.20/health e exporters) continua UP/200 OK, e o Alertmanager envia Gmail usando dns [8.8.8.8, 1.1.1.1]. |

### Cenário extra: falha combinada (ex.: Falha 2 + Falha 4)

Se o professor injetar duas falhas juntas, separe por camadas sem misturar diagnósticos: Lívia fecha a rede de baixo para cima (SNMP eth1 UP + ICMP falhando + r-matriz ip route sem 172.20.20.0/24 -> Falha 2) e você isola a matriz localmente (:8088/health retornando 503 + pg_up == 0 + logs de conexão PostgreSQL no Loki -> Falha 4).

### Como narrar sem antecipar a conclusão

*“O Prometheus e o Grafana estão apontando este sintoma agora. Vou conferir a última coleta, cruzar os logs internos no Loki com as sondas da filial e alinhar com o Zabbix da Lívia para isolar exatamente a causa raiz.”*

### Como confirmar a recuperação

Confirme sempre três evidências após restaurar: execução correta do restore, requisições e sondas voltando ao verde, e nova coleta fechando o alerta com notificação [RESOLVED] no Alertmanager/Gmail. Atualizar o navegador (F5) sozinho não força nova coleta, e não prometa um tempo fixo em segundos pois janelas for: e rate() governam a transição.

Atenção na restauração: prefira sempre sudo bash scripts/caos.sh restore <N>. Se o professor usar apenas docker start em db ou dns (Falhas 4 e 7), o contêiner volta sem eth1 e sem zabbix_agent2; e na Falha 1, subir eth1 sem restaurar rotas apaga as rotas dependentes — o caos.sh restore já corrige tudo automaticamente.

## 6. Preparação e comandos de apoio

### Subida, verificação e conferência prévia (WSL2 Ubuntu)

```bash
cd ~/Projeto_Final
make up          # ou make up-build na primeira compilação
make verify      # audita 23 contêineres, Anti-eth0, 10 jobs UP, 6 sondas=1, Loki, Grafana e Zabbix
make caos-status # garante nenhuma falha ativa
make test        # suíte pytest (esperado: 22 passed)
```

### Comandos rápidos de apoio durante o Bloco B

```bash
sudo docker exec cafeplanalto-clab-prometheus ip route
curl -s http://127.0.0.1:8088/health
curl -s -X POST http://127.0.0.1:8088/admin/caos -H "Content-Type: application/json" -d '{"latencia_ms":0,"taxa_erro":0.0}'
```

### Diagnóstico cirúrgico e restauração limpa nas falhas

```bash
sudo docker logs --since 2m --tail 20 clab-cafeplanalto-api
sudo docker inspect clab-cafeplanalto-db clab-cafeplanalto-dns --format '{{.Name}} | {{.State.Status}}'
sudo bash scripts/caos.sh restore 1   # troque o número pela falha ativa (1..7)
```

Durante as falhas ao vivo, priorize as interfaces web de Zabbix, Prometheus, Alertmanager e Grafana conforme pede o enunciado; use comandos no terminal apenas para confirmar a hipótese levantada.

## 7. I3, Plano B de tempo e preparação para a arguição

### O que responder se perguntarem sobre implantação do zero (I3)

Se o professor questionar reprodutibilidade a partir do zero: make down seguido de make up já foi testado de ponta a ponta (sem apagar o volume cafeplanalto-zabbix-postgres-data) e reconstrói bridges, topologia Containerlab, rotas estáticas, firewall DOCKER-USER, observabilidade B e provisiona todos os requisitos Z1-Z8 do Zabbix via API JSON-RPC (scripts/provision-zabbix.py) em cerca de 70 segundos sem ajustes manuais.

### Plano B: se forem usados os tempos originais do enunciado

| Intervalo | Adaptação |
| --- | --- |
| 0:00-3:00 | Lívia apresenta arquitetura completa, endereçamento, ida/volta Filial-Matriz e separação eth0 vs. gerência. |
| 3:00-6:00 | Lívia executa testes de rotas, traceroute, DNS, catálogo e explica make up + provision-zabbix.py (I3). |
| 6:00-10:00 | Lívia apresenta todo o bloco Zabbix (Z1 a Z8). |
| 10:00-14:00 | Sua parte condensada em 4 minutos: 10:00-10:50 Loja :8088 + POST 201 filial + /metrics + logs JSON + k6 (A1-A3); 10:50-12:00 Targets 10/10 UP + probe_success=1 + Alerts/Alertmanager (P1-P3); 12:00-14:00 passe rápido pelos 4 dashboards Grafana focando no salto 1-clique 02-RED->Loki e nos 2 SLOs/Error Budget. |
| 14:00-20:00 | Mantêm-se os 4 minutos de falhas ao vivo e 2 minutos de arguição individual cruzada. |

### Respostas curtas para a parte da Lívia (sua arguição individual)

Na arguição individual (fator 0,5 a 1,0), o professor fará perguntas a você sobre a Parte A (Infraestrutura + Zabbix). Responda curto e aponte na tela ou no terminal onde provar:

- Anti-eth0 (172.30.0.0/24): rotas mais específicas /16 e /30 apontam para eth1 (Longest Prefix Match vence /0 da eth0); na macvlan de gerência, gw_priority: 100 força rota default via 172.20.99.1 (r-matriz). Prova: docker exec cafeplanalto-clab-prometheus ip route.
- Por que WAN /30: 32 - 30 = 2 bits de host, resultando em 2 IPs utilizáveis (10.0.0.1 e 10.0.0.2), exato para enlace ponto a ponto sem desperdício. Prova: ip route em r-matriz e r-filial.
- SNMP + LLD dinâmico sem quebrar no reboot: SNMP v2c (UDP 161 restrito a 172.20.99.0/24); a regra LLD filtra ^eth[1-9][0-9]*$ excluindo eth0, e os indicadores do mapa usam chaves pelo nome (wan.rx[eth1]) para não depender do ifIndex volátil. Prova: Zabbix -> Hosts -> r-matriz -> Discovery / Latest data.
- Dependência de triggers no Zabbix: cliente-carga e sonda dependem da trigger principal de indisponibilidade do r-filial/WAN, evitando tempestade de alertas quando a WAN cai. Prova: Triggers -> aba Dependencies.
- Proxy Squid (telegram-proxy): a macvlan isola o Zabbix Server (.10) da internet; o Squid (.13:3128) autoriza apenas CONNECT de 172.20.99.10 para api.telegram.org:443. Prova: squid.conf e Reports -> Action log.
- zabbix_agent2 vs. Exporters Prometheus: um único daemon agent2 (:10050) carrega plugins (Linux, Nginx, PostgreSQL) no host; no Prometheus cada componente expõe seu próprio endpoint HTTP (:9100, :9113, :9187, :8080). Prova: Zabbix Hosts (ZBX) vs. Prometheus :9090/targets.

## 8. Cola de ensaio e referências do repositório

### Ordem que você precisa lembrar

Loja :8088 -> POST 201 pela filial -> /metrics e logs JSON -> carga k6 -> Targets 10/10 UP na macvlan -> Blackbox probe_success -> Alerts e Alertmanager (inibições/SMTP) -> Grafana 01 USE -> 02 RED + salto 1-clique no Loki -> 03 Negócio -> 04 SLOs e Error Budget -> Falhas.

### A passagem final antes de apresentar

- Checkpoints do seu relógio: comece aos 7min00s; aos 8min30s já esteja no Prometheus (:9090/targets); aos 10min30s já esteja no Grafana (:3000); aos 13min45s conclua nos SLOs pronto para as falhas.
- Nunca tente adivinhar números de cabeça: leia o valor atual exibido no gráfico/log no momento da fala e diferencie sempre o ponto de vista da sonda (Filial), do Zabbix (Gerência) e da API interna (/metrics e Loki).
- Na Falha 4 e na Falha 7, lembre de usar make caos-restore (ou scripts/caos.sh restore) e aguardar nova coleta antes de encerrar a explicação de recuperação.

### Arquivos-chave do repositório para abrir se o professor pedir

[1] Orquestração integrada: Makefile, scripts/up-integracao.sh, scripts/verify-integracao.sh e scripts/caos.sh

[2] Infraestrutura A e Zabbix como código: integrante_A/infra/topology.integracao.yml e scripts/provision-zabbix.py

[3] Aplicação B instrumentada e carga: integrante_B/api/src/main.py, integrante_B/web/ e integrante_B/loadgen/

[4] Coleta, alertas e inibições: integrante_B/docker-compose.integracao.yml, integrante_B/observability/prometheus/prometheus.clab.yml, alerts.yml e alertmanager.yml.tmpl

[5] Grafana provisionado (4 JSONs + Loki Data Link) e suíte automatizada: integrante_B/observability/grafana/ e make test (22 testes pytest)
