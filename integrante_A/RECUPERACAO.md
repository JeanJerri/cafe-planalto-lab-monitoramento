# Cafe Planalto - Recuperacao do ambiente

## Inicializacao

Apos abrir o Ubuntu no WSL2, executar:

    cd ~/cafeplanalto
    sudo bash start-lab.sh

Se houver enlaces ausentes, conferir o plano do
Containerlab antes de autorizar sua recuperacao.

## Recursos recuperados pelo script

- Tres bridges Linux.
- Onze enlaces da topologia integrada.
- Enderecamento IPv4 e roteamento estatico.
- Regras de firewall das bridges.
- Servicos SNMP e Zabbix Agent 2.
- Rede macvlan e pilha Zabbix.
- Conectividade ICMP, DNS, API e Web.

## Melhorias do monitoramento

- Tres processos ICMP pinger no Zabbix.
- Descoberta SNMP com intervalo de 2 minutos.
- Controle dos alertas WAN por macros contextuais.
- Metricas WAN com indices SNMP dinamicos:
  wan.rx[eth1] e wan.tx[eth1].

## Ensaios realizados em 30/11/2026

- Execucao sobre ambiente ativo: aprovada.
- Recuperacao apos encerramento do WSL2: aprovada.
- Reconciliacao automatica SNMP: aprovada.
- Coleta das metricas dinamicas RX e TX: aprovada.

## Evidencias

- evidencias/ensaio-i3-ambiente-ativo.txt
- evidencias/ensaio-i3-pos-reinicializacao.txt

## Limitacoes

O script recupera uma instalacao existente.
A implantacao completa do zero ainda nao foi validada.
A coleta dinamica ainda precisa ser testada apos
uma nova mudanca de ifIndex.

Nao utilizar docker compose down -v.
Nao excluir os volumes persistentes.
Manter os backups e as credenciais fora do repositorio.
