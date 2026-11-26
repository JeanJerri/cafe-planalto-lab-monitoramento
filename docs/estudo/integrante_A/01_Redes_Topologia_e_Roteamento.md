# A1 — Redes, Topologia e Roteamento Estático (Do Zero)

Mesmo que a topologia de rede seja tarefa da Integrante A, você precisa entender **a lógica do caminho** por onde os pedidos da sua loja trafegam. Vamos aprender acompanhando a viagem de **um único pacote** saindo da Filial até a Matriz.

---

## 1. Interfaces (`eth0`, `eth1`, `eth2`), IPs Privados, WAN vs. LAN

### Por que isso existe?
Para dois equipamentos conversarem, **cada placa de rede** precisa de uma "tomada" física ou virtual (interface) e de dois endereços diferentes:
- **Endereço MAC** (ex.: `a8:c1:ab:f7:dd:77`): é o "CPF gravado na placa de rede". Ele só serve para entregar um pacote **dentro da mesma rede local (LAN)**.
- **Endereço IP** (ex.: `172.20.10.21`): é o "CEP + número da casa". Ele não identifica só roteadores — **identifica cada interface de todo computador, servidor e roteador**. A diferença é que um servidor comum tem 1 IP na rede da empresa, enquanto o roteador tem **vários IPs**, um em cada rede que ele interliga.

### IPs privados que se repetem: quando pode e quando NÃO pode?
Os blocos chamados **RFC 1918** (`10.0.0.0/8`, `172.16.0.0/12` e `192.168.0.0/16`) são reservados para redes internas (privadas):
- **Quando PODEM se repetir:** em redes totalmente **isoladas** entre si atrás de um roteador com NAT/internet. Por exemplo, a sua casa e a casa do seu vizinho usam `192.168.0.x` ou `192.168.1.x` ao mesmo tempo sem conflito porque uma não enxerga a outra por dentro.
- **Quando NÃO PODEM se repetir:** quando você **interliga** redes diferentes por roteadores (como a Matriz e a Filial da nossa empresa). Se a Matriz e a Filial usassem a mesma faixa `172.20.10.0/24`, o roteador não saberia se `172.20.10.20` está na Matriz ou na Filial! Por isso usamos sub-redes diferentes (`172.20.10.0/24` na Matriz Serviços, `172.20.99.0/24` na Matriz Gerência e `172.20.20.0/24` na Filial).
- **Quando precisamos deixar de usar IPs privados (e usar IP público):** apenas quando um servidor precisa ser acessado **diretamente pela internet pública** sem passar por um roteador fazendo NAT/redirecionamento (como um site real na nuvem) — os provedores não roteiam faixas privadas (`10.x`, `172.16-31.x`, `192.168.x`) na internet aberta. No nosso projeto, tudo é rede corporativa interna, então todos os endereços são privados.

### Para que serve a `eth0` e o que significa "administração"?
No Linux, cada entrada de cabo ganha um nome (`eth0`, `eth1`, `eth2`...):
- **`eth0` (Administração / Gerência fora de banda):** no mundo real, grandes equipamentos têm uma porta separada para o técnico entrar e configurar o aparelho sem misturar com o tráfego dos clientes. No Containerlab/Docker, a `eth0` (`172.30.0.0/24`) cumpre exatamente esse papel administrativo: serve para você rodar `docker exec`, abrir o navegador no Windows (`localhost:8080`, `:3000`), baixar pacotes (`apk add`) e enviar e-mail SMTP pela internet. **Ela é proibida para tráfego da loja ou coleta do Zabbix/Prometheus** (para não burlar o caminho dos roteadores).
- **`eth1`, `eth2`, `eth3` (Redes reais do projeto):** são as portas que simulam os cabos da empresa:
  - Um servidor comum (`api` ou `cliente-carga`) tem **2 entradas**: `eth0` (administração) e `eth1` (rede da empresa).
  - O roteador `r-matriz` tem **4 entradas**: `eth0` (administração), `eth1` (**WAN**), `eth2` (**LAN Serviços**) e `eth3` (**LAN Gerência**).

### WAN é só a entrada da internet? E o que é LAN?
- **LAN (*Local Area Network*):** são as portas voltadas para **dentro** de um prédio/unidade, ligando os computadores e servidores locais (`172.20.10.0/24`, `172.20.99.0/24`, `172.20.20.0/24`).
- **WAN (*Wide Area Network*):** no roteador da sua casa, realmente é a porta onde chega o cabo da operadora de internet. Mas o conceito mais amplo de **WAN** é o enlace que **liga duas redes fisicamente ou logicamente separadas** (como dois prédios em cidades diferentes). No nosso projeto, a porta `eth1` (`10.0.0.0/30`) é a **WAN corporativa** ligando a Filial à Matriz — ela interliga as duas unidades mesmo sem depender da internet pública.

### Onde está e como validar (10 segundos)
Em [`integrante_A/infra/topology.yml`](../../integrante_A/infra/topology.yml), cada bloco `links:` liga duas pontas (ex.: `["r-matriz:eth1", "r-filial:eth1"]`).
Ao rodar `sudo docker exec clab-cafeplanalto-r-matriz ip -br addr`, você vê cada placa e o IP colado nela.

---

## 2. Máscara CIDR (`/24`, `/30`, `/16`) — A Conta dos Bits — e Gateway

### Por que isso existe e como fazer a conta?
Quando você lê `172.20.10.21/24`, precisa descobrir qual parte é o **"nome da rua (rede)"** e qual parte é o **"número da casa (host)"**.

Um endereço IPv4 sempre tem **32 bits no total** (divididos em 4 octetos de 8 bits cada: `8 + 8 + 8 + 8 = 32`). O número depois da barra (`/N`) diz **quantos bits da esquerda estão TRAVADOS para a rede**:
- **Bits travados (rede):** `N`
- **Bits livres (hosts):** `h = 32 - N`
- **Total de endereços na sub-rede:** $2^h$
- **Endereços usáveis em aparelhos:** $2^h - 2$ *(tiramos `2` porque o primeiro endereço é o **nome da rede** e o último é o **broadcast** — "falar com todo mundo daquela rede ao mesmo tempo")*.

Veja a conta aplicada às 3 máscaras que usamos no projeto:

| CIDR | Bits travados (`N`) | Máscara decimal | Bits livres (`h = 32 - N`) | Total ($2^h$) | Usáveis ($2^h - 2$) | Onde usamos no projeto |
| --- | --- | --- | --- | --- | --- | --- |
| **`/24`** | `24` (`11111111.11111111.11111111.00000000`) | `255.255.255.0` | `32 - 24 = 8` bits | $2^8 = 256$ | `254` (`.1` a `.254`) | Nossas 3 LANs (`172.20.10.x`, `.20.x`, `.99.x`) |
| **`/30`** | `30` (`11111111.11111111.11111111.11111100`) | `255.255.255.252` | `32 - 30 = 2` bits | $2^2 = 4$ | `2` (`.1` e `.2`) | Cabo WAN (`10.0.0.0/30`: `.0` rede, `.1` matriz, `.2` filial, `.3` broadcast) |
| **`/16`** | `16` (`11111111.11111111.00000000.00000000`) | `255.255.0.0` | `32 - 16 = 16` bits | $2^{16} = 65.536$ | `65.534` | Rota resumida `172.20.0.0/16` (engloba todas as LANs da empresa!) |

> **Pergunta certa da prova:** *"Por que a WAN usa `/30` e não `/24`?"*
> Porque com `/30` sobram apenas `2` bits livres ($2^2 - 2 = 2$ IPs usáveis): exatamente as `2` pontas do cabo entre `r-matriz` (`10.0.0.1`) e `r-filial` (`10.0.0.2`), sem desperdiçar 252 IPs.

### O que é o Gateway e como ele é configurado na prática?
Se o `cliente-carga` (`172.20.20.20`) quer falar com alguém da mesma rua (`172.20.20.30`), ele entrega direto. Mas se quer falar com outra rua (`172.20.10.21`), ele entrega na portaria da própria rua: o **Gateway**, que aqui fica no IP **`.1`** (`172.20.20.1` na Filial; `172.20.10.1` e `172.20.99.1` na Matriz).

Na prática, configurar um gateway sempre tem **2 passos** (você pode vê-los prontos em [`integrante_A/infra/topology.yml`](../../integrante_A/infra/topology.yml)):
1. **No roteador** (criar a portaria dando o IP `.1` na placa daquela LAN):
   ```bash
   ip addr add 172.20.20.1/24 dev eth2   # feito no r-filial
   ```
2. **Nos servidores/clientes da LAN** (avisar *"para sair da rua, mande `via` esse IP pela `eth1`"*):
   ```bash
   ip route add 172.20.0.0/16 via 172.20.20.1   # feito no cliente-carga (e equivalente no compose!)
   ```
   *(Em uma rede doméstica comum, quando o servidor não tem `eth0` separada, o comando costuma ser `ip route add default via 192.168.0.1` — o famoso "Gateway Padrão" que o Wi-Fi entrega via DHCP. Aqui usamos `172.20.0.0/16` e `10.0.0.0/30` em vez de `default` para não conflitar com a `eth0`.)*

---

## 3. Switch/Bridge (Camada 2) vs. Roteador (Camada 3) e `ip_forward=1`

### O Switch / Bridge Linux é igual a um switch físico real? Ele usa IP local?
**Sim! O `kind: bridge` do Linux funciona exatamente como um switch físico real de Camada 2** (só que rodando em software no kernel em vez de uma caixa de metal com portas RJ45).

E atenção a um mito muito comum: **um switch puro NÃO usa endereços IP locais para encaminhar tráfego!** Ele trabalha olhando a **tabela de endereços MAC** (sabe em qual porta física cada computador está plugado). Se você abrir [`integrante_A/infra/topology.yml`](../../integrante_A/infra/topology.yml), verá que `sw-servicos`, `sw-filial` e `sw-gerencia` **não têm nenhum IP configurado**!

Por que tanta gente acha que switch tem IP padrão (tipo `192.168.0.1`)? Por dois motivos do dia a dia:
1. O aparelho Wi-Fi de casa é **3 em 1** (Roteador + Switch + Antena Wi-Fi na mesma caixinha) — quem tem o IP `192.168.0.1` é a **parte roteador**, não o switch.
2. Switches empresariais "gerenciáveis" podem receber **1 IP opcional só para você abrir a tela de configuração deles**, mas o trabalho de ligar os cabos continua sendo 100% por MAC.

Resumo direto:
- **Switch / Bridge Linux (`sw-servicos`, `sw-filial`, `sw-gerencia`):** é como uma **régua de tomadas inteligente** (Camada 2). Só liga aparelhos da **mesma LAN** olhando endereços MAC. Ele não entende IP de outra rede.
- **Roteador (`r-matriz`, `r-filial`):** é o **cruzamento entre redes** (Camada 3). Ele olha o IP de destino e decide por qual cabo (`eth1`, `eth2` ou `eth3`) o pacote deve seguir.

### Por que precisamos de `sysctl -w net.ipv4.ip_forward=1`?
Por segurança, um Linux comum nasce **proibido de repassar pacotes** (`ip_forward = 0`): se chegar um pacote na `eth2` com destino à `eth1`, ele joga no lixo. Ligar `ip_forward=1` no kernel transforma o contêiner Alpine em um roteador de verdade.

### Valide + "E se eu tirasse isso?"
```bash
sudo docker exec clab-cafeplanalto-r-matriz sysctl net.ipv4.ip_forward
# Tem que mostrar: net.ipv4.ip_forward = 1
```
**Se fosse `0`:** o `ping` da Filial chegaria no `r-filial` e morreria lá mesmo — nenhum pedido atravessaria a WAN.

---

## 4. Tabela de Rotas Estáticas e *Longest Prefix Match*

### Como o Linux decide entre `eth0` (proibida) e `eth1` (correta)?
Olhe o `ip route` real de qualquer servidor nosso:
- `default via 172.30.0.1 dev eth0` → vale para **qualquer IP do mundo** (`/0` = 0 bits fixos = super genérica).
- `172.20.0.0/16 via 172.20.20.1 dev eth1` → vale especificamente para a rede da empresa (`/16` = 16 bits fixos).

**Regra do Linux (*Longest Prefix Match*):** quando duas placas servem para o mesmo destino, **sempre vence a rota mais específica (maior número depois da `/`)**! Como `/16` vence `/0`, o pacote é obrigado a sair pela `eth1`!

### A viagem completa de `cliente-carga` (`172.20.20.20`) até `api` (`172.20.10.21`)
```text
[cliente-carga] ──(eth1)──► [sw-filial] ──► [r-filial] ──(WAN 10.0.0.0/30)──► [r-matriz] ──► [sw-servicos] ──► [api]
  172.20.20.20                             172.20.20.1   10.0.0.2 -> 10.0.0.1    10.0.0.1                       172.20.10.21
```

### Valide em 10 segundos (`ping` e `traceroute`)
1. `ping -c 2 172.20.10.21`: no Linux, todo pacote nasce com **`TTL = 64`** (um contador que evita pacotes rodando em círculo para sempre). Cada roteador subtrai `1`. Como atravessamos `r-filial` e `r-matriz` (2 roteadores), o ping chega com **`ttl=62`**.
2. `traceroute -n 172.20.10.21`: ele envia pacotes testando 1 salto, 2 saltos, 3 saltos. Cada roteador responde com o IP da **porta de entrada** por onde o pacote chegou nele:
   - Salto 1: `172.20.20.1` (`eth2` do `r-filial`)
   - Salto 2: `10.0.0.1` (`eth1` do `r-matriz`)
   - Salto 3: `172.20.10.21` (`api`)

---

## 5. Falha 1 (`eth1 down`) vs. Falha 2 (`ip route del`) — Qual a diferença?

| Falha simulada | O que muda na prática | Como o Zabbix/Prometheus enxerga |
| --- | --- | --- |
| **Falha 1:** `ip link set eth1 down` | "Desplugou o cabo" da placa `eth1`. *(Atenção: o Linux apaga automaticamente as rotas estáticas que saíam por ela; ao religar `up`, é preciso readicionar as rotas!)* | SNMP mostra interface **`DOWN`**, ping falha e sonda some (`up == 0`). |
| **Falha 2:** `ip route del 172.20.20.0/24` | O cabo continua ligado, mas "arrancaram a placa de trânsito" na tabela do roteador. | SNMP continua **`UP`**, mas o ping e a loja falham porque o roteador não sabe o caminho de volta. |

---

## 6. Simulado Rápido (Responda sem olhar)
1. Por que a WAN usa `/30`? *(2 pontas utilizáveis + rede + broadcast = 4 IPs, zero desperdício.)*
2. Para que serve `net.ipv4.ip_forward=1`? *(Permite ao kernel Linux repassar pacotes entre placas; sem ele o roteador descarta tráfego de terceiros.)*
3. Como sabemos que o tráfego atravessou os 2 roteadores e não vazou pela `eth0`? *(Pelo `traceroute` mostrando `172.20.20.1 → 10.0.0.1`, pelo `ttl=62` no `ping`, e porque ao derrubar `eth1` o `ping` perde 100%.)*
