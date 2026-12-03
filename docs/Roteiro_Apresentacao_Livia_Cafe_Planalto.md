# Café Planalto: apresentação da Lívia

**Roteiro de fala, navegação e demonstração**

Use as falas sugeridas durante o ensaio. As instruções, comandos, resultados esperados e observações servem de apoio; não precisam ser lidos ao professor.

Plano principal: sete minutos de Lívia e sete de Jean, conforme a proposta da dupla. É uma adaptação: o enunciado distribui três minutos para arquitetura, três para infraestrutura, quatro para Zabbix e quatro para Prometheus/Grafana. Os seis minutos finais são conduzidos pelo professor. [1]

| Quando | Sua atuação |
| --- | --- |
| 0:00-1:30 | Apresentar a empresa, a topologia, as redes e as ferramentas. |
| 1:30-3:00 | Demonstrar rotas, percurso da filial, DNS e acesso ao catálogo. |
| 3:00-7:00 | Mostrar coleta, cenário web, alertas, mapa e dashboard do Zabbix. |
| 7:00-14:00 | Jean apresenta aplicação e observabilidade; você acompanha. |
| 14:00-18:00 | Explicar os sinais no Zabbix durante as falhas sorteadas. |
| 18:00-20:00 | Responder à arguição individual sobre a parte não apresentada. |

### Antes do cronômetro

- Deixe o ambiente em execução e confira as coletas recentes. Este documento não confirma o estado atual do seu computador.
- Abra o diagrama, a tabela de IPs/rotas, o terminal, as telas do Zabbix e o Telegram. Jean prepara suas telas e a criação de um pedido a partir da filial.
- Faça uma passagem completa pelos mesmos comandos e filtros antes de apresentar. A demonstração ao vivo deve usar resultados atuais, não saídas antigas como se fossem novas.
- Resolva a comprovação de I3 antes do ensaio final: recuperação de uma instalação existente não comprova implantação completa do zero. Veja a seção 8.

Fontes: [1] enunciado, páginas 8-14; [2] README da Integrante A v3; [3] registros de execução enviados na conversa. As fontes e seus limites estão ao final.

## 1. Abertura e arquitetura - 0:00 a 1:30

### 0:00-0:20: Apresente o objetivo

Na tela: diagrama do projeto. Aponte primeiro a matriz e a filial.

**Fala sugerida:** *“Nosso projeto representa a Café Planalto, uma empresa com matriz e filial ligadas por uma WAN. O objetivo foi acompanhar a rede e a loja virtual, identificar falhas e avisar a equipe. Eu vou apresentar a infraestrutura e o Zabbix; depois, o Jean apresenta a aplicação e a observabilidade.”*

### 0:20-1:00: Explique os segmentos e o caminho

Aponte as três LANs e o enlace entre os roteadores. A tabela serve para conferir os endereços, sem recitar todos.

| Segmento | Rede | Elementos principais |
| --- | --- | --- |
| Serviços | 172.20.10.0/24 | DNS .10, Web .20, API .21 e banco .22 |
| Filial | 172.20.20.0/24 | Cliente de carga .20 e sonda .30 |
| Gerência | 172.20.99.0/24 | Zabbix, Prometheus, Grafana e outros serviços de monitoramento |
| WAN | 10.0.0.0/30 | r-matriz .1 e r-filial .2 |
| Administração OOB | 172.30.0.0/24 | Administração dos nós do Containerlab |

**Fala sugerida:** *“Na matriz, a LAN Serviços contém DNS, Web, API e banco de dados. A LAN Gerência reúne as ferramentas de monitoramento. Na filial ficam o gerador de carga e a sonda. O cliente consulta o DNS e acessa o Web atravessando os dois roteadores. O Web encaminha a requisição à API, que consulta ou grava no banco.”*

### 1:00-1:30: Diferencie as ferramentas

**Fala sugerida:** *“O Docker executa os contêineres. O Containerlab cria a topologia e seus enlaces. O Compose organiza as pilhas de serviços. Usamos rotas estáticas entre as redes. A coleta usa os endereços das redes de dados, para que uma falha na WAN seja percebida; a rede administrativa fica separada.”*

Base: arquitetura descrita no README [2] e endereçamento do enunciado [1]. No seu Zabbix Server, a interface chamada eth0 pertence à LAN Gerência; a identificação da rede depende do endereço e da ligação, não apenas do nome da interface.

## 2. Terminal - 1:30 a 3:00

Execute estes blocos no Ubuntu. Eles consultam o estado e fazem requisições de teste. Comandos DNS/HTTP pressupõem as ferramentas conferidas previamente; as alternativas estão na seção 7.

### 1:30-1:55: Mostre as rotas

```bash
sudo docker exec clab-cafeplanalto-r-matriz ip route show

sudo docker exec clab-cafeplanalto-r-filial ip route show
```

Aponte: matriz → 172.20.20.0/24 via 10.0.0.2; filial → 172.20.10.0/24 e 172.20.99.0/24 via 10.0.0.1.

**Fala sugerida:** *“Estas rotas indicam como alcançar as redes da outra unidade. A matriz encaminha o tráfego destinado à LAN da filial para 10.0.0.2. A filial alcança as redes da matriz por 10.0.0.1.”*

### 1:55-2:20: Comprove o percurso

```bash
sudo docker exec clab-cafeplanalto-cliente-carga \
  traceroute -n -m 5 -w 1 -q 1 172.20.10.20
```

Resultado esperado no ambiente saudável: 172.20.20.1, depois 10.0.0.1, depois 172.20.10.20.

**Fala sugerida:** *“O teste parte do cliente da filial. Os saltos mostram o roteador da filial, o roteador da matriz e o servidor Web. Isso corresponde ao caminho da topologia.”*

### 2:20-2:40: Comprove o DNS

```bash
sudo docker exec clab-cafeplanalto-cliente-carga \
  dig @172.20.10.10 loja.cafeplanalto.lab A \
  +noall +answer +time=2 +tries=1
```

**Fala sugerida:** *“O CoreDNS traduz o nome da loja para 172.20.10.20, que é o endereço do servidor Web.”*

### 2:40-3:00: Acesse o catálogo pela filial

```bash
sudo docker exec clab-cafeplanalto-cliente-carga \
  curl -sS --connect-timeout 2 --max-time 5 -i \
  http://loja.cafeplanalto.lab/produtos
```

**Fala sugerida:** *“Agora o cliente acessa o catálogo pelo nome da loja. A resposta HTTP 200 e os produtos demonstram o acesso à aplicação a partir da filial.”*

Mostre 200 somente se a resposta atual tiver esse código. Este GET não comprova a criação de pedido de A1; Jean deve demonstrar o POST validado a partir da filial. Um acesso pelo navegador via gateway local não comprova, sozinho, a origem na filial. [1-3]

## 3. Zabbix: coleta - 3:00 a 4:30

Abra http://localhost:8080 e use as abas já preparadas. Os menus podem estar em português ou inglês. Em Coleta de dados → Hosts ficam os atalhos Itens, Triggers, Descoberta e Web. [4]

### 3:00-3:25: Hosts e agentes - Z1/Z2

Abra Coleta de dados → Hosts. Mostre dns, web, api, db, r-matriz e r-filial, com interfaces e templates. Deixe os componentes em contêineres conferidos na preparação.

**Fala sugerida:** *“O Zabbix Server recebe as medições e avalia os alertas. Nos servidores da matriz usamos Agent 2, com templates Linux e os específicos de Nginx e PostgreSQL. Nos roteadores usamos SNMP.”*

O que conferir: disponibilidade da interface de coleta e associação dos templates. Verde no agente ou no SNMP demonstra disponibilidade dessa coleta; a operação da loja será testada no cenário web.

### 3:25-4:05: SNMP e descoberta automática - Z3

Na linha de r-matriz, abra Descoberta e mostre Network interfaces discovery. Depois, vá à aba preparada de Monitoramento → Dados recentes, filtrada pelos roteadores e itens de interfaces. [4-5]

Mostre a regra habilitada, itens descobertos para eth1/eth2/eth3 conforme o roteador, valores recentes de tráfego, estado e erros. Em r-filial existem eth1 e eth2 na rede de dados.

**Fala sugerida:** *“A descoberta automática identifica as interfaces e cria itens a partir de protótipos. Coletamos tráfego, erros e estado operacional. Nos indicadores principais do mapa, também usamos consultas pelo nome da interface, porque o índice pode mudar quando os enlaces são recriados.”*

A regra LLD e os itens personalizados são recursos diferentes. wan.rx[eth1] e wan.tx[eth1] ajudam a manter os indicadores do mapa, mas não substituem a demonstração da descoberta. Confira o horário da última coleta. [2-3,5]

### 4:05-4:30: ICMP - Z4

Mostre o gráfico já aberto de latência/perda da WAN ou do r-filial. Use uma janela recente e deixe visíveis os valores atuais.

**Fala sugerida:** *“O ICMP verifica a resposta do destino, o tempo de resposta e a perda de pacotes. Ele complementa o SNMP: uma interface pode estar ativa e, mesmo assim, uma rota incorreta impedir a comunicação.”*

Se houver problema ativo ou coleta antiga, explique o que está visível. Não use o texto de condição normal para um resultado diferente. A disponibilidade e os valores recentes são consultas distintas na interface. [4,6]

## 4. Zabbix: serviço e diagnóstico - 4:30 a 6:15

### 4:30-5:00: Cenário web de dois passos - Z5

Em Coleta de dados → Hosts, abra Web no host ao qual o cenário da loja está associado. Localize-o no ensaio; não presuma o nome do cenário nem crie outro. Deixe a aba Passos aberta.

Mostre o passo GET /produtos, a resposta esperada 200 e a validação de conteúdo; depois o POST /pedidos, a resposta esperada 201 e a confirmação do pedido. Mostre também o resultado recente em Monitoramento → Hosts → Web. [2,4,6]

**Fala sugerida:** *“Aqui verificamos uma operação da loja: consultar o catálogo e criar um pedido. Conferimos o código HTTP e o conteúdo esperado. Assim, avaliamos o serviço, porque responder ao ping não garante que um pedido possa ser concluído.”*

O cenário conhecido parte do Zabbix na gerência. Ele não demonstra por si só a experiência da filial. Os pedidos sintéticos também podem aparecer nas métricas de negócio. O último passo que falhou é um número de etapa, não uma contagem de erros.

### 5:00-5:40: Triggers e dependências - Z6

Mostre a trigger WAN: Enlace ou comunicacao com a Filial indisponivel. Depois abra uma trigger de indisponibilidade de cliente-carga, sonda ou gateway-filial e sua aba Dependências. A relação fica visível na trigger dependente.

**Fala sugerida:** *“Os itens coletam valores; as triggers avaliam condições de problema; as ações executam operações, como enviar uma mensagem. A comunicação com a filial tem um alerta principal. As dependências ajudam a evitar vários alertas derivados quando os equipamentos ficam inacessíveis pela mesma causa.”*

Mostre a severidade configurada e uma dependência real. Não é necessário alterar expressões ou salvar configurações durante a apresentação.

Nos registros enviados, o alerta principal era customizado e a macro IFCONTROL de eth1 estava em zero nos dois roteadores. Por isso, não prometa o disparo da trigger genérica Link down. A mesma indisponibilidade de comunicação pode decorrer de WAN desligada ou rota ausente; a causa exige diagnóstico. [3]

### 5:40-6:15: Mapa - Z7

Abra Monitoramento → Mapas e selecione o mapa criado pela dupla. Aponte matriz, filial, três LANs, enlace WAN e indicadores RX/TX/estado. Use o mapa real, sem entrar em edição.

**Fala sugerida:** *“O mapa reúne a topologia e os indicadores dos equipamentos e enlaces. Ele ajuda a localizar o impacto. Durante a falha, vamos relacionar a mudança visual com os dados coletados, para identificar a causa e acompanhar a recuperação.”*

Requisitos cobertos: cenário web, severidades/dependências e mapa, conforme o enunciado, páginas 8-10. [1]

## 5. Dashboard e passagem de fala - 6:15 a 7:00

### 6:15-6:45: Visão operacional e notificação - Z8

Abra o dashboard de infraestrutura que vocês configuraram. Mostre problemas ativos, disponibilidade e uma métrica de recurso. O README descreve páginas Visão Operacional e Topologia de Rede; confirme os nomes no seu ambiente. [2]

Deixe preparado Alertas → Ações → Ações de trigger para mostrar a ação de notificação se solicitado, e Relatórios → Log de ações para acompanhar o envio. O Telegram deve estar acessível para confirmar o recebimento. [7]

**Fala sugerida:** *“Este dashboard resume o estado da infraestrutura. As ações configuradas enviam mensagens de problema e recuperação pelo Telegram. Na etapa de falhas, acompanharemos o evento, o registro de envio e a mensagem recebida.”*

O enunciado exige notificação real durante a apresentação. Uma mensagem antiga demonstra um ensaio anterior, mas não substitui a entrega ao vivo. Use as falhas conduzidas pelo professor ou o teste combinado para essa verificação. [1]

### 6:45-7:00: Entregue a fala ao Jean

**Fala sugerida:** *“Até aqui mostramos a conectividade e o monitoramento da infraestrutura. Agora o Jean vai apresentar as métricas e os logs da aplicação e como Prometheus, Grafana e Loki ajudam a investigar o comportamento da loja.”*

### Enquanto Jean apresenta - 7:00 a 14:00

- Mantenha Zabbix e Telegram prontos para o bloco de falhas. Acompanhe a explicação sem disputar a navegação na tela.
- Combinem previamente que Jean demonstrará a criação de pedido a partir da filial, o conteúdo de /metrics, logs JSON e a carga contínua.
- O número de alvos deve corresponder ao ambiente: use “todos os alvos esperados UP”. A lista de serviços Compose não determina a quantidade de targets.
- Saiba distinguir coleta e teste: up representa sucesso da coleta; probe_success representa o resultado da sondagem quando existe uma amostra válida.

### Seu apoio na etapa conjunta

Você explica disponibilidade, interfaces, métricas ICMP, cenário web e eventos no Zabbix. Jean explica os sinais correspondentes em Prometheus/Grafana/Loki. Relacionem o mesmo incidente e os mesmos horários, inclusive o ponto de observação de cada teste.

Falhas ao vivo: 12 pontos no barema, avaliando detecção nas duas ferramentas, causa e recuperação. Arguição: uma pergunta sobre a parte que cada integrante não apresentou. [1]

## 6. Falhas ao vivo - 14:00 a 18:00

O professor sorteia e injeta duas falhas; ele pode combiná-las. Sua sequência é: observar o problema, conferir dados recentes, explicar a hipótese, relacionar com os sinais de Jean e verificar a recuperação. Use as falas abaixo conforme a evidência atual. [1]

| Falha | O que você mostra e explica |
| --- | --- |
| 1. WAN desligada | ICMP da filial, alerta principal WAN e alcance dos hosts. O SNMP do r-filial pode ficar inacessível, impedindo a coleta de seu novo estado. Uma falha entre unidades não implica que todo serviço na matriz esteja parado. |
| 2. Rota removida | A interface pode continuar UP enquanto a rede remota deixa de ser alcançada. Diferencie estado do enlace e caminho de encaminhamento. Uma rota padrão administrativa não substitui a rota correta da rede de dados. |
| 3. Latência e perda | Mostre aumento de RTT/perda e compare com a sonda na filial. Perda configurada em 5% não significa exatamente 5% numa amostra curta. O tempo interno da API pode não subir como o tempo percebido pelo cliente. |
| 4. Banco parado | O Web pode responder ao ping enquanto /health e operações com banco falham. Relacione o PostgreSQL, o cenário web e os erros de conexão que Jean procura nos logs. |
| 5. API lenta | Mostre duração das etapas web e eventuais timeouts; Jean mostra latência/p95 e meta. Uma resposta 200 pode estar lenta. Uma trigger que só verifica sucesso pode continuar OK. |
| 6. Erros na API | Verifique falhas no cenário web e compare com 5xx, logs e orçamento de erro. A taxa configurada é probabilística e o resultado depende de tráfego e janela de avaliação. |
| 7. DNS parado | Mostre falhas de resolução e compare com conectividade por IP. Cache e conexões já abertas podem adiar o efeito em alguns clientes; não espere que todo acesso falhe instantaneamente. |

### Como narrar sem antecipar a conclusão

*“O Zabbix está mostrando este sintoma. Vou conferir a última coleta e relacionar o alcance, o estado da interface e o serviço afetado. O Jean vai comparar com a sonda e os dados da aplicação.”*

### Como confirmar a recuperação

Acompanhe três coisas: a restauração realizada, a comunicação ou operação voltando a funcionar e uma nova coleta indicando recuperação. Confira o evento resolvido e a notificação. Atualizar o navegador, sozinho, não realiza uma coleta nova.

Não prometa um tempo fixo de recuperação: intervalos, janelas e condições das triggers influenciam a transição. Um ensaio anterior com 32 segundos não garante esse prazo em outro cenário. [2-3]

## 7. Preparação e comandos de apoio

### Confira as ferramentas antes de ensaiar

```bash
sudo -v
sudo docker ps -a --format 'table {{.Names}}\t{{.Status}}'

sudo docker exec clab-cafeplanalto-cliente-carga sh -c '
for cmd in ip traceroute dig nslookup curl wget; do
    command -v "$cmd" || true
done'
```

Se dig ou curl não estiverem disponíveis, escolha e ensaie uma alternativa existente. Se faltar ferramenta também na alternativa, prepare a imagem antes da apresentação. Não substitua a origem filial por um teste no computador Windows ou no Zabbix sem explicar a mudança.

### Alternativas para DNS e HTTP

```bash
sudo docker exec clab-cafeplanalto-cliente-carga \
  nslookup loja.cafeplanalto.lab 172.20.10.10

sudo docker exec clab-cafeplanalto-cliente-carga \
  wget -S -O - -T 5 http://loja.cafeplanalto.lab/produtos
```

### Durante o diagnóstico, use somente o comando pertinente

```bash
sudo docker exec clab-cafeplanalto-r-filial \
  ip -br link show dev eth1

sudo docker exec clab-cafeplanalto-r-matriz \
  ip route get 172.20.20.20

sudo docker exec clab-cafeplanalto-r-filial \
  tc qdisc show dev eth1

sudo docker inspect clab-cafeplanalto-db clab-cafeplanalto-dns \
  --format '{{.Name}} | {{.State.Status}}'

sudo docker logs --since 2m --tail 30 clab-cafeplanalto-api
```

A apresentação prioriza as ferramentas de monitoramento, como pede o professor. Os comandos acima auxiliam a confirmação de uma hipótese. Eles não restauram a falha. Injeção e restauração seguem o procedimento previamente ensaiado e a condução do professor. [1,3]

## 8. I3, tempo e preparação para a arguição

### O que apresentar sobre a inicialização

O README v3 disponível distingue bootstrap-integracao.sh, para a implantação inicial da infraestrutura, de start-lab.sh, para recuperar uma instalação existente. Também informa que a recriação integral das personalizações do Zabbix a partir do zero ainda não foi comprovada. [2]

Antes do ensaio final, confira com Jean o comando do repositório integrado e o que ele realmente reconstrói. make up aparece como exemplo no enunciado; não é possível assumir que esse alvo existe e resolve tudo na cópia atual. O I3 pede reconstrução com rotas sem passos manuais. [1]

*Se ainda não houver essa validação, apresente a limitação com precisão: “Validamos a recuperação da instalação após reinicialização. A implantação completamente nova, incluindo todas as personalizações do Zabbix, ainda depende de validação.”*

### Se forem usados os tempos originais do enunciado

| Intervalo | Adaptação |
| --- | --- |
| 0:00-3:00 | Amplie a arquitetura: explique o caminho de ida/volta e a separação da gerência. |
| 3:00-6:00 | Execute as verificações com calma e explique a inicialização documentada, com seu limite real. |
| 6:00-10:00 | Use o mesmo bloco de quatro minutos de Zabbix. |
| 10:00-14:00 | Jean usa a versão condensada da aplicação/observabilidade. |
| 14:00-20:00 | Mantêm-se as falhas e a arguição conduzidas pelo professor. |

### Respostas curtas para a parte de Jean

- Prometheus: coleta e armazena séries temporais de métricas; exporters expõem medições para coleta.
- Grafana: consulta fontes de dados e apresenta dashboards; Loki armazena e permite consultar logs.
- Alertmanager: recebe alertas, agrupa e encaminha notificações segundo a configuração.
- RED: taxa de requisições, erros e duração. USE: utilização, saturação e erros dos recursos.
- SLI é o indicador medido; SLO é a meta; orçamento de erro é a parcela de falhas tolerada pela meta e sua janela.

A distinção entre as ferramentas e as metas deve ser explicada com um exemplo real do painel, sem inventar métricas ou resultados. A arguição é individual e aborda a parte não apresentada. [1]

## 9. Cola de ensaio e fontes

### Ordem que você precisa lembrar

**Objetivo da empresa → redes e caminho → ferramentas → rotas → traceroute → DNS → catálogo → hosts/agentes → SNMP/LLD → ICMP → cenário web → triggers/dependências → mapa → dashboard/Telegram → Jean.**

### A passagem final antes de apresentar

- Aos 1min30s, você já deve estar no terminal. Aos 3min, no Zabbix. Aos 6min45s, prepare a passagem para Jean.
- Abra antes as abas com filtros aplicados. Use as falas como apoio, sem ler as instruções técnicas em voz alta.
- Confirme coleta recente, cenário web, dependências, mensagem real e desempenho da navegação. Se um resultado estiver diferente, descreva o que realmente ocorreu.
- Mantenha o mapa e a tela Problemas preparados para os testes. Combinem quem narra cada ferramenta e como verificar a recuperação.
- Os ensaios anteriores apoiam a explicação. A prova ao vivo e a reconstrução do zero precisam de evidência própria; não são garantidas por este roteiro.

### Fontes usadas e limites

[1] Igor Luiz Oliveira de Souza. Trabalho Prático: Monitoramento e Observabilidade com Zabbix e Prometheus + Grafana. Enunciado fornecido pela usuária, páginas 4-5 (endereçamento/rotas), 8-12 (requisitos/barema) e 13-14 (apresentação/falhas).

[2] README da Integrante A, entrega consolidada v3, fornecido pela usuária. Seções Arquitetura Implantada, Como Subir, Monitoramento, detecção e notificação e Resultados experimentais e limitações. Descreve o ambiente validado; não prova o estado atual do laboratório.

[3] Saídas de comandos e registros de ensaio compartilhados na conversa: redes, rotas, testes HTTP/DNS, itens dinâmicos, dependências, macro IFCONTROL e recuperação. Os comandos deste guia não foram executados no computador da usuária durante sua elaboração.

[[4] Zabbix: configuração de hosts e atalhos para entidades](https://www.zabbix.com/documentation/current/en/manual/web_interface/frontend_sections/data_collection/hosts)

[[5] Zabbix: regras de descoberta automática](https://www.zabbix.com/documentation/current/en/manual/web_interface/frontend_sections/data_collection/hosts/discovery)

[[6] Zabbix: hosts monitorados, dados recentes e cenários web](https://www.zabbix.com/documentation/current/en/manual/web_interface/frontend_sections/monitoring/hosts)

[[7] Zabbix: ações, notificações e log de ações](https://www.zabbix.com/documentation/current/en/manual/installation/guides/basic_config/notification)

A revisão usou o enunciado, o README e os registros disponíveis. O endereço público do GitHub não pôde ser consultado nesta revisão; nenhuma alteração recente do repositório foi presumida. Menus podem ter tradução ou disposição diferente conforme a versão/interface.
