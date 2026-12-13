"""Testes automatizados para validar configurações de observabilidade das Fases 2 e 3."""

import json
from pathlib import Path
import re

INTEGRANTE_B_DIR = Path(__file__).resolve().parents[2]
OBS_DIR = INTEGRANTE_B_DIR / "observability"

REQUIRED_JOBS = (
    "prometheus",
    "api",
    "nginx_exporter",
    "postgres_exporter",
    "node_exporter",
    "cadvisor",
    "blackbox_exporter",
    "blackbox_http",
    "blackbox_dns",
    "blackbox_icmp",
)


def _read_text(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def test_arquivos_observabilidade_sem_crlf():
    arquivos = [
        OBS_DIR / "blackbox" / "blackbox.yml",
        OBS_DIR / "prometheus" / "prometheus.clab.yml",
        OBS_DIR / "prometheus" / "rules" / "alerts.yml",
        OBS_DIR / "alertmanager" / "alertmanager.yml.tmpl",
        OBS_DIR / "alertmanager" / "entrypoint.sh",
        INTEGRANTE_B_DIR / "docker-compose.integracao.yml",
    ]
    for arquivo in arquivos:
        raw = arquivo.read_bytes()
        assert b"\r" not in raw, f"Encontrado CR (CRLF) em {arquivo}"


def test_blackbox_possui_modulos_http_dns_icmp():
    conteudo = _read_text(OBS_DIR / "blackbox" / "blackbox.yml")
    assert "http_2xx:" in conteudo
    assert "prober: http" in conteudo
    assert "dns_cafeplanalto:" in conteudo
    assert "prober: dns" in conteudo
    assert 'query_name: "loja.cafeplanalto.lab"' in conteudo
    assert "icmp:" in conteudo
    assert "prober: icmp" in conteudo


def test_prometheus_clab_possui_todos_os_jobs_e_regra_de_ouro():
    clab_cfg = _read_text(OBS_DIR / "prometheus" / "prometheus.clab.yml")
    prom_dockerfile = _read_text(OBS_DIR / "prometheus" / "Dockerfile")

    assert "COPY prometheus.clab.yml /etc/prometheus/prometheus.yml" in prom_dockerfile
    assert "/etc/prometheus/rules/alerts.yml" in clab_cfg
    for job in REQUIRED_JOBS:
        assert f'job_name: "{job}"' in clab_cfg, f"Job {job} ausente"

    # Regra de Ouro: Containerlab jamais pode coletar pela rede fora de banda eth0 (172.30.0.0/24)
    clab_sem_comentarios = "\n".join(
        line for line in clab_cfg.splitlines() if not line.lstrip().startswith("#")
    )
    assert "172.30.0." not in clab_sem_comentarios
    assert "172.20.20.30:9115" in clab_cfg
    assert "172.20.10.10:53" in clab_cfg
    assert "172.20.99.21:9093" in clab_cfg
    assert "10.0.0.1" in clab_cfg
    assert "10.0.0.2" in clab_cfg


def test_regras_de_alerta_tem_for_severity_e_cobrem_falhas():
    rules = _read_text(OBS_DIR / "prometheus" / "rules" / "alerts.yml")
    alert_blocks = re.split(r"\n\s*- alert:\s+", "\n" + rules)[1:]
    assert len(alert_blocks) == 10

    nomes_esperados = {
        "EnlaceWANOuSondaIndisponivel",
        "AlvoPrometheusFora",
        "LojaIndisponivelHTTP",
        "DNSInternoFalhando",
        "FalhaICMPDestino",
        "LatenciaAltaSondaHTTP",
        "BancoPostgreSQLFora",
        "TaxaDeErros5xxAlta",
        "LatenciaP95AcimaDoSLO",
        "MemoriaAltaHost",
    }
    nomes_encontrados = set()

    for block in alert_blocks:
        nome = block.splitlines()[0].strip()
        nomes_encontrados.add(nome)
        for campo in ("expr:", "for:", "severity:", "servico:", "tipo:", "summary:", "description:"):
            assert campo in block, f"Campo obrigatório {campo} ausente no alerta {nome}"

    assert nomes_encontrados == nomes_esperados


def test_alertmanager_email_agrupamento_inhibit_e_env_example():
    tmpl = _read_text(OBS_DIR / "alertmanager" / "alertmanager.yml.tmpl")
    entrypoint = _read_text(OBS_DIR / "alertmanager" / "entrypoint.sh")
    env_example = _read_text(INTEGRANTE_B_DIR / ".env.example")

    assert "email_configs:" in tmpl
    assert "send_resolved: true" in tmpl
    assert "group_by:" in tmpl
    assert "group_wait:" in tmpl
    assert "inhibit_rules:" in tmpl
    assert "${SMTP_AUTH_PASSWORD}" in tmpl
    assert "${ALERT_EMAIL_TO}" in tmpl

    # Garante que envsubst preserva templates Go {{ ... }} usando lista explícita
    assert "envsubst '${SMTP_SMARTHOST}" in entrypoint

    for var in (
        "SMTP_SMARTHOST=",
        "SMTP_FROM=",
        "SMTP_AUTH_USERNAME=",
        "SMTP_AUTH_PASSWORD=",
        "SMTP_REQUIRE_TLS=",
        "ALERT_EMAIL_TO=",
        "CADVISOR_HOST_PORT=",
    ):
        assert var in env_example, f"Variável {var} ausente no .env.example"


def test_dockerfiles_sem_crlf_e_sem_cmd_multilinha_invalido():
    dockerfiles = list(INTEGRANTE_B_DIR.rglob("Dockerfile*"))
    assert dockerfiles
    for df in dockerfiles:
        raw = df.read_bytes()
        assert b"\r" not in raw, f"Encontrado CR (CRLF) em {df}"
        text = raw.decode("utf-8")
        assert not re.search(r"(?m)^(CMD|ENTRYPOINT)\s+\[\s*\n", text), (
            f"CMD/ENTRYPOINT multilinha sem barra invertida em {df}"
        )


def test_templates_prometheus_e_nginx_raiz_validos():
    rules = _read_text(OBS_DIR / "prometheus" / "rules" / "alerts.yml")
    assert "(mul " not in rules
    assert "(div " not in rules
    assert "humanizePercentage" in rules

    nginx_tmpl = _read_text(INTEGRANTE_B_DIR / "web" / "templates" / "default.conf.template")
    assert b"\r" not in nginx_tmpl.encode("utf-8")
    assert "root /usr/share/nginx/html;" in nginx_tmpl
    assert "try_files /index.html =404;" in nginx_tmpl


def test_frontend_html_autocontido_e_integrado_com_api():
    html_path = INTEGRANTE_B_DIR / "web" / "html" / "index.html"
    raw = html_path.read_bytes()
    assert b"\r" not in raw
    html = raw.decode("utf-8")

    # Sem CDNs externas para funcionar 100% offline dentro do laboratorio
    assert not re.search(r'(src|href)\s*=\s*["\']https?://', html, re.IGNORECASE)

    for rota in ("/produtos", "/pedidos", "/health", "/admin/caos"):
        assert rota in html, f"Rota {rota} ausente no front-end"


def test_loki_e_promtail_configs_validos():
    loki_cfg = OBS_DIR / "loki" / "loki-config.yml"
    promtail_cfg = OBS_DIR / "promtail" / "promtail-config.yml"
    promtail_df = OBS_DIR / "promtail" / "Dockerfile"

    for arquivo in (loki_cfg, promtail_cfg, promtail_df):
        assert b"\r" not in arquivo.read_bytes(), f"CRLF encontrado em {arquivo}"

    promtail_df_text = _read_text(promtail_df)
    assert "FROM grafana/promtail:3.1.1" in promtail_df_text
    assert "FROM alpine:" not in promtail_df_text

    loki_text = _read_text(loki_cfg)
    assert "schema: v13" in loki_text
    assert "retention_enabled: true" in loki_text
    assert "delete_request_store: filesystem" in loki_text

    promtail_text = _read_text(promtail_cfg)
    assert "docker_sd_configs:" in promtail_text
    assert "unix:///var/run/docker.sock" in promtail_text
    assert "${LOKI_PUSH_URL}" in promtail_text
    assert 'target_label: "service"' in promtail_text


def test_grafana_provisioning_datasources_e_dashboards():
    ds_path = OBS_DIR / "grafana" / "provisioning" / "datasources" / "datasources.yml"
    db_prov_path = OBS_DIR / "grafana" / "provisioning" / "dashboards" / "dashboards.yml"
    dockerfile = _read_text(OBS_DIR / "grafana" / "Dockerfile")

    for arquivo in (ds_path, db_prov_path):
        assert b"\r" not in arquivo.read_bytes(), f"CRLF encontrado em {arquivo}"

    ds_text = _read_text(ds_path)
    assert "uid: prometheus" in ds_text
    assert "uid: loki" in ds_text
    assert "${PROMETHEUS_URL}" in ds_text
    assert "${LOKI_URL}" in ds_text

    db_prov_text = _read_text(db_prov_path)
    assert "/etc/grafana/dashboards" in db_prov_text
    assert "COPY dashboards /etc/grafana/dashboards" in dockerfile


def test_grafana_dashboards_json_validos_e_requisitos_barema():
    dashboards_dir = OBS_DIR / "grafana" / "dashboards"
    esperados = {
        "01_infraestrutura_use.json",
        "02_aplicacao_red_e_logs.json",
        "03_negocio_cafe_planalto.json",
        "04_slos_e_orcamento_de_erro.json",
    }
    encontrados = {p.name for p in dashboards_dir.glob("*.json")}
    assert esperados.issubset(encontrados)

    parsed: dict[str, dict] = {}
    for nome in esperados:
        path = dashboards_dir / nome
        assert b"\r" not in path.read_bytes(), f"CRLF em {path}"
        data = json.loads(_read_text(path))
        assert data.get("uid")
        assert data.get("title")
        assert len(data.get("panels", [])) >= 4
        parsed[nome] = data

    # P4 (USE)
    use_raw = json.dumps(parsed["01_infraestrutura_use.json"])
    for expr in (
        "node_cpu_seconds_total",
        "container_cpu_usage_seconds_total",
        "probe_success",
        "quantile_over_time(0.95, probe_duration_seconds",
    ):
        assert expr in use_raw

    # P4 (RED) + O2 (Correlação 1-clique para Loki + painel de logs + p95 WAN Blackbox)
    red_raw = json.dumps(parsed["02_aplicacao_red_e_logs.json"])
    assert "http_requests_total" in red_raw
    assert "histogram_quantile(0.95" in red_raw
    assert "quantile_over_time(0.95, probe_duration_seconds" in red_raw
    assert "/explore?" in red_raw
    assert "${__from}" in red_raw
    assert "${__to}" in red_raw
    assert '\\"datasource\\":\\"loki\\"' in red_raw
    assert any(p.get("type") == "logs" for p in parsed["02_aplicacao_red_e_logs.json"]["panels"])

    # P4 (Negócio)
    neg_raw = json.dumps(parsed["03_negocio_cafe_planalto.json"])
    assert "pedidos_criados_total" in neg_raw
    assert "pedidos_valor_reais_total" in neg_raw

    # O3 (2 SLOs + Error Budget + janela configurável)
    slo_data = parsed["04_slos_e_orcamento_de_erro.json"]
    slo_raw = json.dumps(slo_data)
    assert "slo_window" in slo_raw
    assert "99.5" in slo_raw
    assert "0.005" in slo_raw
    assert 'le=\\"0.3\\"' in slo_raw
    assert "0.05" in slo_raw


def test_arquivos_fase4_integracao_sem_crlf():
    root_dir = INTEGRANTE_B_DIR.parent
    arquivos = [
        INTEGRANTE_B_DIR / "docker-compose.integracao.yml",
        OBS_DIR / "web-gateway" / "default.conf",
        root_dir / "Makefile",
        root_dir / "scripts" / "up-integracao.sh",
        root_dir / "scripts" / "down-integracao.sh",
        root_dir / "scripts" / "verify-integracao.sh",
        root_dir / "scripts" / "acesso-local.sh",
    ]
    for arquivo in arquivos:
        raw = arquivo.read_bytes()
        assert b"\r" not in raw, f"Encontrado CR (CRLF) em {arquivo}"


def test_compose_integracao_ips_sidecars_gw_priority_e_anti_eth0():
    compose_text = _read_text(INTEGRANTE_B_DIR / "docker-compose.integracao.yml")
    clab_prom = _read_text(OBS_DIR / "prometheus" / "prometheus.clab.yml")
    assert "172.30.0." not in compose_text

    for expected in (
        "http://172.20.10.20:8080/nginx_status",
        "@172.20.10.22:5432/",
        "172.20.99.20",
        "172.20.99.21",
        "172.20.99.22",
        "172.20.99.23",
        "172.20.99.24",
        "172.20.99.25",
        "172.20.99.26",
        "172.20.99.27",
        "172.20.99.28",
        "172.20.99.29",
        "prometheus.clab.yml:/etc/prometheus/prometheus.yml:ro",
        "gw_priority: 100",
        "8.8.8.8",
        "name: zabbix-gerencia",
    ):
        assert expected in compose_text, f"Configuracao esperada ausente em docker-compose.integracao.yml: {expected}"

    assert "172.20.99.28:9113" in clab_prom
    assert "172.20.99.29:9187" in clab_prom


def test_makefile_e_scripts_orquestracao_validos():
    root_dir = INTEGRANTE_B_DIR.parent
    makefile = _read_text(root_dir / "Makefile")
    for target in ("up:", "verify:", "stop:", "down:", "caos-status:", "caos-restore:", "test:"):
        assert target in makefile
    assert "local-up:" not in makefile
    assert "local-down:" not in makefile
    assert "\n\t" in makefile, "Makefile deve usar TAB real nas receitas"

    down_sh = _read_text(root_dir / "scripts" / "down-integracao.sh")
    assert "down -v" not in down_sh, "down-integracao.sh nunca deve executar down -v"

    verify_sh = _read_text(root_dir / "scripts" / "verify-integracao.sh")
    assert "172.30.0." in verify_sh
    assert "172.20.99.1" in verify_sh
    assert "cafeplanalto-clab-nginx-exporter" in verify_sh
    assert "cafeplanalto-clab-postgres-exporter" in verify_sh
    assert "read_env_var" in verify_sh
    assert "{{.State.Status}}" in verify_sh
    assert ". integrante_B/.env" not in verify_sh


def test_fase5_script_caos_e_documentos_finais():
    root_dir = INTEGRANTE_B_DIR.parent
    caos_path = root_dir / "scripts" / "caos.sh"
    prov_zbx = root_dir / "scripts" / "provision-zabbix.py"
    zbx_env_ex = root_dir / "integrante_A" / "zabbix" / ".env.example"
    roteiro = root_dir / "docs" / "Roteiro_Apresentacao_e_Evidencias.md"
    guia = root_dir / "docs" / "Guia_Execucao_e_Testes.md"
    anexo_pdf = root_dir / "docs" / "Anexo - Atualizacao do barema.pdf"
    estudo_dir = root_dir / "docs" / "estudo"
    estudo_arquivos = [
        estudo_dir / "README.md",
        estudo_dir / "00_Visao_Geral_e_Contratos.md",
        estudo_dir / "07_Teoria_das_Tarefas_do_Novo_Barema.md",
        estudo_dir / "integrante_A" / "01_Redes_Topologia_e_Roteamento.md",
        estudo_dir / "integrante_A" / "02_DNS_SNMP_e_Zabbix_Base.md",
        estudo_dir / "integrante_A" / "03_Integracao_Macvlan_Agents_Proxy_e_Recuperacao.md",
        estudo_dir / "integrante_B" / "01_Aplicacao_3_Camadas_Nginx_API_DB.md",
        estudo_dir / "integrante_B" / "02_Gerador_de_Carga_k6.md",
        estudo_dir / "integrante_B" / "03_Exporters_Blackbox_Prometheus_Alertmanager.md",
        estudo_dir / "integrante_B" / "04_Loki_Logs_JSON_e_Correlacao.md",
        estudo_dir / "integrante_B" / "05_Grafana_USE_RED_Negocio_e_SLOs.md",
        estudo_dir / "integrante_B" / "06_Integracao_Unificada_Fase4.md",
    ]

    assert anexo_pdf.exists(), f"Arquivo ausente: {anexo_pdf}"
    for arquivo in (caos_path, prov_zbx, zbx_env_ex, roteiro, guia, *estudo_arquivos):
        assert arquivo.exists(), f"Arquivo ausente: {arquivo}"
        assert b"\r" not in arquivo.read_bytes(), f"CRLF encontrado em {arquivo}"

    for doc in estudo_arquivos:
        conteudo = _read_text(doc)
        for morto in ("cafeplanalto-dev-", "prometheus.local.yml", "topology.yml"):
            assert morto not in conteudo, f"Referencia legada '{morto}' encontrada em {doc}"

    zbx_env_text = _read_text(zbx_env_ex)
    for var in ("POSTGRES_PASSWORD=", "ZBX_ADMIN_PASSWORD=", "ZBX_TELEGRAM_BOT_TOKEN=", "ZBX_TELEGRAM_CHAT_ID="):
        assert var in zbx_env_text

    prov_text = _read_text(prov_zbx)
    for snippet in (
        "template_net_generic_snmp_custom.yaml",
        "cafeplanalto-topologia.yaml",
        "Loja Cafe Planalto",
        "wan.rx[eth1]",
        "net.dns[172.20.10.10,loja.cafeplanalto.lab,A,2,1]",
        "net.tcp.service[tcp,172.20.10.22,5432]",
    ):
        assert snippet in prov_text

    up_sh = _read_text(root_dir / "scripts" / "up-integracao.sh")
    assert "acesso-local.sh" in up_sh

    nginx_tmpl = _read_text(INTEGRANTE_B_DIR / "web" / "templates" / "default.conf.template")
    assert "metrics" in nginx_tmpl

    rules = _read_text(OBS_DIR / "prometheus" / "rules" / "alerts.yml")
    assert 'job!~"blackbox_.*"' in rules

    caos_text = _read_text(caos_path)
    for snippet in (
        "inject_fault",
        "restore_fault",
        "show_status",
        "clab-cafeplanalto-r-filial",
        "netem delay 300ms loss 5%",
        "clab-cafeplanalto-db",
        "/admin/caos",
        "clab-cafeplanalto-dns",
        "read_env_var",
    ):
        assert snippet in caos_text, f"Trecho ausente em scripts/caos.sh: {snippet}"
    assert "down -v" not in caos_text
    assert ". integrante_B/.env" not in caos_text
