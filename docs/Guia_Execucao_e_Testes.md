# Guia Passo a Passo — Execução e Ensaios (Novo Barema)

Manual operacional enxuto do ambiente integrado **Café Planalto** para Ubuntu (WSL2 ou Linux nativo), alinhado ao [`Anexo - Atualizacao do barema.pdf`](Anexo%20-%20Atualizacao%20do%20barema.pdf) (**5 tarefas + bônus** em vídeo de até 10 min). Para o roteiro cronometrado de gravação, veja [`Roteiro_Apresentacao_e_Evidencias.md`](Roteiro_Apresentacao_e_Evidencias.md); para a base teórica de cada módulo, consulte [`docs/estudo/README.md`](estudo/README.md).

---

## 1. Pré-requisitos no Ubuntu (WSL2 / Linux)

1. Verifique **Docker**, **Docker Compose**, **Containerlab** e **`socat`** (necessário para [`scripts/acesso-local.sh`](../scripts/acesso-local.sh) no WSL2):
   ```bash
   docker --version
   docker compose version
   containerlab version
   sudo apt update && sudo apt install -y socat
   ```
2. **Importante no Windows/WSL2:** mantenha o **Docker Desktop** fechado (para não sobrescrever `/var/run/docker.sock`) e trabalhe dentro da home Linux (`~/Projeto_Final`):
   ```bash
   sudo systemctl start docker.socket docker.service
   docker info --format "{{.OperatingSystem}}"   # Esperado: Ubuntu 24.04
   cd ~/Projeto_Final
   ```

---

## 2. Configuração Única dos Segredos Locais (Ignorados pelo Git)

### 2.1 Parte B — `integrante_B/.env` (Alertmanager SMTP)
```bash
cp integrante_B/.env.example integrante_B/.env
```
Preencha as variáveis SMTP (no Gmail, use uma **Senha de App** de 16 caracteres sem espaços):
```env
SMTP_SMARTHOST=smtp.gmail.com:587
SMTP_FROM=seu.email@gmail.com
SMTP_AUTH_USERNAME=seu.email@gmail.com
SMTP_AUTH_PASSWORD=abcdabcdabcdabcd
SMTP_REQUIRE_TLS=true
ALERT_EMAIL_TO=seu.email@gmail.com
```

### 2.2 Parte A — Zabbix e SNMP (`integrante_A/`)
```bash
mkdir -p integrante_A/snmp integrante_A/zabbix
cp integrante_A/zabbix/.env.example integrante_A/zabbix/.env
```
Ajuste `POSTGRES_PASSWORD`, `ZBX_ADMIN_PASSWORD` e, para receber notificações no celular na Tarefa 2, preencha `ZBX_TELEGRAM_BOT_TOKEN` e `ZBX_TELEGRAM_CHAT_ID`. Crie também os arquivos locais SNMP com a mesma community:
```bash
echo 'cafeplanalto' > integrante_A/snmp/.community

cat <<'EOF' > integrante_A/snmp/snmpd-matriz.conf
agentaddress udp:172.20.99.1:161
rocommunity cafeplanalto 172.20.99.0/24
sysLocation Matriz - Cafe Planalto
sysContact Equipe de Infraestrutura
sysName r-matriz
EOF

cat <<'EOF' > integrante_A/snmp/snmpd-filial.conf
agentaddress udp:10.0.0.2:161
rocommunity cafeplanalto 172.20.99.0/24
sysLocation Filial - Cafe Planalto
sysContact Equipe de Infraestrutura
sysName r-filial
EOF
```

---

## 3. Operação com Um Comando (`Makefile`)

| Comando | O que faz |
| --- | --- |
| `make up` | Sobe os 9 nós Containerlab + 4 Zabbix + 10 Parte B, executa [`scripts/provision-zabbix.py`](../scripts/provision-zabbix.py) (Z1–Z8 via API, trigger TCP `5432` do PostgreSQL e Telegram `America/Bahia`), ativa [`scripts/acesso-local.sh`](../scripts/acesso-local.sh) e executa `make verify` |
| `make up-build` | Igual ao `make up`, reconstruindo imagens da aplicação, sonda e observabilidade |
| `make verify` | Confere 23 contêineres ativos, Regra de Ouro anti-`eth0`, `traceroute`/`dig` da filial, `10/10` jobs `UP` no Prometheus, Blackbox, Loki, 4 dashboards Grafana e Zabbix Z1–Z8 |
| `make stop` | Pausa as pilhas preservando volumes |
| `make down` | Encerra `acesso-local.sh` e desmonta Containerlab (`--cleanup`) e compose A/B **sem `-v`** (preserva o volume do Zabbix) |
| `make test` | Executa a suíte `pytest` (`22 passed`) |

### URLs Locais de Validação
- **Loja Café Planalto (`web-gateway`):** `http://127.0.0.1:8088` (e `http://127.0.0.1:8089/nginx_status`)
- **Zabbix Web:** `http://127.0.0.1:8080` (`Admin` / `zabbix`)
- **Grafana:** `http://127.0.0.1:3000` (`admin` / `admin` — pasta **Cafe Planalto**, incluindo `Duration (Filial via WAN)` p95 no `02 - RED`)
- **Prometheus:** `http://127.0.0.1:9090` (`/targets`, `/alerts`, `/graph`)
- **Alertmanager:** `http://127.0.0.1:9093`
- **Loki / cAdvisor:** `http://127.0.0.1:3100/ready` e `http://127.0.0.1:8085`

---

## 4. Comandos Diretos das Tarefas do Novo Barema

Use [`scripts/caos.sh`](../scripts/caos.sh) (`t2`, `t3`, `t4`, `t5`, `bonus`) ou os comandos diretos exigidos no vídeo:

```bash
# Conferir ou restaurar tudo antes de gravar:
make caos-status
make caos-restore

# Tarefa 1 — Reconstruir do zero + pedido e traceroute pela filial:
make down && make up
sudo docker exec clab-cafeplanalto-cliente-carga curl -sS -i -X POST http://loja.cafeplanalto.lab/pedidos \
  -H "Content-Type: application/json" -d '{"produto_id":1,"quantidade":1,"cliente":"filial-video"}'
sudo docker exec clab-cafeplanalto-cliente-carga traceroute -n -m 5 -w 1 -q 1 172.20.10.20

# Tarefa 2 — Queda do r-filial no Zabbix e recuperacao:
sudo docker stop clab-cafeplanalto-r-filial
sudo bash scripts/caos.sh restore t2
sudo docker exec clab-cafeplanalto-r-filial ip route

# Tarefa 3 — Erros 500 (taxa_erro=0.2) e resolucao no Grafana/Prometheus/Loki:
sudo bash scripts/caos.sh inject t3
sudo bash scripts/caos.sh restore t3

# Tarefa 4 — Banco PostgreSQL parado (Zabbix + Loki) e /health voltando a 200:
curl -i http://127.0.0.1:8088/health
sudo docker stop clab-cafeplanalto-db
sudo bash scripts/caos.sh restore t4
sudo docker exec clab-cafeplanalto-db ip -br addr show dev eth1
curl -i http://127.0.0.1:8088/health

# Tarefa 5 — Degradacao da WAN (netem) e p95 da loja na filial:
sudo docker exec clab-cafeplanalto-cliente-carga ping -c 3 172.20.10.20
sudo docker exec clab-cafeplanalto-r-filial tc qdisc add dev eth1 root netem delay 300ms loss 5%
sudo docker exec clab-cafeplanalto-cliente-carga ping -c 4 172.20.10.20
sudo docker exec clab-cafeplanalto-r-filial tc qdisc del dev eth1 root

# Bonus — Queda do CoreDNS (nome falha, IP funciona, probe_success 1 -> 0 -> 1):
sudo docker stop clab-cafeplanalto-dns
sudo docker exec clab-cafeplanalto-cliente-carga curl -sS --max-time 5 http://loja.cafeplanalto.lab/health || true
sudo docker exec clab-cafeplanalto-cliente-carga curl -sS --max-time 5 -H 'Host: loja.cafeplanalto.lab' http://172.20.10.20/health
sudo bash scripts/caos.sh restore bonus
sudo docker exec clab-cafeplanalto-dns ip -br addr show dev eth1
```
