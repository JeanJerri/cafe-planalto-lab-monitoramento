.PHONY: help up up-build verify stop down caos-status caos-restore test

help:
	@echo "Comandos disponiveis (Cafe Planalto):"
	@echo "  make up           - Sobe ambiente completo integrado (Containerlab + Zabbix + Observabilidade B + verify)"
	@echo "  make up-build     - Mesmo que 'make up', forcando rebuild das imagens de observabilidade"
	@echo "  make verify       - Verifica os 23 conteineres, Regra de Ouro anti-eth0, 10/10 jobs Prometheus e URLs"
	@echo "  make stop         - Pausa pilhas Zabbix/Observabilidade e nos Containerlab (preserva volumes)"
	@echo "  make down         - Desmonta pilhas Zabbix/Observabilidade e Containerlab (--cleanup, preserva volumes)"
	@echo "  make caos-status  - Mostra o estado atual das falhas do novo barema (t2..t5 e bonus)"
	@echo "  make caos-restore - Restaura todas as falhas simuladas (use: sudo bash scripts/caos.sh inject <t2|t3|t4|t5|bonus>)"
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

test:
	@if [ -x integrante_B/.venv/bin/pytest ]; then \
		integrante_B/.venv/bin/pytest -v integrante_B/api/tests integrante_B/observability/tests; \
	else \
		pytest -v integrante_B/api/tests integrante_B/observability/tests; \
	fi
