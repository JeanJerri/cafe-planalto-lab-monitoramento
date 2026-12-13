# Guia Passo a Passo — Execução, Configuração e Testes (Do Zero)

Este documento reúne **todos os comandos práticos** para configurar, subir, testar manualmente e validar o projeto **Café Planalto** no **Windows + WSL2** (mantendo compatibilidade total com Linux nativo / VM Ubuntu).

> **Quer entender a teoria por trás de cada ferramenta?** Consulte os módulos curtos em [`docs/estudo/README.md`](estudo/README.md).
>
> **Preparando o vídeo gravado do novo barema?** Siga o roteiro cronometrado (até 10 minutos, 5 tarefas + Bônus, ambos integrantes em vídeo) em [`docs/Roteiro_Apresentacao_e_Evidencias.md`](Roteiro_Apresentacao_e_Evidencias.md) conforme [`docs/Anexo - Atualizacao do barema.pdf`](Anexo%20-%20Atualizacao%20do%20barema.pdf).

---

## 1. Preparação Inicial no Windows + WSL2 (Do Zero)

### 1.1 Abrir o Ubuntu (WSL2) e conferir ferramentas
1. Pressione a tecla **Windows**, digite **`Ubuntu`** e abra o terminal do Ubuntu (ou abra o PowerShell e digite `wsl`).
2. Verifique se **Docker**, **Docker Compose** e **Containerlab** estão instalados:
   ```bash
   docker --version
   docker compose version
   containerlab version
   ```
3. **Importante — use apenas o Docker Engine nativo do Ubuntu WSL2 (mantenha o Docker Desktop fechado):** se o **Docker Desktop** do Windows estiver aberto com *WSL Integration* ativa ao mesmo tempo que o `docker.service` do Ubuntu, o Docker Desktop sobrescreve `/var/run/docker.sock` e causa conflito de portas/estado (`Created`), além de impedir o Containerlab de enxergar as bridges `sw-*`. Para garantir o Docker nativo do Ubuntu:
   ```bash
   # Feche o Docker Desktop na bandeja do Windows primeiro e depois rode no Ubuntu:
   sudo systemctl stop docker.service docker.socket
   sudo systemctl start docker.socket docker.service
   docker info --format "{{.OperatingSystem}}"   # Deve mostrar Ubuntu 24.04 (NAO "Docker Desktop")
   ```
4. Se o **`containerlab`** der *command not found* (necessário apenas nas Seções 4 e 5), instale com:
   ```bash
   curl -sL https://containerlab.dev/setup | sudo -E bash -s "all"
   ```
   E instale o `socat` para encaminhamento automático de portas locais no WSL2 via [`scripts/acesso-local.sh`](../scripts/acesso-local.sh):
   ```bash
   sudo apt update && sudo apt install -y socat
   ```

### 1.2 Trabalhar na pasta Linux do WSL (`~/Projeto_Final`)
No WSL2, o disco `C:\` do Windows aparece em `/mnt/c/...`, que é mais lento e pode causar problemas de permissão em bancos de dados. Trabalhe dentro da sua home Linux (`~`):
```bash
# Se ainda não clonou direto no WSL, copie ou clone na sua home Linux:
cd ~
git clone https://github.com/JeanJerri/cafe-planalto-lab-monitoramento.git Projeto_Final
cd ~/Projeto_Final
```
*(Se já tiver o projeto no Windows e quiser copiar as alterações locais sem clonar do zero: `cp -r /mnt/c/Users/jeanj/Projetos/Projeto_E_Administracao_De_Redes/Projeto_Final ~/Projeto_Final`.)*

### 1.3 Conferir o relógio do WSL2 (quando necessário)
Se o notebook hibernou no Windows, o relógio do WSL2 pode atrasar e bagunçar gráficos/alertas. Confira com `date` (o `hwclock` é opcional caso o pacote `util-linux-extra` esteja instalado):
```bash
command -v hwclock >/dev/null && sudo hwclock -s || true
date
```

---

## 2. Configurar o `.env` da Parte B (E-mail do Alertmanager)

O arquivo `.env` fica **apenas no seu computador** (ignorado pelo `.gitignore`).

### Passo 2.1 — Gerar uma Senha de App no Gmail
1. Entre na sua conta Google e ative a **Verificação em duas etapas** (se ainda não estiver ativa).
2. Vá em **Gerenciar sua Conta Google → Segurança → Senhas de app**.
3. Crie uma senha com o nome `CafePlanalto` e copie os **16 caracteres** gerados (remova espaços, ex.: `abcdabcdabcdabcd`).

*(O `entrypoint.sh` do Alertmanager também remove espaços internos automaticamente quando `SMTP_SMARTHOST` aponta para `gmail.com`, mas recomenda-se salvar os 16 caracteres sem espaços.)*

### Passo 2.2 — Criar e preencher `integrante_B/.env`
```bash
cd ~/Projeto_Final/integrante_B
cp .env.example .env
nano .env
```
Preencha pelo menos estas 6 linhas de e-mail (as outras podem ficar em branco para usar os valores padrão):
```env
SMTP_SMARTHOST=smtp.gmail.com:587
SMTP_FROM=seu.email@gmail.com
SMTP_AUTH_USERNAME=seu.email@gmail.com
SMTP_AUTH_PASSWORD=abcdabcdabcdabcd
SMTP_REQUIRE_TLS=true
ALERT_EMAIL_TO=seu.email@gmail.com
```
*(No `nano`: salve com **`Ctrl + O`**, **`Enter`**, e saia com **`Ctrl + X`**.)*

---

## 3. Executar e Testar a Parte B (Aplicação, Carga, Exporters, Prometheus e Alertmanager)

### Passo 3.1 — Subir toda a stack local
```bash
cd ~/Projeto_Final/integrante_B
docker compose up -d --build
docker compose ps
```
**O que deve aparecer:** os **15 contêineres** no estado `Up` (`cafeplanalto-dev-db` deve estar `healthy`).

### Passo 3.2 — Validar sintaxe via CLI
```bash
docker exec cafeplanalto-dev-prometheus promtool check config /etc/prometheus/prometheus.yml
docker exec cafeplanalto-dev-prometheus promtool check rules /etc/prometheus/rules/alerts.yml
docker exec cafeplanalto-dev-alertmanager amtool check-config /tmp/alertmanager.yml
```
**Esperado:** os 3 comandos retornam **`SUCCESS`**.

### Passo 3.3 — URLs para abrir no navegador do Windows
*(O WSL2 encaminha `localhost` automaticamente para o Windows. Se alguma porta recusar com `localhost` por causa de IPv6 `::1`, use **`127.0.0.1`** no lugar — ex.: `http://127.0.0.1:8088` e `http://127.0.0.1:9090/targets`.)*

| Serviço | URL | O que conferir |
| --- | --- | --- |
| **Loja Café Planalto (Nginx)** | `http://localhost:8088` | Catálogo de 5 cafés, badge `Saúde: ok (postgres)` e botão comprar |
| **Nginx `stub_status`** | `http://localhost:8089/nginx_status` | Contadores de conexões ativas e requisições |
| **API Swagger / Métricas** | `http://localhost:8000/docs` e `http://localhost:8000/metrics` | Endpoints interativos e métricas Prometheus brutas |
| **Prometheus — Alvos** | `http://localhost:9090/targets` | Os 10 grupos em estado verde **`UP`** |
| **Prometheus — Gráficos/Consultas** | `http://localhost:9090/graph` | Consultas PromQL (`probe_success`, `up`, `rate(...)`) |
| **Prometheus — Alertas** | `http://localhost:9090/alerts` | Regras nos estados `Inactive`, `Pending` e `Firing` |
| **Alertmanager** | `http://localhost:9093` | Alertas ativos agrupados e histórico de silêncios |
| **Blackbox Exporter (`sonda`)** | `http://localhost:9115` | Interface e logs da última sonda executada |
| **cAdvisor** | `http://localhost:8085` | Métricas de CPU e RAM por contêiner |
| **Grafana (Dashboards & Logs)** | `http://127.0.0.1:3000` | Login `admin` / `admin` — 4 dashboards na pasta *Cafe Planalto* |
| **Loki (API de Logs)** | `http://127.0.0.1:3100/ready` | Deve retornar `ready` (pode levar ~15s na subida) |

---

### Passo 3.4 — Checklist de Testes Manuais (Visando os Itens da Apresentação)

#### A) Aplicação em 3 camadas, Logs JSON e Carga (Barema A1, A2, A3)
1. **A1 (Loja funcionando):** abra `http://localhost:8088`, clique em **"Comprar 1 unidade"** e confira a mensagem verde de pedido confirmado (`#ID`). Pelo terminal:
   ```bash
   curl -i http://localhost:8088/health
   curl -s -X POST http://localhost:8088/pedidos \
     -H "Content-Type: application/json" \
     -H "X-Trace-Id: teste-manual-01" \
     -d '{"produto_id": 1, "quantidade": 2, "cliente": "filial-manual"}'
   ```
2. **A2 (Métricas e logs JSON):**
   ```bash
   curl -s http://localhost:8000/metrics | grep -E "http_requests_total|http_request_duration_seconds_bucket|pedidos_|db_pool"
   docker logs --tail 5 cafeplanalto-dev-web
   docker logs --tail 5 cafeplanalto-dev-api
   ```
   *Esperado:* linhas JSON válidas com `timestamp`, `nivel`, `rota`, `status`, `duracao_ms` e `trace_id`.
3. **A3 (Carga contínua k6):**
   ```bash
   docker logs --tail 10 cafeplanalto-dev-loadgen
   ```
   *Esperado:* k6 enviando ~10 req/s sem parar.

#### B) Prometheus — Alvos de coleta (Barema P1 — 5 pontos)
1. Abra **`http://localhost:9090/targets`**.
2. Confirme que **todos os 10 jobs** estão verdes (**`UP`**): `api`, `blackbox_dns`, `blackbox_exporter`, `blackbox_http`, `blackbox_icmp`, `cadvisor`, `nginx_exporter`, `node_exporter`, `postgres_exporter`, `prometheus`.

#### C) Blackbox Exporter — Sondas HTTP, DNS e ICMP (Barema P2 — 4 pontos)
1. Abra **`http://localhost:9090/graph`**, selecione a aba **Table** e execute:
   ```promql
   probe_success
   ```
   *Esperado:* todas as séries (`blackbox_http`, `blackbox_dns` e `blackbox_icmp`) retornando valor **`1`**.
2. Consulte também a latência medida pela sonda HTTP:
   ```promql
   probe_duration_seconds{job="blackbox_http"}
   ```
3. *(Opcional)* Teste direto na porta da sonda:
   ```bash
   curl -s "http://localhost:9115/probe?target=http://web/produtos&module=http_2xx" | grep probe_success
   curl -s "http://localhost:9115/probe?target=dns:53&module=dns_cafeplanalto" | grep probe_success
   ```

#### D) Alertas, Notificação Real por E-mail e Auto-resolução (Barema P3 — 5 pontos + Ensaios de Falhas)
Mantenha abertas as abas **`http://localhost:9090/alerts`** e **`http://localhost:9093`**.

1. **Falha 6 — Erros 500 na API (`/admin/caos`):**
   ```bash
   # Ligar 20% de erro HTTP 500
   curl -s -X POST http://localhost:8088/admin/caos \
     -H "Content-Type: application/json" \
     -d '{"latencia_ms": 0, "taxa_erro": 0.2}'
   ```
   - **Observar:** após ~20–35s, `TaxaDeErros5xxAlta` passa de `Pending` → **`Firing`** no Prometheus, aparece agrupado em `:9093`, e chega no seu celular o e-mail **`[Cafe Planalto][FIRING] TaxaDeErros5xxAlta (critical)`**.
   - **Desligar e validar auto-resolução:**
     ```bash
     curl -s -X POST "http://localhost:8088/admin/caos?latencia_ms=0&taxa_erro=0"
     ```
     Aguarde ~1–2 minutos: o alerta sai de `Firing` e você recebe o e-mail **`[Cafe Planalto][RESOLVED] TaxaDeErros5xxAlta`**.

2. **Falha 4 — Banco de dados parado (`docker stop`):**
   ```bash
   docker stop cafeplanalto-dev-db
   curl -i http://localhost:8088/health   # Esperado: HTTP 503
   ```
   - **Observar:** `BancoPostgreSQLFora` (`pg_up == 0`) e `LojaIndisponivelHTTP` entram em `Firing`.
   - **Recuperar:**
     ```bash
     docker start cafeplanalto-dev-db
     sleep 3
     curl -i http://localhost:8088/health   # Esperado: volta a HTTP 200 sem reiniciar a API
     ```

3. **Falha 5 — API lenta (`latencia_ms=800`):**
   ```bash
   curl -s -X POST http://localhost:8088/admin/caos \
     -H "Content-Type: application/json" \
     -d '{"latencia_ms": 800, "taxa_erro": 0.0}'
   ```
   - **Observar:** `LatenciaP95AcimaDoSLO` e `LatenciaAltaSondaHTTP` passam de `0.3s` e entram em `Firing` (enquanto `/health` continua `200`). Desligue em seguida:
     ```bash
     curl -s -X POST "http://localhost:8088/admin/caos?latencia_ms=0&taxa_erro=0"
     ```

4. **Falha 7 — DNS interno parado:**
   ```bash
   docker stop cafeplanalto-dev-dns
   ```
   - **Observar:** `probe_success{job="blackbox_dns"}` cai para **`0`** e dispara `DNSInternoFalhando`. Religue:
     ```bash
     docker start cafeplanalto-dev-dns
     ```

#### E) Grafana, Logs no Loki, Correlação 1-Clique e SLOs (Barema P4, O1, O2, O3 — 16 pontos)
1. **P4 — Dashboards provisionados como código (6 pts):**
   - Abra **`http://127.0.0.1:3000`** (`admin` / `admin`) → menu **Dashboards** → pasta **Cafe Planalto**.
   - Confirme que os **4 dashboards** já carregaram automaticamente dos arquivos JSON:
     - `01 - Infraestrutura (Metodo USE) e Sondas`
     - `02 - Aplicacao (Metodo RED) e Correlacao com Logs`
     - `03 - Negocio (Pedidos e Faturamento)`
     - `04 - SLOs e Orcamento de Erro (Error Budget)`
2. **O1 — Logs no Loki (3 pts):**
   - No menu lateral do Grafana, vá em **Explore** → selecione **Loki** no topo → escolha **Code** e rode:
     ```logql
     {service="api"} | json | status >= 500
     ```
   - *(Para testar vendo linhas aparecerem na hora, ligue `taxa_erro=0.2` na aba Caos da loja em `:8088` por 10 segundos e depois volte ao normal!)*
3. **O2 — Correlação de 1 clique do gráfico aos logs (3 pts):**
   - Abra o dashboard **`02 - Aplicacao (Metodo RED) e Correlacao com Logs`** (inclui também o painel **`Duration (Filial via WAN) — Latencia p95 da Loja nas Sondas HTTP (ms)`** para evidenciar a Tarefa 5 com `netem` preservando o `p95` interno da Matriz).
   - Com a Falha 6 (`taxa_erro=0.2`) ligada por ~20s, clique em qualquer ponto do pico no gráfico **"Errors — Taxa de Erros 5xx (%)"** → clique em **"Abrir logs HTTP 500 da API no Loki (este intervalo)"** (ou **Abrir logs de erro (>= 500)**).
   - *Esperado:* abre o Explore no Loki exatamente no intervalo do pico, mostrando os JSONs com `"status": 500`! (Logo abaixo do gráfico RED há também um painel de logs filtrado em tempo real.)
4. **O3 — SLOs e Orçamento de Erro (4 pts):**
   - Abra o dashboard **`04 - SLOs e Orcamento de Erro (Error Budget)`** e selecione **`Janela do SLO = 15m`** (ou `1h`) no topo.
   - Com a loja normal, veja a Disponibilidade perto de `100%` e os orçamentos de erro verdes.
   - Ligue a **Falha 6** (`taxa_erro=0.2`) por 30s ou a **Falha 5** (`latencia_ms=800`) por 30s na aba Caos da loja (`:8088`): observe os medidores de **SLI** e **Orçamento de Erro Restante** caírem ao vivo! Depois volte ao modo normal (`0ms / 0%`).

### Passo 3.5 — Testes automatizados (`pytest`) e encerramento
```bash
cd ~/Projeto_Final/integrante_B

# No Ubuntu 24.04 (WSL2), instale o pacote de ambiente virtual na primeira vez:
sudo apt update && sudo apt install -y python3-venv

# Caso uma tentativa anterior tenha criado uma .venv quebrada, limpe e recrie:
rm -rf .venv
python3 -m venv .venv
source .venv/bin/activate
pip install -r api/requirements.txt pytest httpx
pytest -v api/tests observability/tests
# Esperado: 22 passed
```
Para encerrar os contêineres da Parte B (adicione `-v` apenas se quiser zerar o banco e o histórico do Prometheus):
```bash
docker compose down
```

### Solução rápida de problemas (Parte B)
- **Contêineres presos em `Created`, `no such file or directory` em `/var/run/docker.sock` ou portas já em uso (`8000`, `8085`, `8088`, `9090`, `9093`, `9115`):** indica conflito entre o Docker nativo do Ubuntu WSL2 e o **Docker Desktop** aberto no Windows (ao fechar o Docker Desktop ele remove `/var/run/docker.sock`, e reiniciar só `docker.service` não recria o socket sem reiniciar `docker.socket`). Feche o **Docker Desktop** na bandeja do Windows, recrie o socket nativo com `sudo systemctl stop docker.service docker.socket && sudo systemctl start docker.socket docker.service` e rode `docker compose up -d --build`.
- **E-mail não chegou:** confira os logs com `docker logs --tail 25 cafeplanalto-dev-alertmanager`. Se deu erro de login SMTP, confira se a Senha de App tem 16 letras **sem espaços** no `.env` e reinicie só o Alertmanager: `docker compose up -d --force-recreate alertmanager`.
- **Conflito de porta `8080`:** no Compose local da Parte B nenhuma porta usa `8080` (`web` usa `8088` e `cadvisor` usa `8085`). Se alguma outra porta estiver ocupada, ajuste no `.env`.

---

## 4. Executar e Testar a Parte A (Containerlab, Rotas, CoreDNS, SNMP e Zabbix)

> **Dica de memória:** se estiver em um notebook com 8 GB de RAM, rode `docker compose down` em `integrante_B/` antes de subir a topologia da Parte A.

### Passo 4.1 — Conferir arquivos locais ignorados em `integrante_A/`
Por segurança, o `.gitignore` não sobe senhas para o GitHub (`integrante_A/zabbix/.env`, `integrante_A/snmp/.community` e `integrante_A/snmp/snmpd-*.conf`).

* **Sobre as senhas:**
  * **`POSTGRES_PASSWORD` (do Zabbix):** pode ser qualquer senha alfanumérica na primeira subida (evite caracteres como `$` que o shell interpreta). Se você já subiu o Zabbix antes e o volume `cafeplanalto-zabbix-postgres-data` existir, precisa manter a mesma senha ou apagar o volume com `docker compose down -v`.
  * **`community` (do SNMP):** pode ser qualquer palavra/chave sem espaços, desde que seja **idêntica** em `.community`, `snmpd-matriz.conf`, `snmpd-filial.conf` e na macro `{$SNMP_COMMUNITY}` dentro do Zabbix.

Escolha **uma** das duas opções abaixo *(se esses arquivos já estiverem em `~/Projeto_Final/integrante_A/`, pule para o Passo 4.2)*:

#### Opção A — Copiar os arquivos que já estão no seu PC Windows (recomendado)
```bash
mkdir -p ~/Projeto_Final/integrante_A/snmp ~/Projeto_Final/integrante_A/zabbix

cp /mnt/c/Users/jeanj/Projetos/Projeto_E_Administracao_De_Redes/Projeto_Final/integrante_A/zabbix/.env ~/Projeto_Final/integrante_A/zabbix/.env
cp /mnt/c/Users/jeanj/Projetos/Projeto_E_Administracao_De_Redes/Projeto_Final/integrante_A/snmp/.community ~/Projeto_Final/integrante_A/snmp/.community
cp /mnt/c/Users/jeanj/Projetos/Projeto_E_Administracao_De_Redes/Projeto_Final/integrante_A/snmp/snmpd-matriz.conf ~/Projeto_Final/integrante_A/snmp/snmpd-matriz.conf
cp /mnt/c/Users/jeanj/Projetos/Projeto_E_Administracao_De_Redes/Projeto_Final/integrante_A/snmp/snmpd-filial.conf ~/Projeto_Final/integrante_A/snmp/snmpd-filial.conf

# Garante quebra de linha Unix (LF) nos arquivos copiados do Windows
sed -i 's/\r$//' ~/Projeto_Final/integrante_A/zabbix/.env \
  ~/Projeto_Final/integrante_A/snmp/.community \
  ~/Projeto_Final/integrante_A/snmp/snmpd-matriz.conf \
  ~/Projeto_Final/integrante_A/snmp/snmpd-filial.conf
```

#### Opção B — Criar as pastas e arquivos do zero (caso tenha feito `git clone` em outro PC)
Você pode copiar [`integrante_A/zabbix/.env.example`](../integrante_A/zabbix/.env.example) (`cp integrante_A/zabbix/.env.example integrante_A/zabbix/.env`) ou criar direto substituindo `SUA_SENHA_POSTGRES` e `SUA_COMMUNITY_SNMP` pelos valores desejados (`ZBX_ADMIN_PASSWORD`, `ZBX_TELEGRAM_BOT_TOKEN` e `ZBX_TELEGRAM_CHAT_ID` são opcionais para o [`scripts/provision-zabbix.py`](../scripts/provision-zabbix.py)):
```bash
mkdir -p ~/Projeto_Final/integrante_A/snmp ~/Projeto_Final/integrante_A/zabbix

cat << 'EOF' > ~/Projeto_Final/integrante_A/zabbix/.env
POSTGRES_PASSWORD=SUA_SENHA_POSTGRES
ZBX_ADMIN_PASSWORD=zabbix
ZBX_TELEGRAM_BOT_TOKEN=
ZBX_TELEGRAM_CHAT_ID=
EOF

cat << 'EOF' > ~/Projeto_Final/integrante_A/snmp/.community
SUA_COMMUNITY_SNMP
EOF

cat << 'EOF' > ~/Projeto_Final/integrante_A/snmp/snmpd-matriz.conf
agentaddress udp:172.20.99.1:161
rocommunity SUA_COMMUNITY_SNMP 172.20.99.0/24
sysLocation Matriz - Cafe Planalto
sysContact Equipe de Infraestrutura
sysName r-matriz
EOF

cat << 'EOF' > ~/Projeto_Final/integrante_A/snmp/snmpd-filial.conf
agentaddress udp:10.0.0.2:161
rocommunity SUA_COMMUNITY_SNMP 172.20.99.0/24
sysLocation Filial - Cafe Planalto
sysContact Equipe de Infraestrutura
sysName r-filial
EOF
```

### Passo 4.2 — Subir o Ambiente Integrado Completo da Parte A (Containerlab + Loja + Agent 2 + Macvlan Zabbix)
Agora que recebemos a entrega final `v3` da Integrante A, a topologia [`integrante_A/infra/topology.integracao.yml`](../integrante_A/infra/topology.integracao.yml) já sobe **os 9 nós Containerlab (`r-matriz`, `r-filial`, `dns`, `web`, `api`, `db`, `cliente-carga`, `sonda`, `host-gerencia`) conectados na mesma rede da pilha Zabbix (`macvlan` em `sw-gerencia` + Squid Telegram)**.

> **Importante (1ª execução do zero vs. reinícios):** o script original `start-lab.sh` da Integrante A recupera um ambiente que já teve suas imagens e volume criados. Por isso criamos o [`bootstrap-integracao.sh`](../integrante_A/bootstrap-integracao.sh) para automatizar a **primeira subida do zero** (build das imagens base + `:agent2-v8`, criação de `app/config/db.env` e `api.env`, pull das imagens Zabbix/Squid, deploy Containerlab, criação da `macvlan` e validação completa chamando `start-lab.sh` no fim).

1. **Na primeira vez neste computador (do zero):**
   ```bash
   cd ~/Projeto_Final/integrante_A
   sudo bash bootstrap-integracao.sh
   ```
   - *(Dica se você subiu o Zabbix isolado antes: o `bootstrap-integracao.sh` detecta automaticamente se a rede `zabbix-gerencia` antiga era `bridge` e a recria como `macvlan` presa à `sw-gerencia`.)*
   - **Se o volume `cafeplanalto-zabbix-postgres-data` ainda estiver vazio (instalação do zero):**
     1. Aguarde ~30–90s na primeira subida enquanto o `zabbix-server` cria as tabelas no PostgreSQL (antes disso aparece `table "dbversion" was not found`).
     2. Ao usar **`make up`** na raiz do projeto, o script [`scripts/provision-zabbix.py`](../scripts/provision-zabbix.py) já executa o provisionamento completo (`Z1–Z8`) via JSON-RPC API automaticamente! Se quiser rodar o provisionamento após subir apenas `integrante_A/`, execute `python3 ../scripts/provision-zabbix.py` (ele importa `template_net_generic_snmp_custom.yaml` e `cafeplanalto-topologia.yaml`, ajusta LLD para `2m` e ICMP para `15s`, cria os 8 hosts, itens SNMP dinâmicos, cenário web 2 passos, dependências anti-cascata, dashboard e proxy Squid).

2. **Nos próximos dias ou após reiniciar o Windows/WSL2:**
   ```bash
   cd ~/Projeto_Final/integrante_A
   sudo bash start-lab.sh
   ```
   > **Regra de ouro de persistência:** **NUNCA** rode `docker compose down -v` dentro de `integrante_A/zabbix/` para não apagar o volume `cafeplanalto-zabbix-postgres-data` com os dados do Zabbix.

### Passo 4.3 — Checklist de Testes Manuais da Parte A (Topologia Integrada)
*(O `start-lab.sh` já executa automaticamente os passos 7 a 16 no final: pings pela WAN, `snmpd`, `zabbix_agent2`, `zabbix_get`, `nslookup`, `/health`, catálogo e proxy Squid! Abaixo estão os testes manuais extras para arguição.)*

1. **Rotas estáticas, `ip_forward=1` e `traceroute` (Barema I1):**
   ```bash
   sudo docker exec clab-cafeplanalto-r-matriz ip route
   sudo docker exec clab-cafeplanalto-r-filial ip route
   sudo docker exec clab-cafeplanalto-r-matriz sysctl net.ipv4.ip_forward
   sudo docker exec clab-cafeplanalto-r-filial sysctl net.ipv4.ip_forward
   sudo docker exec clab-cafeplanalto-cliente-carga ping -c 4 172.20.10.21
   sudo docker exec clab-cafeplanalto-cliente-carga traceroute -n 172.20.10.21
   # Esperado: 172.20.20.1 (r-filial) -> 10.0.0.1 (r-matriz) -> 172.20.10.21 (api)
   ```
2. **DNS interno `cafeplanalto.lab` e Zabbix Agent 2 (Barema I2 e Z2):**
   ```bash
   sudo docker exec clab-cafeplanalto-dns dig @172.20.10.10 loja.cafeplanalto.lab +short
   # Esperado: 172.20.10.20
   sudo docker exec cafeplanalto-zabbix-server zabbix_get -s 172.20.10.21 -k agent.ping
   # Esperado: 1
   ```
3. **SNMP v2c em `r-matriz` e `r-filial` pela WAN (Barema Z3):**
   ```bash
   COMMUNITY=$(cat ~/Projeto_Final/integrante_A/snmp/.community)
   sudo docker exec clab-cafeplanalto-host-gerencia snmpwalk -v2c -c "$COMMUNITY" 172.20.99.1 system
   sudo docker exec clab-cafeplanalto-host-gerencia snmpwalk -v2c -c "$COMMUNITY" 10.0.0.2 system
   ```
4. **Falha 1 (Queda da WAN) + Prova da Regra de Ouro (`eth0`) + Recuperação das rotas:**
   > **Importante (comportamento do Linux na Falha 1):** quando derrubamos `eth1` com `ip link set eth1 down`, o kernel Linux **apaga automaticamente** as rotas estáticas que usavam `eth1` (`via 10.0.0.1` no `r-filial` e `via 10.0.0.2` no `r-matriz`). Ao religar `eth1 up`, é preciso readicionar as rotas estáticas (ou rodar `sudo bash start-lab.sh`).

   ```bash
   # Derruba a WAN
   sudo docker exec clab-cafeplanalto-r-filial ip link set eth1 down
   sudo docker exec clab-cafeplanalto-cliente-carga ping -c 2 -W 1 172.20.10.21                         # Deve dar 100% loss
   sudo docker exec clab-cafeplanalto-host-gerencia snmpget -v2c -c "$COMMUNITY" -t 2 -r 1 10.0.0.2 sysName.0  # Deve dar timeout

   # Religa a WAN e restaura as rotas estáticas que o kernel removeu no down
   sudo docker exec clab-cafeplanalto-r-filial ip link set eth1 up
   sudo docker exec clab-cafeplanalto-r-filial ip route add 172.20.10.0/24 via 10.0.0.1
   sudo docker exec clab-cafeplanalto-r-filial ip route add 172.20.99.0/24 via 10.0.0.1
   sudo docker exec clab-cafeplanalto-cliente-carga ping -c 2 172.20.10.21                              # Volta a 0% loss!
   ```
5. **Teste de suporte ao `tc netem` no WSL2 (Falha 3):**
   ```bash
   sudo docker exec clab-cafeplanalto-r-filial tc qdisc add dev eth1 root netem delay 300ms loss 5%
   sudo docker exec clab-cafeplanalto-r-filial tc qdisc del dev eth1 root
   ```

### Passo 4.4 — Como parar ou rodar apenas a topologia mínima isolada
- **Parar a pilha Zabbix + topologia integrada sem perder o banco do Zabbix:**
  ```bash
  cd ~/Projeto_Final/integrante_A/zabbix && docker compose down
  cd ~/Projeto_Final/integrante_A && sudo containerlab destroy -t infra/topology.integracao.yml --cleanup
  ```
- *(Opcional)* Se quiser rodar apenas o checkpoint inicial isolado sem loja/Agent 2: use `sudo docker build -t cafeplanalto/netlab:1.1 -t cafeplanalto/netlab:1.0 ./infra`, `sudo docker build -f infra/Dockerfile.dns -t cafeplanalto/coredns:1.0 ./infra` e `sudo containerlab deploy -t infra/topology.yml --reconfigure`.

---

## 5. Ambiente Completo Unificado (Fase 4: Containerlab + Zabbix + Prometheus + Grafana + Loki)

Agora todas as peças da **Parte A** e da **Parte B** sobem juntas na mesma rede real (`sw-servicos`, `sw-filial`, `sw-gerencia` + `macvlan` `zabbix-gerencia`) a partir de um único comando na raiz do repositório (`Makefile` + `scripts/`).

> **Pré-requisito antes de rodar:** garanta que `integrante_B/.env` (Seção 2), `integrante_A/zabbix/.env`, `integrante_A/snmp/.community` e `integrante_A/snmp/snmpd-*.conf` (Passo 4.1) já foram criados em `~/Projeto_Final`.

### Passo 5.1 — Subir tudo e auditar (`make up` / `make verify`)
```bash
cd ~/Projeto_Final
make up
```
O comando `make up` (`scripts/up-integracao.sh`) faz tudo em ordem segura:
1. Libera portas locais pausando eventual `integrante_B/docker-compose.yml` local e conciliando a rede `macvlan` `zabbix-gerencia` com o `start-lab.sh` (incluindo remoção de `macvlan` obsoleta após reboot do WSL2).
2. Executa `bootstrap-integracao.sh` na 1ª subida do zero — ou, quando as imagens e volume já existem (inclusive após `make down`), recria apenas bridges/topologia com imagens locais e chama `start-lab.sh`, garantindo os 9 nós Containerlab e os 4 contêineres Zabbix sem passos manuais.
3. Executa [`scripts/provision-zabbix.py`](../scripts/provision-zabbix.py) de forma idempotente para garantir os 8 hosts (`r-matriz`, `r-filial`, `dns`, `web`, `api`, `db`, `cliente-carga`, `sonda`), templates oficiais + SNMP customizado (`LLD 2m`, `{$IFCONTROL:"eth1"}=0` para evitar alerta redundante de link WAN na Tarefa 2), coleta ICMP `15s`, *Simple Check* TCP `5432` no host `db`, cenário web 2 passos, dependências anti-cascata, Action Telegram `America/Bahia`, mapa `Cafe Planalto - Topologia de Rede` e dashboard `Cafe Planalto - Infraestrutura`.
4. Sobe os 10 contêineres de observabilidade da Parte B (`docker-compose.integracao.yml` — exporters `nginx-exporter`/`postgres-exporter` + `.20–.27` na `macvlan`, com bind mount dos dashboards JSON e `cadvisor:0.55.1`), garante `default via 172.20.99.1` e executa `scripts/acesso-local.sh up` (`socat` + `systemd`) para assegurar acesso local às portas `:9090`, `:3000`, `:3100`, `:8088` e `:8085` no WSL2.
5. Roda automaticamente `make verify` (`scripts/verify-integracao.sh`):
   - Confirma todos os **23 contêineres ativos** (`9` Containerlab + `4` Zabbix + `10` Parte B), incluindo `nginx-exporter` (`.28`) e `postgres-exporter` (`.29`) na `macvlan` para resistirem à Falha 4.
   - **Auditoria Anti-`eth0`, rota WAN e DNS:** garante que nenhum contêiner de monitoramento recebeu IP `172.30.0.x`, que a rota `default` do Prometheus sai `via 172.20.99.1` (`r-matriz`), e valida `traceroute` + `dig loja.cafeplanalto.lab` pela Filial.
   - Valida **`10/10` jobs `UP`** (`13` alvos) no Prometheus (`http://127.0.0.1:9090/targets`), **`probe_success == 1`** em HTTP/DNS/ICMP pela Filial, séries `cAdvisor`, resposta HTTP em Loja (`:8088/health` e `:8088/metrics`), Zabbix (`:8080` + objetos Z1–Z8 + itens SNMP dinâmicos), Grafana (`:3000` + 4 dashboards), Loki (`:3100` + logs `{service="api"}`) e Alertmanager (`:9093`).

*(Se você alterar algum código da observabilidade depois e quiser reconstruir imagens: `make up-build`. Para rodar só a verificação depois: `make verify`.)*

### Passo 5.2 — Pausar ou desmontar com segurança (`make stop` / `make down`)
```bash
cd ~/Projeto_Final
make stop   # Pausa Zabbix, Parte B e nos Containerlab (mantem enlaces e volumes)
make down   # Desmonta enlaces Containerlab (--cleanup) e compose A/B SEM -v (volumes preservados!)
```

---

## 6. Ensaiar as 7 Falhas do Catálogo Ao Vivo (Fase 5)

Com o ambiente unificado no ar (`make up`), ensaie todas as falhas usando [`scripts/caos.sh`](../scripts/caos.sh) e acompanhando o roteiro detalhado em [`docs/estudo/07_Ensaios_de_Caos_e_Arguicao.md`](estudo/07_Ensaios_de_Caos_e_Arguicao.md):

```bash
cd ~/Projeto_Final

# Ver status das condicoes de falha (1..7 + r-filial)
make caos-status

# Injetar uma falha (1..7 ou r-filial para a Tarefa 2 do novo barema)
sudo bash scripts/caos.sh inject 1

# Acompanhar Zabbix (:8080), Prometheus (:9090/alerts), Grafana (:3000) e Alertmanager (:9093)
# Depois restaurar a falha especifica (ou todas de uma vez com 'make caos-restore'):
sudo bash scripts/caos.sh restore 1
sudo bash scripts/caos.sh restore r-filial
make caos-restore
```

### Coletar consumo real de CPU/RAM para o Relatório Comparativo
```bash
docker stats --no-stream --format "table {{.Name}}\t{{.CPUPerc}}\t{{.MemUsage}}"
```
Anote os valores e tempos de detecção diretamente em [`docs/Relatorio_Comparativo_Base.md`](Relatorio_Comparativo_Base.md).

---

## 7. Cola Rápida do Dia a Dia: Como Parar e Voltar

Agora que você já configurou tudo uma vez (`.env`, imagens e volumes), **não precisa refazer a instalação nem o build** toda vez que parar para descansar ou desligar o notebook. Use apenas os comandos abaixo.

### Checklist rápido depois de reiniciar o Windows / WSL2
```bash
command -v hwclock >/dev/null && sudo hwclock -s || true   # Opcional: sincroniza relógio se hwclock existir
date                                                       # Confere data/hora atual
docker ps                                                  # Confere se o Docker está ativo e o que está rodando
```

### 7.1 Ambiente Completo Integrado (Recomendado — Fases 4 e 5)
> **Execute um comando por vez** conforme a ação desejada (não cole os 4 comandos juntos, senão `make stop` e `make down` derrubam o ambiente logo após o `make up`):
```bash
cd ~/Projeto_Final
make up            # Recria bridges, enlaces Containerlab, macvlan Zabbix, Prometheus/Grafana e valida 10/10!
```
Comandos auxiliares (rodar separadamente quando precisar):
```bash
make caos-restore  # Garante que nenhuma falha simulada ficou ativa
make stop          # Pausa rapido no fim do dia preservando bancos e metricas
make down          # Desmonta tudo limpo preservando cafeplanalto-zabbix-postgres-data e volumes clab
```

### 7.2 Parte B Isolada (Desenvolvimento Local em `integrante_B/`)
* **Parar tudo (mantém pedidos, métricas e configurações salvos):**
  ```bash
  cd ~/Projeto_Final/integrante_B
  docker compose down
  ```
* **Voltar a rodar rápido (sem precisar reconstruir imagens):**
  ```bash
  cd ~/Projeto_Final/integrante_B
  docker compose up -d
  ```
* **Voltar após alterar algum arquivo de código/config (`Dockerfile`, `index.html`, `prometheus`, `alertmanager`):**
  ```bash
  cd ~/Projeto_Final/integrante_B
  docker compose up -d --build
  ```
* **Parar zerando todos os dados salvos (banco de pedidos + histórico do Prometheus):**
  ```bash
  cd ~/Projeto_Final/integrante_B
  docker compose down -v
  ```

### 7.3 Parte A — Topologia Integrada (`start-lab.sh`: Containerlab + Agent 2 + Macvlan Zabbix)
> **Atenção ao reiniciar o PC:** as bridges Linux (`sw-servicos`, `sw-filial`, `sw-gerencia`) e os enlaces veth somem quando você reinicia o Windows/WSL2. O script [`start-lab.sh`](../integrante_A/start-lab.sh) restaura tudo automaticamente (bridges, enlaces, IPs/rotas, `DOCKER-USER`, `snmpd`, `zabbix_agent2`, `macvlan` e pilha Zabbix) preservando o banco!

* **Voltar a rodar tudo da Parte A após reiniciar o Windows/WSL2 (ou após parada normal):**
  ```bash
  cd ~/Projeto_Final/integrante_A
  sudo bash start-lab.sh
  ```
* **Parar sem apagar o banco nem os volumes do Zabbix (NUNCA use `-v` no Zabbix!):**
  ```bash
  cd ~/Projeto_Final/integrante_A/zabbix && docker compose down
  cd ~/Projeto_Final/integrante_A && sudo containerlab destroy -t infra/topology.integracao.yml --cleanup
  ```
*(Dica: após `containerlab destroy`, na próxima vez que quiser recriar do zero a topologia integrada, rode `sudo bash bootstrap-integracao.sh` ou `sudo bash start-lab.sh` conforme os contêineres ainda existam ou não.)*

### 7.4 Parte A — Topologia mínima isolada (`topology.yml`, opcional)
* **Parar a topologia mínima:**
  ```bash
  cd ~/Projeto_Final/integrante_A
  sudo containerlab destroy -t infra/topology.yml --cleanup
  ```
* **Subir só o básico (roteadores + CoreDNS, sem loja/Zabbix):**
  ```bash
  cd ~/Projeto_Final/integrante_A
  for br in sw-servicos sw-filial sw-gerencia; do
    sudo ip link add name "$br" type bridge 2>/dev/null || true
    sudo ip link set "$br" up
  done
  sudo containerlab deploy -t infra/topology.yml --reconfigure
  ```
