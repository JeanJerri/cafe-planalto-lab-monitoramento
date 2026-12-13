# Café Planalto: roteiro da Lívia (Vídeo até 10 min)

**Guia individual de condução e falas — Novo Barema**

Use este roteiro em conjunto com o roteiro cronometrado principal em [`Roteiro_Apresentacao_e_Evidencias.md`](Roteiro_Apresentacao_e_Evidencias.md) e o anexo oficial [`Anexo - Atualizacao do barema.pdf`](Anexo%20-%20Atualizacao%20do%20barema.pdf).

> **Regras da gravação:** vídeo gravado (ex.: Google Meet com tela compartilhada e câmeras ligadas), **no máximo 10 minutos**, **Lívia e Jean aparecendo em vídeo**, sem arguição e executando cada tarefa ao vivo na tela.

| Faixa | Papel da Lívia no Vídeo |
| --- | --- |
| **0:00 – 0:30** | Apresentar-se na abertura junto com o Jean e mostrar o diagrama da topologia (redes de dados vs. `eth0`). |
| **0:30 – 2:00** | Na **Tarefa 1**, executar `make down && make up` em sequência e mostrar o `traceroute` da filial passando por `r-filial` e `r-matriz`. |
| **2:00 – 3:30** | Conduzir a **Tarefa 2** inteira (`docker stop clab-cafeplanalto-r-filial`, problema único sem cascata no Zabbix, mapa vermelho, Telegram no celular, religamento e verificação de `ip route`). |
| **3:30 – 5:00** | Na **Tarefa 3**, acompanhar enquanto Jean demonstra erros 500 no Grafana/Prometheus/Loki. |
| **5:00 – 6:30** | Na **Tarefa 4**, mostrar a trigger do PostgreSQL disparando no Zabbix quando `clab-cafeplanalto-db` para. |
| **6:30 – 8:15** | Na **Tarefa 5**, executar `netem delay 300ms loss 5%` no `r-filial` com `ping` antes/depois, mostrar latência e perda ICMP no Zabbix, remover `netem` e confirmar normalização. |
| **8:15 – 9:45** | No **Bônus**, acompanhar enquanto Jean demonstra queda e recuperação do DNS. |

---

## Preparo Rápido Antes de Gravar

- Deixe o celular com o **Telegram** pronto para mostrar a notificação chegando na Tarefa 2 (`🔴 CAFÉ PLANALTO | INCIDENTE` e `🟢 CAFÉ PLANALTO | RESOLVIDO` no fuso `America/Bahia`).
- Deixe abertas no navegador em `:8080`:
  1. **Monitoring → Problems**
  2. **Monitoring → Maps → `Cafe Planalto - Topologia de Rede`**
  3. **Monitoring → Latest data** (pré-filtrado no host `r-filial`, busca `ICMP`, pronto para a Tarefa 5)

---

## Falas e Comandos por Trecho

### Abertura (`0:00 – 0:30`)
**Fala sugerida:** *"Olá professor, eu sou a Lívia, faço dupla com o Jean, e fiquei responsável pela infraestrutura Containerlab, roteamento estático, DNS, SNMP e monitoramento no Zabbix. Aqui no diagrama temos a Filial em 172.20.20.0/24 ligada via WAN 10.0.0.0/30 à Matriz, que concentra a LAN Serviços em 172.20.10.0/24 e a LAN Gerência em 172.20.99.0/24, mantendo o eth0 isolado só para gestão OOB."*

### Tarefa 1 — Reconstruir do Zero e Traceroute (`0:30 – 2:00`)
```bash
make down && make up
```
*(Jean executa o `POST /pedidos` da filial; em seguida, execute o `traceroute` no mesmo contêiner da filial:)*
```bash
sudo docker exec clab-cafeplanalto-cliente-carga traceroute -n -m 5 -w 1 -q 1 172.20.10.20
```
**Fala sugerida:** *"Rodamos make down e make up em sequência sem editar nada no meio: todos os 23 contêineres sobem com as rotas, IPs, observabilidade e provisionamento Z1 a Z8 automáticos. O traceroute a partir da filial confirma os três saltos pela rede de dados: 172.20.20.1 no r-filial, 10.0.0.1 no r-matriz e 172.20.10.20 no servidor web."*

### Tarefa 2 — Queda da Filial no Zabbix (`2:00 – 3:30`)
1. Com *Problems* e *Maps* abertos lado a lado, execute:
```bash
sudo docker stop clab-cafeplanalto-r-filial
```
2. Mostre no Zabbix: apenas **um único problema raiz** (`WAN: Enlace ou comunicacao com a Filial indisponivel` em `r-filial`, sem cascata nos hosts da filial), o mapa **`Cafe Planalto - Topologia de Rede`** mudando para vermelho e a notificação Telegram no celular.
3. Religue o roteador, confira as rotas estáticas e mostre a recuperação:
```bash
sudo bash scripts/caos.sh restore r-filial
sudo docker exec clab-cafeplanalto-r-filial ip route
```
**Fala sugerida:** *"Com as telas de Problemas e do Mapa abertas, derrubo o r-filial. Graças às dependências entre triggers e à supressão de interface redundante, aparece um único problema no Zabbix sem cascata, o mapa muda de cor e a notificação chega no Telegram no horário da Bahia. Ao religar o roteador, ip route confirma que as rotas estáticas para 172.20.10.0/24 e 172.20.99.0/24 voltaram e o Zabbix envia o alerta de recuperação."*

### Tarefa 4 — Trigger do PostgreSQL no Zabbix (`5:00 – 6:30`)
Enquanto Jean para `clab-cafeplanalto-db`:
- Mostre em **Monitoring → Problems** a trigger **`PostgreSQL: Banco de dados indisponivel (porta TCP 5432)`** disparando no host `db`, e depois desaparecendo quando o banco é religado.

**Fala sugerida:** *"No Zabbix, o simple check TCP na porta 5432 detecta imediatamente a parada do PostgreSQL no host db e dispara o trigger correspondente; ao religar o contêiner, o problema é resolvido automaticamente."*

### Tarefa 5 — Degradar WAN com `netem` e Medir no Zabbix (`6:30 – 8:15`)
1. Execute `ping` baseline, aplique a regra `netem` e confirme com `ping`:
```bash
sudo docker exec clab-cafeplanalto-cliente-carga ping -c 3 172.20.10.20
sudo docker exec clab-cafeplanalto-r-filial tc qdisc add dev eth1 root netem delay 300ms loss 5%
sudo docker exec clab-cafeplanalto-cliente-carga ping -c 4 172.20.10.20
```
2. Mostre em **Monitoring → Latest data** (host `r-filial`, filtro `ICMP`) o aumento de **`WAN: ICMP response time (10.0.0.2)`** para `~0.3 s` (`~300 ms`) e **`WAN: ICMP loss (10.0.0.2)`** marcando perda (~5%). *(Jean mostra o `p95` da loja subindo no Grafana.)*
3. Remova a regra e confirme a normalização:
```bash
sudo docker exec clab-cafeplanalto-r-filial tc qdisc del dev eth1 root
sudo docker exec clab-cafeplanalto-cliente-carga ping -c 3 172.20.10.20
```
**Fala sugerida:** *"Antes da regra, o ping da filial para a matriz é menor que 1 ms. Aplicando delay de 300 ms e perda de 5% com tc netem na eth1 do r-filial, o ping sobe para ~300 ms, e no Zabbix vemos tanto a latência quanto a perda no ICMP da WAN. Ao remover a regra com tc qdisc del, os valores retornam ao padrão normal."*
