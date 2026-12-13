# A2 — DNS (CoreDNS), SNMP v2c e Zabbix

Este módulo explica as três peças centrais da camada de serviços e monitoramento da **Integrante A**: resolução de nomes com CoreDNS, coleta SNMP v2c nos roteadores e organização da pilha Zabbix 8.0 LTS.

---

## 1. DNS Interno com CoreDNS (`cafeplanalto.lab`)

### 1) Por que isso existe?
O **DNS (*Domain Name System*)** traduz nomes legíveis (`loja.cafeplanalto.lab`) para endereços IP (`172.20.10.20`) na **porta `53` (UDP/TCP)**.

### 2) Como a consulta chega até o CoreDNS?
- **Apenas o serviço `dns` lê o `Corefile.integracao`:** ao subir, [`integrante_A/dns/Corefile.integracao`](../../../integrante_A/dns/Corefile.integracao) é montado em `/etc/coredns/Corefile` e o CoreDNS escuta na porta `53` do IP **`172.20.10.10`**.
- **Os clientes chegam até `172.20.10.10:53` por dois meios:**
  1. **Automático (`/etc/resolv.conf`):** configurado via `dns: servers: [172.20.10.10]` em [`topology.integracao.yml`](../../../integrante_A/infra/topology.integracao.yml), usado por `curl`, `k6` (`cliente-carga`) e navegador interno.
  2. **Direto:** usado por `dig @172.20.10.10`, pela sonda Blackbox DNS (`172.20.10.10:53`) e pelo item `net.dns` do Zabbix.

```text
[cliente-carga / sonda] quer abrir http://loja.cafeplanalto.lab
  1) Consulta /etc/resolv.conf -> descobre DNS 172.20.10.10
  2) Envia pacote UDP :53 (r-filial -> WAN -> r-matriz -> dns 172.20.10.10:53)
  3) CoreDNS lê Corefile.integracao e responde: "172.20.10.20"
  4) O cliente abre HTTP em 172.20.10.20:80 (web)
```

### 3) Onde está no projeto?
Em [`integrante_A/dns/Corefile.integracao`](../../../integrante_A/dns/Corefile.integracao), mapeando `loja.cafeplanalto.lab` → `172.20.10.20`, `api.cafeplanalto.lab` → `172.20.10.21` e `db.cafeplanalto.lab` → `172.20.10.22`.

### 4) Valide em 10 segundos + "E se eu tirasse isso?" (Bônus)
```bash
sudo docker exec clab-cafeplanalto-cliente-carga dig @172.20.10.10 loja.cafeplanalto.lab +short
# Esperado: 172.20.10.20
```
Se o contêiner `clab-cafeplanalto-dns` parar (**Tarefa Bônus**), o acesso por nome `http://loja.cafeplanalto.lab/health` falha, mas o acesso direto pelo IP (`-H 'Host: loja.cafeplanalto.lab' http://172.20.10.20/health`) continua respondendo `200 OK` e a sonda Blackbox DNS cai de `1` para `0`.

---

## 2. SNMP v2c, Descoberta Automática (`LLD`) e ICMP da WAN

### 1) Por que isso existe?
Em **roteadores**, não instalamos um agente pesado: usamos o protocolo universal **SNMP** (porta **UDP `161`**) para ler contadores de tráfego, erros e estado operacional das interfaces.

### 2) Como funciona?
- **`snmpd` (no roteador):** responde na porta UDP `161` às consultas do Zabbix Server.
- **`community`:** chave de leitura compartilhada (`rocommunity <senha> 172.20.99.0/24`).
- **`LLD` (*Low-Level Discovery*):** o template customizado faz varredura automática a cada **`2m`** filtrando `{#IFNAME}` pela regex **`^eth[1-9][0-9]*$`** — descobrindo `eth1`, `eth2`, `eth3` automaticamente e **ignorando a `eth0` proibida**.
- **ICMP da WAN (Tarefa 5):** o Zabbix mede `icmppingsec[10.0.0.2,...]` e `icmppingloss[10.0.0.2,...]` em janela de `15s` (e 100 pacotes na métrica de perda/latência), capturando imediatamente os `~300 ms` e `~5%` de perda ao aplicar `tc netem` no `r-filial`.

### 3) Onde está no projeto?
- `r-matriz` escuta em **`172.20.99.1:161`** (`LAN Gerência`) e `r-filial` escuta em **`10.0.0.2:161`** (obrigando o Zabbix `172.20.99.10` a atravessar a WAN!).
- [`integrante_A/zabbix/templates/template_net_generic_snmp_custom.yaml`](../../../integrante_A/zabbix/templates/template_net_generic_snmp_custom.yaml) + [`scripts/provision-zabbix.py`](../../../scripts/provision-zabbix.py).

### 4) Valide em 10 segundos + "E se a WAN cair?"
```bash
COMMUNITY=$(cat integrante_A/snmp/.community)
sudo docker exec clab-cafeplanalto-host-gerencia snmpwalk -v2c -c "$COMMUNITY" 10.0.0.2 system
```
Quando `r-filial` cai, o `snmpwalk` sofre timeout porque nenhuma coleta passa pela `eth0`.

---

## 3. A Pilha Zabbix (`172.20.99.10–13`) e Dependência de Trigger (Tarefa 2)

### Como os 4 contêineres em `integrante_A/zabbix/` trabalham juntos
1. **`postgres-server` (`.12`):** banco PostgreSQL 17 persistente (`cafeplanalto-zabbix-postgres-data`).
2. **`zabbix-server` (`.10`):** motor de coleta SNMP/Agent/ICMP/Simple Check (`ZBX_STARTPINGERS: "3"`, DNS `172.20.10.10`, ligado à `macvlan` `zabbix-gerencia` sem `eth0`).
3. **`zabbix-web` (`.11`):** interface web em `http://127.0.0.1:8080` (`Admin` / `zabbix`).
4. **`telegram-proxy` (`.13`):** proxy Squid (`docker-compose.override.yml`) na porta `3128` permitindo saída HTTPS apenas do `zabbix-server` para `api.telegram.org:443`.

### Dependência de Trigger e supressão de alerta redundante (Tarefa 2)
Se o `r-filial` parar (`docker stop clab-cafeplanalto-r-filial`), os hosts atrás dele (`cliente-carga` e `sonda`) também ficam sem resposta ICMP, e a interface `eth1` do `r-matriz` perderia link. Para mostrar **um único problema raiz** na tela *Problems* sem cascata:
- As triggers de `cliente-carga`, `sonda` e itens ICMP/SNMP secundários de `r-filial` dependem da trigger raiz `WAN: Enlace ou comunicacao com a Filial indisponivel` (`max(/r-filial/icmpping,#3)=0`).
- A macro `{$IFCONTROL:"eth1"} = "0"` suprime o alerta redundante de interface `eth1` para que apenas o incidente único do `r-filial` apareça e notifique no Telegram.
