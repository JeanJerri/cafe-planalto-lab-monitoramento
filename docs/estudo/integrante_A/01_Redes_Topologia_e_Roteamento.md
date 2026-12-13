# A1 — Redes, Topologia e Roteamento Estático

Este módulo explica a lógica do caminho de rede por onde os pedidos da **Café Planalto** e as coletas de monitoramento trafegam entre Filial e Matriz.

---

## 1. Interfaces (`eth0`, `eth1`, `eth2`), IPs Privados, WAN vs. LAN

### Por que isso existe?
Para dois equipamentos conversarem, **cada placa de rede** precisa de uma interface e de dois endereços diferentes:
- **Endereço MAC** (ex.: `a8:c1:ab:f7:dd:77`): identifica a placa dentro da **mesma rede local (LAN)**.
- **Endereço IP** (ex.: `172.20.10.21`): identifica cada interface em redes interligadas. Um servidor comum tem 1 IP na rede da empresa, enquanto o roteador tem **vários IPs**, um em cada rede que interliga.

### IPs privados que se repetem: quando pode e quando NÃO pode?
Os blocos **RFC 1918** (`10.0.0.0/8`, `172.16.0.0/12` e `192.168.0.0/16`) são reservados para redes internas (privadas):
- **Quando PODEM se repetir:** em redes totalmente **isoladas** entre si atrás de NAT/internet.
- **Quando NÃO PODEM se repetir:** quando **interligamos** redes por roteadores (como Matriz e Filial). Por isso usamos sub-redes distintas (`172.20.10.0/24` na LAN Serviços, `172.20.99.0/24` na LAN Gerência e `172.20.20.0/24` na LAN Filial).

### Para que serve a `eth0` vs. `eth1`, `eth2`, `eth3`?
- **`eth0` (Administração / Gerência fora de banda):** `172.30.0.0/24` — usada apenas para administração (`docker exec`, acesso local no host). **É proibida para tráfego da loja ou coleta do Zabbix/Prometheus.**
- **`eth1`, `eth2`, `eth3` (Redes reais do projeto):**
  - Servidores e clientes (`dns`, `web`, `api`, `db`, `cliente-carga`, `sonda`) possuem `eth0` (administração) e `eth1` (rede de dados da empresa).
  - `r-matriz` possui `eth1` (**WAN**), `eth2` (**LAN Serviços**) e `eth3` (**LAN Gerência**).
  - `r-filial` possui `eth1` (**WAN**) e `eth2` (**LAN Filial**).

### WAN vs. LAN
- **LAN (*Local Area Network*):** interfaces voltadas para dentro de uma unidade (`172.20.10.0/24`, `172.20.99.0/24`, `172.20.20.0/24`).
- **WAN (*Wide Area Network*):** o enlace ponto a ponto (`eth1`, `10.0.0.0/30`) que interliga `r-filial` e `r-matriz` simulando a conexão entre as duas unidades.

### Onde está e como validar (10 segundos)
Em [`integrante_A/infra/topology.integracao.yml`](../../../integrante_A/infra/topology.integracao.yml), o bloco `links:` define cada ligação (ex.: `["r-matriz:eth1", "r-filial:eth1"]`).
Rodando `sudo docker exec clab-cafeplanalto-r-matriz ip -br addr`, você confere cada interface e seu IP.

---

## 2. Máscara CIDR (`/24`, `/30`, `/16`) — A Conta dos Bits — e Gateway

Um endereço IPv4 tem **32 bits no total**. O sufixo `/N` indica quantos bits identificam a **rede** e quantos (`h = 32 - N`) identificam **hosts** ($2^h - 2$ endereços usáveis, descontando rede e broadcast):

| CIDR | Bits travados (`N`) | Máscara decimal | Bits livres (`h = 32 - N`) | Total ($2^h$) | Usáveis ($2^h - 2$) | Onde usamos no projeto |
| --- | --- | --- | --- | --- | --- | --- |
| **`/24`** | `24` | `255.255.255.0` | `8` bits | $2^8 = 256$ | `254` (`.1` a `.254`) | Nossas 3 LANs (`172.20.10.x`, `.20.x`, `.99.x`) |
| **`/30`** | `30` | `255.255.255.252` | `2` bits | $2^2 = 4$ | `2` (`.1` e `.2`) | Cabo WAN (`10.0.0.0/30`: `.1` matriz, `.2` filial, sem desperdício) |
| **`/16`** | `16` | `255.255.0.0` | `16` bits | $2^{16} = 65.536$ | `65.534` | Rota resumida `172.20.0.0/16` (engloba todas as LANs da empresa) |

### O que é o Gateway e como funciona na prática?
Quando `cliente-carga` (`172.20.20.20`) envia um pedido para `172.20.10.20` (outra sub-rede), ele entrega o pacote ao **Gateway `.1`** da própria LAN (`172.20.20.1` na Filial; `172.20.10.1` e `172.20.99.1` na Matriz). Em [`integrante_A/infra/topology.integracao.yml`](../../../integrante_A/infra/topology.integracao.yml):
1. O roteador recebe `.1` na interface da LAN (`ip addr add 172.20.20.1/24 dev eth2`).
2. Cada host da LAN recebe rotas estáticas para `172.20.0.0/16` e `10.0.0.0/30` apontando `via` seu gateway `.1` pela `eth1`.

---

## 3. Switch/Bridge (Camada 2) vs. Roteador (Camada 3) e `ip_forward=1`

- **Switch / Bridge Linux (`sw-servicos`, `sw-filial`, `sw-gerencia`):** opera na **Camada 2** encaminhando quadros dentro da **mesma LAN** pela tabela de endereços MAC (sem IP configurado nas bridges em [`topology.integracao.yml`](../../../integrante_A/infra/topology.integracao.yml)).
- **Roteador (`r-matriz`, `r-filial`):** opera na **Camada 3**, consultando o IP de destino e encaminhando pacotes entre redes distintas.
- **`sysctl -w net.ipv4.ip_forward=1`:** por padrão, o Linux descarta pacotes destinados a terceiros (`ip_forward = 0`). Ativar `ip_forward=1` habilita os contêineres Alpine a rotear entre WAN e LANs.

### Valide + "E se eu tirasse isso?"
```bash
sudo docker exec clab-cafeplanalto-r-matriz sysctl net.ipv4.ip_forward
# Esperado: net.ipv4.ip_forward = 1
```
Se fosse `0`, nenhum pedido da Filial atravessaria os roteadores até a Matriz.

---

## 4. Tabela de Rotas Estáticas e *Longest Prefix Match*

### Como o Linux garante que o pacote saia pela `eth1` e nunca pela `eth0`?
Nos nós Containerlab há duas rotas possíveis:
- `default via 172.30.0.1 dev eth0` (`/0` — genérica)
- `172.20.0.0/16 via 172.20.20.1 dev eth1` e `10.0.0.0/30 via 172.20.20.1 dev eth1` (`/16` e `/30` — específicas)

Pela regra do **Longest Prefix Match**, vence sempre a rota com o maior prefixo (`/`): `/16` e `/30` vencem `/0`, forçando o tráfego interno pela `eth1`.

### A viagem completa de `cliente-carga` (`172.20.20.20`) até `web` (`172.20.10.20`)
```text
[cliente-carga] ──(eth1)──► [sw-filial] ──► [r-filial] ──(WAN 10.0.0.0/30)──► [r-matriz] ──► [sw-servicos] ──► [web]
  172.20.20.20                             172.20.20.1   10.0.0.2 -> 10.0.0.1    10.0.0.1                       172.20.10.20
```

### Valide em 10 segundos (`ping` e `traceroute` — Tarefa 1)
- `ping -c 2 172.20.10.20`: cada roteador subtrai `1` do `TTL` inicial (`64`), chegando com **`ttl=62`**.
- `traceroute -n 172.20.10.20`: comprova exatamente os **3 saltos** da Tarefa 1:
  1. `172.20.20.1` (`r-filial`)
  2. `10.0.0.1` (`r-matriz`)
  3. `172.20.10.20` (`web`)

---

## 5. Ciclo de Vida de Interfaces e Rotas ao Parar um Nó (Tarefa 2)

Quando derrubamos o roteador da filial com `sudo docker stop clab-cafeplanalto-r-filial` (Tarefa 2 do novo barema):
1. O namespace de rede do contêiner é encerrado, removendo os enlaces `veth` (`eth1` WAN e `eth2` `sw-filial`) e as rotas em memória.
2. Ao religar o roteador, não basta apenas `docker start`: é necessário reanexar os enlaces (`containerlab deploy`), reaplicar os IPs (`10.0.0.2/30` em `eth1`, `172.20.20.1/24` em `eth2`), ativar `ip_forward=1`, readicionar as rotas estáticas (`172.20.10.0/24` e `172.20.99.0/24 via 10.0.0.1`) e iniciar o `snmpd` — processo automatizado por `scripts/caos.sh restore t2` (ou `integrante_A/start-lab.sh`), e confirmado no vídeo com `docker exec clab-cafeplanalto-r-filial ip route`.
