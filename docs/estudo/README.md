# Trilha de Estudos — Café Planalto (Do Zero à Prática)

Estes guias foram feitos para quem está **começando do zero em redes e programação**. Em vez de jogar termos soltos ou listas gigantes de comandos, **cada assunto segue sempre a mesma lógica em 4 passos**:

1. **Por que isso existe?** — o problema real do mundo físico/empresa que aquela peça resolve (com analogia simples).
2. **Como funciona?** — o caminho passo a passo sem pular etapas.
3. **Onde está no nosso projeto?** — o arquivo exato e a linha onde aquilo mora no código.
4. **Valide em 10 segundos + "E se eu tirasse isso?"** — um teste rápido para você ver funcionando com os próprios olhos e entender o que quebra se aquilo falhar.

> **Quer subir tudo do começo ao fim no WSL2?** Use o manual operacional separado: [`docs/Guia_Execucao_e_Testes.md`](../Guia_Execucao_e_Testes.md).
>
> **Regra da avaliação:** na apresentação, o professor faz perguntas individuais sobre **a parte que você NÃO apresentou**. Estude as duas trilhas!

---

## Ordem Recomendada de Leitura

### Base Comum (para entender o mapa todo)
1. [**00 — Visão Geral, Contratos e Regra de Ouro**](00_Visao_Geral_e_Contratos.md)
   - O mapa da Café Planalto, por que temos duas ferramentas de monitoramento e a lógica dos IPs + `eth0` vs. `eth1`.

### Trilha do Integrante A — A Estrada por Onde os Dados Passam
2. [**A1 — Redes, Topologia Containerlab e Roteamento Estático**](integrante_A/01_Redes_Topologia_e_Roteamento.md)
   - Acompanhe a viagem de um pacote saindo da Filial até a Matriz: placas `eth0`/`eth1`, MAC vs. IP, CIDR (`/30`, `/24`, `/16`), gateway, switch vs. roteador, `ip_forward=1`, rotas estáticas e `traceroute`.
3. [**A2 — DNS (CoreDNS), SNMP v2c e Zabbix**](integrante_A/02_DNS_SNMP_e_Zabbix_Base.md)
   - Como nomes viram IPs (`loja.cafeplanalto.lab`), como o Zabbix lê os roteadores pela WAN usando SNMP + descoberta automática (LLD) e o papel de cada contêiner do Zabbix.
4. [**A3 — Integração Macvlan, Zabbix Agent 2, Proxy Telegram e Recuperação**](integrante_A/03_Integracao_Macvlan_Agents_Proxy_e_Recuperacao.md)
   - Como `wait-data.sh`, rede `macvlan` (`sw-gerencia`), firewall `DOCKER-USER`, Zabbix Agent 2 v8 (`:10050`), filtro anti-`eth0`, proxy Squid (`172.20.99.13:3128`) e `start-lab.sh` unem a topologia integrada.

### Trilha do Integrante B — A Loja e os Sensores Modernos
5. [**B1 — Aplicação em 3 Camadas: Nginx, API FastAPI e PostgreSQL**](integrante_B/01_Aplicacao_3_Camadas_Nginx_API_DB.md)
   - Acompanhe **1 clique no botão "Fazer Pedido"** na loja: HTTP, JSON, Docker (`iproute2`), Nginx (proxy reverso + `stub_status`), API FastAPI, PostgreSQL (pool resiliente), métricas Prometheus, cardinalidade, logs JSON e `/admin/caos`.
6. [**B2 — Gerador de Carga Contínua (`k6`)**](integrante_B/02_Gerador_de_Carga_k6.md)
   - Por que um robô precisa comprar café sem parar pela Filial e como ele funciona dentro do `loadgen/`.
7. [**B3 — Exporters, Sonda Blackbox, Prometheus e Alertmanager (E-mail)**](integrante_B/03_Exporters_Blackbox_Prometheus_Alertmanager.md)
   - Como os "tradutores" (exporters) expõem números, como a sonda da Filial testa a loja "por fora", como o Prometheus lê tudo (`Pull` + PromQL) e como o Alertmanager envia `[FIRING]` e `[RESOLVED]` para o seu celular.
8. [**B4 — Logs Estruturados no Loki e Correlação de 1 Clique**](integrante_B/04_Loki_Logs_JSON_e_Correlacao.md)
   - Por que logs em JSON no `stdout`, coleta via `/var/run/docker.sock`, LogQL do zero e o salto de 1 clique do gráfico de erros para os logs.
9. [**B5 — Grafana Provisionado como Código, USE, RED, Negócio e SLOs**](integrante_B/05_Grafana_USE_RED_Negocio_e_SLOs.md)
   - Como os 4 dashboards nascem do Git sem clicar na interface e como funcionam USE, RED, Negócio, Disponibilidade `99,5%`, Latência `p95 < 300ms` e *Error Budget*.
10. [**B6 — Integração Unificada Containerlab (`macvlan` + Sidecars + `gw_priority`)**](integrante_B/06_Integracao_Unificada_Fase4.md)
   - Como Zabbix e Prometheus/Grafana dividem a `macvlan` (`sw-gerencia`), exporters resilientes na `macvlan`, prioridade de rota (`gw_priority`) e verificação anti-`eth0`.

### Preparação Final — Caos ao Vivo, Arguição e Relatório
11. [**07 — Ensaios das 7 Falhas Ao Vivo e Guia de Arguição**](07_Ensaios_de_Caos_e_Arguicao.md)
   - Roteiro cronometrado dos 20 minutos, o que observar no Zabbix e no Grafana/Loki em cada uma das 7 falhas (`scripts/caos.sh`), causa raiz vs. sintoma e banco de perguntas cruzadas para a arguição.

---

## Mapa de Pontuação do Trabalho (100 pontos)

| Bloco | Pontos | Dono | Onde mora no repositório |
| --- | --- | --- | --- |
| **I. Infraestrutura (I1–I4)** | 15 pts | **Integrante A (pronto)** | `integrante_A/infra/`, `integrante_A/dns/`, `start-lab.sh` |
| **A. Aplicação (A1–A3)** | 10 pts | **Integrante B (pronto)** | `integrante_B/{web,api,db,loadgen}/` |
| **Z. Zabbix (Z1–Z8)** | 25 pts | **Integrante A (pronto)** | `integrante_A/zabbix/`, `integrante_A/snmp/`, `integrante_A/evidencias/` |
| **P. Prometheus + Grafana (P1–P4)** | 20 pts | **Integrante B (pronto)** | `integrante_B/observability/`, `integrante_B/docker-compose.integracao.yml` |
| **O. Observabilidade / Loki / SLOs (O1–O3)** | 10 pts | **Integrante B (pronto)** | `integrante_B/observability/{loki,promtail,grafana}` |
| **Falhas ao vivo (2 sorteadas)** | 12 pts | **Ambos (pronto p/ ensaio)** | `scripts/caos.sh` + [`07_Ensaios_de_Caos_e_Arguicao.md`](07_Ensaios_de_Caos_e_Arguicao.md) |
| **Relatório comparativo e README** | 8 pts | **Ambos (base pronta)** | `README.md` raiz + [`docs/Relatorio_Comparativo_Base.md`](../Relatorio_Comparativo_Base.md) |
