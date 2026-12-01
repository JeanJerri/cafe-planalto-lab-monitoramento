.PHONY: help up up-build verify stop down caos-status caos-restore local-up local-down test

help:
	@echo "Comandos disponiveis (Cafe Planalto):"
	@echo "  make up           - Sobe ambiente completo integrado (Containerlab + Zabbix + Observabilidade B + verify)"
	@echo "  make up-build     - Mesmo que 'make up', forcando rebuild das imagens de observabilidade"
	@echo "  make verify       - Verifica os 23 conteineres, Regra de Ouro anti-eth0, 10/10 jobs Prometheus e URLs"
	@echo "  make stop         - Pausa pilhas Zabbix/Observabilidade e nos Containerlab (preserva volumes)"
	@echo "  make down         - Desmonta pilhas Zabbix/Observabilidade e Containerlab (--cleanup, preserva volumes)"
	@echo "  make caos-status  - Mostra o estado atual das 7 condicoes de falha do catalogo"
	@echo "  make caos-restore - Restaura todas as 7 falhas simuladas (use: sudo bash scripts/caos.sh inject <1..7>)"
	@echo "  make local-up     - Sobe apenas a stack dev local em integrante_B/ (sem Containerlab/Zabbix)"
	@echo "  make local-down   - Derruba apenas a stack dev local em integrante_B/"
	@echo "  make test         - Executa a suite automatizada pytest (API + Observabilidade)"

up:
	sudo bash scripts/up-integracao.sh

up-build:
	sudo bash scripts/up-integracao.sh --build

verify:
	sudo bash scripts/verify-integracao.sh

stop:
	sudo bash scripts/down-integracao.sh --stop-only

down:
	sudo bash scripts/down-integracao.sh

caos-status:
	sudo bash scripts/caos.sh status

caos-restore:
	sudo bash scripts/caos.sh restore all

local-up:
	cd integrante_B && docker compose up -d --build

local-down:
	cd integrante_B && docker compose down

test:
	@if [ -x integrante_B/.venv/bin/pytest ]; then \
		integrante_B/.venv/bin/pytest -v integrante_B/api/tests integrante_B/observability/tests; \
	else \
		pytest -v integrante_B/api/tests integrante_B/observability/tests; \
	fi
