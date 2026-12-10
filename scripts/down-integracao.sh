#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
cd "$ROOT_DIR"

if [ "$EUID" -ne 0 ]; then
    echo "ERRO: Execute com sudo bash scripts/down-integracao.sh (ou make stop / make down)" >&2
    exit 1
fi

STOP_ONLY=0
if [ "${1:-}" = "--stop-only" ]; then
    STOP_ONLY=1
fi

bash scripts/acesso-local.sh down

echo "=== Encerrando pilha de observabilidade Parte B (preservando volumes) ==="
(cd integrante_B && docker compose -f docker-compose.integracao.yml down) || true

echo "=== Encerrando pilha Zabbix Parte A (sem -v, preservando banco Zabbix!) ==="
(cd integrante_A/zabbix && docker compose down) || true

if [ "$STOP_ONLY" -eq 1 ]; then
    echo "=== Pausando nos Containerlab ==="
    for NODE in r-matriz r-filial dns web api db cliente-carga sonda host-gerencia; do
        docker stop "clab-cafeplanalto-$NODE" >/dev/null 2>&1 || true
    done
    echo "Ambiente pausado. Para retomar, rode: make up"
else
    echo "=== Destruindo enlaces Containerlab (preservando volumes Docker) ==="
    containerlab destroy -t integrante_A/infra/topology.integracao.yml --cleanup || true
    echo "Ambiente desmontado com seguranca (volumes preservados)."
fi
