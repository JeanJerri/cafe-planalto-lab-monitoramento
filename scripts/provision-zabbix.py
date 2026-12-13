#!/usr/bin/env python3
"""Provisionamento idempotente do Zabbix 8.0 (Z1-Z8) via JSON-RPC API.

Uso:
  python3 scripts/provision-zabbix.py

Lê credenciais e comunidade SNMP dos arquivos locais ignorados pelo Git:
- integrante_A/zabbix/.env (ZBX_ADMIN_PASSWORD, ZBX_TELEGRAM_BOT_TOKEN, ZBX_TELEGRAM_CHAT_ID)
- integrante_A/snmp/.community
- integrante_A/app/config/db.env
"""

from __future__ import annotations

import json
from pathlib import Path
import sys
import time
import urllib.error
import urllib.request
import zipfile

ROOT_DIR = Path(__file__).resolve().parent.parent
ZABBIX_URL = "http://127.0.0.1:8080/api_jsonrpc.php"


def read_env_file(path: Path) -> dict[str, str]:
    data: dict[str, str] = {}
    if not path.is_file():
        return data
    for raw_line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, val = line.split("=", 1)
        key = key.strip()
        val = val.strip().strip('"').strip("'")
        data[key] = val
    return data


def read_community() -> str:
    comm_path = ROOT_DIR / "integrante_A" / "snmp" / ".community"
    if comm_path.is_file():
        text = comm_path.read_text(encoding="utf-8", errors="replace").strip()
        if text:
            return text.splitlines()[0].strip()
    return "cafeplanalto"


class ZabbixAPI:
    def __init__(self, url: str = ZABBIX_URL) -> None:
        self.url = url
        self.token: str | None = None
        self._req_id = 0

    def call(self, method: str, params: dict | list | None = None, auth: bool = True):
        self._req_id += 1
        payload = {
            "jsonrpc": "2.0",
            "method": method,
            "params": params if params is not None else {},
            "id": self._req_id,
        }
        headers = {"Content-Type": "application/json-rpc"}
        if auth and self.token:
            headers["Authorization"] = f"Bearer {self.token}"
        req = urllib.request.Request(
            self.url,
            data=json.dumps(payload).encode("utf-8"),
            headers=headers,
            method="POST",
        )
        with urllib.request.urlopen(req, timeout=30) as resp:
            body = json.loads(resp.read().decode("utf-8"))
        if "error" in body:
            err = body["error"]
            raise RuntimeError(f"Zabbix API {method}: {err.get('message')} - {err.get('data')}")
        return body["result"]

    def wait_and_login(self, username: str, password: str, timeout_s: int = 120) -> bool:
        deadline = time.time() + timeout_s
        last_err = ""
        while time.time() < deadline:
            try:
                version = self.call("apiinfo.version", [], auth=False)
                if version:
                    self.token = self.call(
                        "user.login",
                        {"username": username, "password": password},
                        auth=False,
                    )
                    return True
            except Exception as exc:
                last_err = str(exc)
                if "Incorrect user name or password" in last_err or "password" in last_err.lower():
                    raise RuntimeError(last_err) from exc
            time.sleep(3)
        raise RuntimeError(f"Timeout aguardando Zabbix API em {self.url}: {last_err}")


def ensure_group(api: ZabbixAPI, name: str) -> str:
    res = api.call("hostgroup.get", {"filter": {"name": [name]}, "output": ["groupid", "name"]})
    if res:
        return res[0]["groupid"]
    created = api.call("hostgroup.create", {"name": name})
    return created["groupids"][0]


def get_template_map(api: ZabbixAPI, names: list[str]) -> dict[str, str]:
    res = api.call("template.get", {"filter": {"host": names}, "output": ["templateid", "host"]})
    return {t["host"]: t["templateid"] for t in res}


def import_yaml(api: ZabbixAPI, source: str, rules: dict) -> None:
    api.call("configuration.import", {"format": "yaml", "source": source, "rules": rules})


def ensure_templates(api: ZabbixAPI) -> dict[str, str]:
    required = [
        "Linux by Zabbix agent",
        "Nginx by Zabbix agent",
        "PostgreSQL by Zabbix agent 2",
        "ICMP Ping",
    ]
    tmap = get_template_map(api, required)
    missing = [n for n in required if n not in tmap]
    bundle_zip = ROOT_DIR / "integrante_A" / "zabbix" / "templates" / "templates_bundles.zip"
    if missing and bundle_zip.is_file():
        bundle_map = {
            "ICMP Ping": "templates_bundle-8.0-004.yaml",
            "Linux by Zabbix agent": "templates_bundle-8.0-012.yaml",
            "Nginx by Zabbix agent": "templates_bundle-8.0-025.yaml",
            "PostgreSQL by Zabbix agent 2": "templates_bundle-8.0-029.yaml",
        }
        rules = {
            "templates": {"createMissing": True, "updateExisting": False},
            "templateLinkage": {"createMissing": True, "deleteMissing": False},
            "discoveryRules": {"createMissing": True, "updateExisting": False, "deleteMissing": False},
            "items": {"createMissing": True, "updateExisting": False, "deleteMissing": False},
            "triggers": {"createMissing": True, "updateExisting": False, "deleteMissing": False},
            "graphs": {"createMissing": True, "updateExisting": False, "deleteMissing": False},
            "valueMaps": {"createMissing": True, "updateExisting": False},
            "templateDashboards": {"createMissing": True, "updateExisting": False},
        }
        with zipfile.ZipFile(bundle_zip) as zf:
            for name in missing:
                entry = bundle_map[name]
                print(f"[provision-zabbix] Importando template ausente '{name}' de {entry}...")
                import_yaml(api, zf.read(entry).decode("utf-8"), rules)

    custom_tpl = ROOT_DIR / "integrante_A" / "zabbix" / "templates" / "template_net_generic_snmp_custom.yaml"
    if custom_tpl.is_file():
        snmp_rules = {
            "templates": {"createMissing": True, "updateExisting": True},
            "templateLinkage": {"createMissing": True, "deleteMissing": False},
            "discoveryRules": {"createMissing": True, "updateExisting": True, "deleteMissing": False},
            "items": {"createMissing": True, "updateExisting": True, "deleteMissing": False},
            "triggers": {"createMissing": True, "updateExisting": True, "deleteMissing": False},
            "graphs": {"createMissing": True, "updateExisting": True, "deleteMissing": False},
            "valueMaps": {"createMissing": True, "updateExisting": True},
            "templateDashboards": {"createMissing": True, "updateExisting": True},
        }
        import_yaml(api, custom_tpl.read_text(encoding="utf-8"), snmp_rules)

    all_names = required + ["Network Generic Device by SNMP"]
    tmap = get_template_map(api, all_names)
    for name in all_names:
        if name not in tmap:
            raise RuntimeError(f"Template obrigatorio nao encontrado no Zabbix: {name}")

    # Ajusta intervalo e retencao do LLD SNMP (2m, sem acumular ifIndex antigos de rebuild)
    snmp_lld = api.call(
        "discoveryrule.get",
        {
            "templateids": [tmap["Network Generic Device by SNMP"]],
            "filter": {"key_": ["net.if.discovery"]},
            "output": ["itemid", "delay", "lifetime", "lifetime_type"],
        },
    )
    if snmp_lld:
        lld = snmp_lld[0]
        if (
            lld.get("delay") != "2m"
            or str(lld.get("lifetime_type")) != "2"
            or str(lld.get("lifetime")) != "0"
        ):
            api.call(
                "discoveryrule.update",
                {
                    "itemid": lld["itemid"],
                    "delay": "2m",
                    "lifetime_type": 2,
                    "lifetime": "0",
                },
            )

    return tmap


def upsert_host(
    api: ZabbixAPI,
    *,
    host: str,
    name: str,
    group_id: str,
    interface: dict,
    template_ids: list[str],
    macros: list[dict[str, str]],
) -> tuple[str, str]:
    existing = api.call(
        "host.get",
        {
            "filter": {"host": [host]},
            "output": ["hostid", "host", "status"],
            "selectInterfaces": ["interfaceid", "type", "main", "useip", "ip", "dns", "port", "details"],
            "selectParentTemplates": ["templateid"],
        },
    )
    desired_templates = [{"templateid": tid} for tid in template_ids]

    if not existing:
        res = api.call(
            "host.create",
            {
                "host": host,
                "name": name,
                "groups": [{"groupid": group_id}],
                "interfaces": [interface],
                "templates": desired_templates,
                "macros": macros,
            },
        )
        hostid = res["hostids"][0]
        ifaces = api.call("hostinterface.get", {"hostids": [hostid], "output": ["interfaceid"]})
        return hostid, ifaces[0]["interfaceid"]

    h = existing[0]
    hostid = h["hostid"]
    ifaces = h.get("interfaces", [])
    main_iface = next((i for i in ifaces if str(i.get("type")) == str(interface["type"])), None)
    need_iface_update = False
    if main_iface is None:
        ifaces_payload = [
            {k: v for k, v in i.items() if k in ("interfaceid", "type", "main", "useip", "ip", "dns", "port", "details")}
            for i in ifaces
        ]
        ifaces_payload.append(interface)
        need_iface_update = True
        iface_id = ""
    else:
        iface_id = main_iface["interfaceid"]
        if (
            str(main_iface.get("ip")) != str(interface["ip"])
            or str(main_iface.get("port")) != str(interface["port"])
            or str(main_iface.get("useip")) != str(interface["useip"])
            or str(main_iface.get("main")) != "1"
        ):
            ifaces_payload = []
            for i in ifaces:
                entry = {
                    k: v
                    for k, v in i.items()
                    if k in ("interfaceid", "type", "main", "useip", "ip", "dns", "port", "details")
                }
                if entry["interfaceid"] == iface_id:
                    entry.update({"main": 1, "useip": interface["useip"], "ip": interface["ip"], "dns": interface.get("dns", ""), "port": interface["port"]})
                    if "details" in interface:
                        entry["details"] = interface["details"]
                ifaces_payload.append(entry)
            need_iface_update = True

    current_tids = {t["templateid"] for t in h.get("parentTemplates", [])}
    merged_tids = [{"templateid": tid} for tid in sorted(current_tids | set(template_ids))]

    host_update_payload: dict = {
        "hostid": hostid,
        "name": name,
        "status": 0,
        "groups": [{"groupid": group_id}],
        "templates": merged_tids,
        "macros": macros,
    }
    if need_iface_update:
        host_update_payload["interfaces"] = ifaces_payload

    api.call("host.update", host_update_payload)
    if not iface_id:
        refreshed = api.call("hostinterface.get", {"hostids": [hostid], "output": ["interfaceid", "type"]})
        iface_id = next((i["interfaceid"] for i in refreshed if str(i.get("type")) == str(interface["type"])), refreshed[0]["interfaceid"])
    return hostid, iface_id


def upsert_item(api: ZabbixAPI, hostid: str, spec: dict) -> str:
    existing = api.call(
        "item.get",
        {"hostids": [hostid], "filter": {"key_": [spec["key_"]]}, "output": ["itemid"]},
    )
    if existing:
        itemid = existing[0]["itemid"]
        update_spec = {k: v for k, v in spec.items() if k != "hostid"}
        update_spec["itemid"] = itemid
        api.call("item.update", update_spec)
        return itemid
    created = api.call("item.create", {"hostid": hostid, **spec})
    return created["itemids"][0]


def upsert_trigger(
    api: ZabbixAPI,
    *,
    description: str,
    expression: str,
    priority: int,
    recovery_expression: str | None = None,
    dependencies: list[str] | None = None,
    comments: str = "",
) -> str:
    host_prefix = expression.split("/", 1)[1].split("/", 1)[0] if "/" in expression else ""
    query_params: dict = {
        "filter": {"description": [description]},
        "output": ["triggerid", "expression"],
        "expandExpression": True,
    }
    if host_prefix:
        query_params["host"] = host_prefix
    existing = api.call("trigger.get", query_params)
    matched = existing[0] if existing else None

    payload: dict = {
        "description": description,
        "expression": expression,
        "priority": priority,
        "status": 0,
        "comments": comments,
    }
    if recovery_expression:
        payload["recovery_mode"] = 1
        payload["recovery_expression"] = recovery_expression
    if dependencies is not None:
        payload["dependencies"] = [{"triggerid": tid} for tid in dependencies]

    if matched:
        payload["triggerid"] = matched["triggerid"]
        api.call("trigger.update", payload)
        return matched["triggerid"]

    created = api.call("trigger.create", payload)
    return created["triggerids"][0]


def ensure_web_scenario(api: ZabbixAPI, web_hostid: str) -> None:
    existing = api.call(
        "httptest.get",
        {"hostids": [web_hostid], "filter": {"name": ["Loja Cafe Planalto"]}, "output": ["httptestid"]},
    )
    steps = [
        {
            "name": "Abrir catalogo",
            "no": 1,
            "url": "http://loja.cafeplanalto.lab/produtos",
            "status_codes": "200",
            "required": "Bourbon",
            "timeout": "5s",
        },
        {
            "name": "Criar pedido",
            "no": 2,
            "url": "http://loja.cafeplanalto.lab/pedidos",
            "headers": [{"name": "Content-Type", "value": "application/json"}],
            "posts": '{"produto_id": 1, "quantidade": 1, "cliente": "zabbix-webcheck"}',
            "status_codes": "201",
            "required": "confirmado",
            "timeout": "5s",
        },
    ]
    if existing:
        api.call(
            "httptest.update",
            {
                "httptestid": existing[0]["httptestid"],
                "delay": "30s",
                "retries": 1,
                "status": 0,
                "steps": steps,
            },
        )
    else:
        api.call(
            "httptest.create",
            {
                "name": "Loja Cafe Planalto",
                "hostid": web_hostid,
                "delay": "30s",
                "retries": 1,
                "status": 0,
                "steps": steps,
            },
        )

    fail_trig_id = upsert_trigger(
        api,
        description="Loja Cafe Planalto: Cenario web falhou (loja indisponivel ou erro HTTP)",
        expression="last(/web/web.test.fail[Loja Cafe Planalto])>0",
        priority=4,
        comments="Falha nos passos GET /produtos ou POST /pedidos da loja virtual.",
    )
    upsert_trigger(
        api,
        description="Loja Cafe Planalto: Cenario web lento (> 500ms)",
        expression=(
            "last(/web/web.test.time[Loja Cafe Planalto,Abrir catalogo,resp])>0.5 "
            "or last(/web/web.test.time[Loja Cafe Planalto,Criar pedido,resp])>0.5"
        ),
        priority=2,
        dependencies=[fail_trig_id],
        comments="Tempo de resposta do catalogo ou criacao de pedido acima de 500ms.",
    )


def ensure_dependencies(api: ZabbixAPI, r_filial_id: str, cliente_id: str, sonda_id: str, wan_trig_id: str) -> None:
    # Desativa trigger redundante de ICMP em r-filial (ja coberta por wan_trig_id)
    rfilial_trigs = api.call(
        "trigger.get",
        {
            "hostids": [r_filial_id],
            "output": ["triggerid", "description", "status", "flags"],
            "selectDependencies": ["triggerid"],
        },
    )
    for t in rfilial_trigs:
        if t["triggerid"] == wan_trig_id or str(t.get("flags")) == "4":
            continue
        if t["description"] == "Network Generic Device: Unavailable by ICMP ping":
            api.call("trigger.update", {"triggerid": t["triggerid"], "status": 1})
            continue
        if any(
            kw in t["description"]
            for kw in ("ICMP", "SNMP", "Link down", "High bandwidth", "High error")
        ):
            deps = {d["triggerid"] for d in t.get("dependencies", [])}
            if wan_trig_id not in deps:
                deps.add(wan_trig_id)
                api.call(
                    "trigger.update",
                    {"triggerid": t["triggerid"], "dependencies": [{"triggerid": x} for x in sorted(deps)]},
                )

    for hid in (cliente_id, sonda_id):
        trigs = api.call(
            "trigger.get",
            {
                "hostids": [hid],
                "output": ["triggerid", "description", "flags"],
                "selectDependencies": ["triggerid"],
            },
        )
        for t in trigs:
            if str(t.get("flags")) == "4":
                continue
            deps = {d["triggerid"] for d in t.get("dependencies", [])}
            if wan_trig_id not in deps:
                deps.add(wan_trig_id)
                api.call(
                    "trigger.update",
                    {"triggerid": t["triggerid"], "dependencies": [{"triggerid": x} for x in sorted(deps)]},
                )


def ensure_map_and_dashboard(api: ZabbixAPI, host_ids: list[str]) -> None:
    map_path = ROOT_DIR / "integrante_A" / "zabbix" / "maps" / "cafeplanalto-topologia.yaml"
    if map_path.is_file():
        import_yaml(
            api,
            map_path.read_text(encoding="utf-8"),
            {
                "maps": {"createMissing": True, "updateExisting": True},
                "images": {"createMissing": True, "updateExisting": True},
            },
        )

    maps = api.call("map.get", {"filter": {"name": ["Cafe Planalto - Topologia de Rede"]}, "output": ["sysmapid"]})
    if not maps:
        raise RuntimeError("Mapa 'Cafe Planalto - Topologia de Rede' nao encontrado apos importacao.")
    sysmapid = maps[0]["sysmapid"]

    dash_name = "Cafe Planalto - Infraestrutura"
    existing_dash = api.call("dashboard.get", {"filter": {"name": [dash_name]}, "output": ["dashboardid"]})
    dash_payload = {
        "name": dash_name,
        "display_period": 30,
        "auto_start": 1,
        "pages": [
            {
                "name": "Visao Operacional",
                "display_period": 0,
                "widgets": [
                    {
                        "type": "hostavail",
                        "name": "Disponibilidade dos Hosts",
                        "x": 0,
                        "y": 0,
                        "width": 36,
                        "height": 4,
                        "view_mode": 0,
                        "fields": [],
                    },
                    {
                        "type": "web",
                        "name": "Monitoramento Web (Loja Cafe Planalto)",
                        "x": 36,
                        "y": 0,
                        "width": 36,
                        "height": 4,
                        "view_mode": 0,
                        "fields": [],
                    },
                    {
                        "type": "problems",
                        "name": "Problemas Ativos (com Dependencias)",
                        "x": 0,
                        "y": 4,
                        "width": 72,
                        "height": 5,
                        "view_mode": 0,
                        "fields": [],
                    },
                    {
                        "type": "svggraph",
                        "name": "Trafego WAN (r-matriz eth1)",
                        "x": 0,
                        "y": 9,
                        "width": 36,
                        "height": 5,
                        "view_mode": 0,
                        "fields": [
                            {"type": 0, "name": "show_problems", "value": 1},
                            {"type": 1, "name": "ds.0.color", "value": "1A7C11"},
                            {"type": 1, "name": "ds.0.hosts.0", "value": "r-matriz"},
                            {"type": 1, "name": "ds.0.items.0", "value": "WAN: Bits*"},
                            {"type": 1, "name": "lefty_min", "value": "0"},
                            {"type": 1, "name": "reference", "value": "WAN01"},
                        ],
                    },
                    {
                        "type": "svggraph",
                        "name": "CPU dos Servidores (web, api, db, dns)",
                        "x": 36,
                        "y": 9,
                        "width": 36,
                        "height": 5,
                        "view_mode": 0,
                        "fields": [
                            {"type": 0, "name": "show_problems", "value": 1},
                            {"type": 1, "name": "ds.0.color", "value": "00BFFF"},
                            {"type": 1, "name": "ds.0.hosts.0", "value": "web"},
                            {"type": 1, "name": "ds.0.hosts.1", "value": "api"},
                            {"type": 1, "name": "ds.0.hosts.2", "value": "db"},
                            {"type": 1, "name": "ds.0.hosts.3", "value": "dns"},
                            {"type": 1, "name": "ds.0.items.0", "value": "CPU utilization"},
                            {"type": 1, "name": "lefty_min", "value": "0"},
                            {"type": 1, "name": "reference", "value": "CPU01"},
                        ],
                    },
                ],
            },
            {
                "name": "Topologia de Rede",
                "display_period": 0,
                "widgets": [
                    {
                        "type": "map",
                        "name": "Cafe Planalto - Topologia de Rede",
                        "x": 0,
                        "y": 0,
                        "width": 72,
                        "height": 11,
                        "view_mode": 0,
                        "fields": [
                            {"type": 8, "name": "sysmapid.0", "value": sysmapid},
                        ],
                    }
                ],
            },
        ],
    }
    if existing_dash:
        dash_payload["dashboardid"] = existing_dash[0]["dashboardid"]
        api.call("dashboard.update", dash_payload)
    else:
        api.call("dashboard.create", dash_payload)


def ensure_telegram_and_action(api: ZabbixAPI, bot_token: str, chat_id: str) -> None:
    mediatypes = api.call(
        "mediatype.get",
        {"filter": {"name": ["Telegram"]}, "output": ["mediatypeid", "status", "parameters"]},
    )
    if not mediatypes:
        bundle_zip = ROOT_DIR / "integrante_A" / "zabbix" / "templates" / "templates_bundles.zip"
        if bundle_zip.is_file():
            with zipfile.ZipFile(bundle_zip) as zf:
                import_yaml(
                    api,
                    zf.read("media_bundle-8.0-000.yaml").decode("utf-8"),
                    {"mediaTypes": {"createMissing": True, "updateExisting": False}},
                )
            mediatypes = api.call(
                "mediatype.get",
                {"filter": {"name": ["Telegram"]}, "output": ["mediatypeid", "status", "parameters"]},
            )
    if not mediatypes:
        print("[provision-zabbix] AVISO: Media type Telegram nao encontrado.")
        return

    mt = mediatypes[0]
    params = list(mt.get("parameters", []))
    by_name = {p["name"]: p for p in params}
    # Garante proxy Squid da LAN Gerencia (172.20.99.13:3128)
    by_name["http_proxy"] = {"name": "http_proxy", "value": "http://172.20.99.13:3128"}
    if bot_token:
        by_name["api_token"] = {"name": "api_token", "value": bot_token}

    update_mt: dict = {
        "mediatypeid": mt["mediatypeid"],
        "parameters": list(by_name.values()),
    }
    token_val = by_name.get("api_token", {}).get("value", "")
    if token_val and token_val != "<PLACE YOUR TOKEN>":
        update_mt["status"] = 0
    api.call("mediatype.update", update_mt)

    if chat_id:
        users = api.call(
            "user.get",
            {"filter": {"username": ["Admin"]}, "output": ["userid"], "selectMedias": ["mediatypeid", "sendto"]},
        )
        if users:
            admin = users[0]
            medias = [m for m in admin.get("medias", []) if m["mediatypeid"] != mt["mediatypeid"]]
            medias.append(
                {
                    "mediatypeid": mt["mediatypeid"],
                    "sendto": chat_id,
                    "active": 0,
                    "severity": 60,  # Average, High, Disaster
                    "period": "1-7,00:00-24:00",
                }
            )
            api.call("user.update", {"userid": admin["userid"], "medias": medias})

    # Provisionamento idempotente da Action Telegram
    action_name = "Cafe Planalto - Alertas Telegram"
    legacy_name = "Notificar Alertas Cafe Planalto"

    group_names = [
        "Cafe Planalto/Roteadores",
        "Cafe Planalto/Servidores",
        "Cafe Planalto/Filial",
    ]

    groups = api.call(
        "hostgroup.get",
        {
            "filter": {"name": group_names},
            "output": ["groupid", "name"],
        },
    )

    group_ids = {g["name"]: g["groupid"] for g in groups}

    if not all(name in group_ids for name in group_names):
        raise RuntimeError("Grupos Cafe Planalto incompletos.")

    admins = api.call(
        "user.get",
        {
            "filter": {"username": ["Admin"]},
            "output": ["userid"],
        },
    )

    if not admins:
        raise RuntimeError("Usuario Admin nao encontrado.")

    admin_id = admins[0]["userid"]

    # Horario local da Bahia nas notificacoes
    api.call(
        "user.update",
        {
            "userid": admin_id,
            "timezone": "America/Bahia",
        },
    )
    print("OK: Fuso horario Telegram: America/Bahia.")

    conditions = [
        {
            "conditiontype": 0,
            "operator": 0,
            "value": group_ids[name],
        }
        for name in group_names
    ]

    conditions.append(
        {"conditiontype": 4, "operator": 5, "value": "3"}
    )

    payload = {
        "name": action_name,
        "status": 0,
        "esc_period": "1m",
        "filter": {
            "evaltype": 0,
            "conditions": conditions,
        },
        "operations": [
            {
                "operationtype": 0,
                "esc_step_from": 1,
                "esc_step_to": 1,
                "opmessage_usr": [{"userid": admin_id}],
                "opmessage": {
                    "default_msg": 0,
                    "mediatypeid": mt["mediatypeid"],
                    "subject": '🔴 CAFÉ PLANALTO | INCIDENTE\n',
                    "message": '{EVENT.NAME}\n\nEquipamento: {HOST.NAME}\nEndereço IP: {HOST.IP}\nSeveridade: {EVENT.NSEVERITY}/5\n\n━━━━━━━━━━━━━━━━\nInício: {EVENT.DATE} às {EVENT.TIME}\nFuso: Bahia (UTC-3)\n\nEvento #{EVENT.ID} · Zabbix',
                },
            }
        ],
        "recovery_operations": [
            {
                "operationtype": 0,
                "opmessage_usr": [{"userid": admin_id}],
                "opmessage": {
                    "default_msg": 0,
                    "mediatypeid": mt["mediatypeid"],
                    "subject": '🟢 CAFÉ PLANALTO | RESOLVIDO\n',
                    "message": '{EVENT.NAME}\n\nEquipamento: {HOST.NAME}\nEstado: incidente encerrado\nDuração: {EVENT.DURATION}\n\n━━━━━━━━━━━━━━━━\nRecuperação: {EVENT.RECOVERY.DATE} às {EVENT.RECOVERY.TIME}\nFuso: Bahia (UTC-3)\n\nEvento #{EVENT.ID} · Zabbix',
                },
            }
        ],
    }

    actions = api.call(
        "action.get",
        {
            "filter": {
                "name": [action_name, legacy_name],
                "eventsource": 0,
            },
            "output": ["actionid", "name", "status"],
        },
    )

    existing = next(
        (a for a in actions if a["name"] == action_name),
        None,
    )

    if existing is None and actions:
        existing = actions[0]

    if existing:
        payload["actionid"] = existing["actionid"]
        api.call("action.update", payload)
        print("OK: Action Telegram atualizada.")
    else:
        payload["eventsource"] = 0
        api.call("action.create", payload)
        print("OK: Action Telegram criada.")

    if existing:
        for action in actions:
            if action["actionid"] != existing["actionid"]:
                api.call(
                    "action.update",
                    {
                        "actionid": action["actionid"],
                        "status": 1,
                    },
                )

    print("OK: Telegram configurado para os tres grupos Cafe Planalto.")


def cleanup_stale_lld_items(api: ZabbixAPI, host_ids: list[str]) -> None:
    """Remove itens LLD desabilitados/orfaos de ifIndex antigos apos recriacao do lab."""
    items = api.call(
        "item.get",
        {
            "hostids": host_ids,
            "filter": {"flags": 4, "status": 1},
            "output": ["itemid"],
        },
    )
    if not items:
        return
    ids = [it["itemid"] for it in items]
    for idx in range(0, len(ids), 50):
        try:
            api.call("item.delete", ids[idx : idx + 50])
        except Exception:
            pass


def trigger_immediate_checks(api: ZabbixAPI, host_ids: list[str]) -> None:
    llds = api.call("discoveryrule.get", {"hostids": host_ids, "output": ["itemid"]})
    items = api.call(
        "item.get",
        {
            "hostids": host_ids,
            "filter": {"type": [0, 3, 20]},
            "output": ["itemid"],
        },
    )
    all_ids = [x["itemid"] for x in llds] + [x["itemid"] for x in items]
    for idx in range(0, len(all_ids), 40):
        chunk = all_ids[idx : idx + 40]
        try:
            api.call("task.create", [{"type": 6, "request": {"itemid": iid}} for iid in chunk])
        except Exception:
            pass


def main() -> int:
    zbx_env = read_env_file(ROOT_DIR / "integrante_A" / "zabbix" / ".env")
    db_env = read_env_file(ROOT_DIR / "integrante_A" / "app" / "config" / "db.env")
    admin_pass = zbx_env.get("ZBX_ADMIN_PASSWORD") or "zabbix"
    bot_token = zbx_env.get("ZBX_TELEGRAM_BOT_TOKEN", "")
    chat_id = zbx_env.get("ZBX_TELEGRAM_CHAT_ID", "")
    community = read_community()

    pg_user = db_env.get("POSTGRES_USER") or "cafe"
    pg_pass = db_env.get("POSTGRES_PASSWORD") or "cafeplanalto123"
    pg_db = db_env.get("POSTGRES_DB") or "cafeplanalto"

    api = ZabbixAPI()
    try:
        api.wait_and_login("Admin", admin_pass, timeout_s=120)
    except RuntimeError as exc:
        if "password" in str(exc).lower():
            print(f"[provision-zabbix] AVISO: Login Admin falhou ({exc}). Defina ZBX_ADMIN_PASSWORD em integrante_A/zabbix/.env.")
            return 0
        raise

    tmap = ensure_templates(api)

    # Desvincula 'Linux by Zabbix agent' do host embutido 'Zabbix server' (nao ha agent2 local em 127.0.0.1)
    zbx_srv = api.call(
        "host.get",
        {
            "filter": {"host": ["Zabbix server"]},
            "output": ["hostid"],
            "selectParentTemplates": ["templateid"],
        },
    )
    if zbx_srv:
        linux_tid = tmap["Linux by Zabbix agent"]
        if any(t["templateid"] == linux_tid for t in zbx_srv[0].get("parentTemplates", [])):
            api.call(
                "host.update",
                {
                    "hostid": zbx_srv[0]["hostid"],
                    "templates_clear": [{"templateid": linux_tid}],
                },
            )

    grp_roteadores = ensure_group(api, "Cafe Planalto/Roteadores")
    grp_servidores = ensure_group(api, "Cafe Planalto/Servidores")
    grp_filial = ensure_group(api, "Cafe Planalto/Filial")

    snmp_macros_base = [
        {"macro": "{$SNMP_COMMUNITY}", "value": community},
        {"macro": "{$ICMP_LOSS_WARN}", "value": "3"},
        {"macro": "{$ICMP_RESPONSE_TIME_WARN}", "value": "0.15"},
    ]

    r_matriz_id, r_matriz_snmp_if = upsert_host(
        api,
        host="r-matriz",
        name="r-matriz",
        group_id=grp_roteadores,
        interface={
            "type": 2,
            "main": 1,
            "useip": 1,
            "ip": "172.20.99.1",
            "dns": "",
            "port": "161",
            "details": {"version": 2, "bulk": 1, "community": "{$SNMP_COMMUNITY}"},
        },
        template_ids=[tmap["Network Generic Device by SNMP"]],
        macros=snmp_macros_base
        + [
            {"macro": '{$IFCONTROL:"eth1"}', "value": "0"},
            {"macro": '{$IFCONTROL:"eth2"}', "value": "1"},
            {"macro": '{$IFCONTROL:"eth3"}', "value": "1"},
        ],
    )

    r_filial_id, r_filial_snmp_if = upsert_host(
        api,
        host="r-filial",
        name="r-filial",
        group_id=grp_roteadores,
        interface={
            "type": 2,
            "main": 1,
            "useip": 1,
            "ip": "10.0.0.2",
            "dns": "",
            "port": "161",
            "details": {"version": 2, "bulk": 1, "community": "{$SNMP_COMMUNITY}"},
        },
        template_ids=[tmap["Network Generic Device by SNMP"]],
        macros=snmp_macros_base
        + [
            {"macro": '{$IFCONTROL:"eth1"}', "value": "0"},
            {"macro": '{$IFCONTROL:"eth2"}', "value": "1"},
        ],
    )

    dns_id, _ = upsert_host(
        api,
        host="dns",
        name="dns",
        group_id=grp_servidores,
        interface={"type": 1, "main": 1, "useip": 1, "ip": "172.20.10.10", "dns": "", "port": "10050"},
        template_ids=[tmap["Linux by Zabbix agent"], tmap["ICMP Ping"]],
        macros=[],
    )

    web_id, web_if = upsert_host(
        api,
        host="web",
        name="web",
        group_id=grp_servidores,
        interface={"type": 1, "main": 1, "useip": 1, "ip": "172.20.10.20", "dns": "", "port": "10050"},
        template_ids=[tmap["Linux by Zabbix agent"], tmap["Nginx by Zabbix agent"], tmap["ICMP Ping"]],
        macros=[
            {"macro": "{$NGINX.STUB_STATUS.HOST}", "value": "127.0.0.1"},
            {"macro": "{$NGINX.STUB_STATUS.PORT}", "value": "8080"},
            {"macro": "{$NGINX.STUB_STATUS.PATH}", "value": "nginx_status"},
        ],
    )

    api_id, _ = upsert_host(
        api,
        host="api",
        name="api",
        group_id=grp_servidores,
        interface={"type": 1, "main": 1, "useip": 1, "ip": "172.20.10.21", "dns": "", "port": "10050"},
        template_ids=[tmap["Linux by Zabbix agent"], tmap["ICMP Ping"]],
        macros=[],
    )

    db_id, db_if = upsert_host(
        api,
        host="db",
        name="db",
        group_id=grp_servidores,
        interface={"type": 1, "main": 1, "useip": 1, "ip": "172.20.10.22", "dns": "", "port": "10050"},
        template_ids=[tmap["Linux by Zabbix agent"], tmap["PostgreSQL by Zabbix agent 2"], tmap["ICMP Ping"]],
        macros=[
            {"macro": "{$PG.CONNSTRING.AGENT2}", "value": "tcp://127.0.0.1:5432"},
            {"macro": "{$PG.USER}", "value": pg_user},
            {"macro": "{$PG.PASSWORD}", "value": pg_pass},
            {"macro": "{$PG.DATABASE}", "value": pg_db},
        ],
    )

    cliente_id, _ = upsert_host(
        api,
        host="cliente-carga",
        name="cliente-carga",
        group_id=grp_filial,
        interface={"type": 1, "main": 1, "useip": 1, "ip": "172.20.20.20", "dns": "", "port": "10050"},
        template_ids=[tmap["ICMP Ping"]],
        macros=[
            {"macro": "{$ICMP_LOSS_WARN}", "value": "3"},
            {"macro": "{$ICMP_RESPONSE_TIME_WARN}", "value": "0.15"},
        ],
    )

    sonda_id, _ = upsert_host(
        api,
        host="sonda",
        name="sonda",
        group_id=grp_filial,
        interface={"type": 1, "main": 1, "useip": 1, "ip": "172.20.20.30", "dns": "", "port": "10050"},
        template_ids=[tmap["ICMP Ping"]],
        macros=[
            {"macro": "{$ICMP_LOSS_WARN}", "value": "3"},
            {"macro": "{$ICMP_RESPONSE_TIME_WARN}", "value": "0.15"},
        ],
    )

    # Itens SNMP dinamicos (independentes de ifIndex apos reboot) exigidos pelo mapa Z7
    for eth in ("eth2", "eth3"):
        upsert_item(
            api,
            r_matriz_id,
            {
                "name": f"LAN ({eth}): Operational status",
                "key_": f"lan.status[{eth}]",
                "type": 20,
                "value_type": 3,
                "interfaceid": r_matriz_snmp_if,
                "snmp_oid": f'1.3.6.1.2.1.2.2.1.8["index","1.3.6.1.2.1.31.1.1.1.1","{eth}"]',
                "delay": "30s",
                "trends": "0",
            },
        )

    upsert_item(
        api,
        r_matriz_id,
        {
            "name": "WAN: Bits received (dynamic index)",
            "key_": "wan.rx[eth1]",
            "type": 20,
            "value_type": 3,
            "interfaceid": r_matriz_snmp_if,
            "snmp_oid": '1.3.6.1.2.1.2.2.1.10["index","1.3.6.1.2.1.31.1.1.1.1","eth1"]',
            "delay": "30s",
            "units": "bps",
            "preprocessing": [
                {"type": 10, "params": "", "error_handler": 0, "error_handler_params": ""},
                {"type": 1, "params": "8", "error_handler": 0, "error_handler_params": ""},
            ],
        },
    )
    upsert_item(
        api,
        r_matriz_id,
        {
            "name": "WAN: Bits sent (dynamic index)",
            "key_": "wan.tx[eth1]",
            "type": 20,
            "value_type": 3,
            "interfaceid": r_matriz_snmp_if,
            "snmp_oid": '1.3.6.1.2.1.2.2.1.16["index","1.3.6.1.2.1.31.1.1.1.1","eth1"]',
            "delay": "30s",
            "units": "bps",
            "preprocessing": [
                {"type": 10, "params": "", "error_handler": 0, "error_handler_params": ""},
                {"type": 1, "params": "8", "error_handler": 0, "error_handler_params": ""},
            ],
        },
    )

    upsert_item(
        api,
        r_filial_id,
        {
            "name": "LAN Filial: Operational status",
            "key_": "lan.status[eth2]",
            "type": 20,
            "value_type": 3,
            "interfaceid": r_filial_snmp_if,
            "snmp_oid": '1.3.6.1.2.1.2.2.1.8["index","1.3.6.1.2.1.31.1.1.1.1","eth2"]',
            "delay": "30s",
            "trends": "0",
        },
    )
    upsert_item(
        api,
        r_filial_id,
        {
            "name": "WAN: ICMP loss (10.0.0.2)",
            "key_": "icmppingloss[10.0.0.2,100,100,56,1000]",
            "type": 3,
            "value_type": 0,
            "interfaceid": r_filial_snmp_if,
            "delay": "30s",
            "units": "%",
        },
    )
    upsert_item(
        api,
        r_filial_id,
        {
            "name": "WAN: ICMP response time (10.0.0.2)",
            "key_": "icmppingsec[10.0.0.2,100,100,56,1000,avg]",
            "type": 3,
            "value_type": 0,
            "interfaceid": r_filial_snmp_if,
            "delay": "30s",
            "units": "s",
        },
    )

    wan_trig_id = upsert_trigger(
        api,
        description="WAN: Enlace ou comunicacao com a Filial indisponivel",
        expression="max(/r-filial/icmpping,#3)=0",
        recovery_expression='count(/r-filial/icmpping,#3,"eq",1)=3',
        priority=5,
        comments="Queda do enlace WAN ou perda de conectividade com r-filial (10.0.0.2).",
    )

    # Item net.dns executado pelo agente no host web contra 172.20.10.10 (continua reportando 0 na Falha 7!)
    upsert_item(
        api,
        web_id,
        {
            "name": "DNS interno: resolucao loja.cafeplanalto.lab",
            "key_": "net.dns[172.20.10.10,loja.cafeplanalto.lab,A,2,1]",
            "type": 0,
            "value_type": 3,
            "interfaceid": web_if,
            "delay": "15s",
        },
    )
    upsert_trigger(
        api,
        description="DNS: Falha na resolucao de loja.cafeplanalto.lab (CoreDNS indisponivel)",
        expression="max(/web/net.dns[172.20.10.10,loja.cafeplanalto.lab,A,2,1],#2)=0",
        priority=4,
        comments="CoreDNS (172.20.10.10:53) nao respondeu consultas para loja.cafeplanalto.lab.",
    )

    # Simple check TCP na porta 5432 garante disparo imediato do trigger PostgreSQL na Tarefa 4 (docker stop db)
    upsert_item(
        api,
        db_id,
        {
            "name": "PostgreSQL: Disponibilidade da porta TCP 5432",
            "key_": "net.tcp.service[tcp,172.20.10.22,5432]",
            "type": 3,
            "value_type": 3,
            "interfaceid": db_if,
            "delay": "15s",
        },
    )
    upsert_trigger(
        api,
        description="PostgreSQL: Banco de dados indisponivel (porta TCP 5432)",
        expression="max(/db/net.tcp.service[tcp,172.20.10.22,5432],#2)=0",
        priority=4,
        comments="Servico PostgreSQL (172.20.10.22:5432) inacessivel na LAN Servicos.",
    )

    ensure_web_scenario(api, web_id)
    ensure_dependencies(api, r_filial_id, cliente_id, sonda_id, wan_trig_id)

    all_hosts = [r_matriz_id, r_filial_id, dns_id, web_id, api_id, db_id, cliente_id, sonda_id]

    # Ajusta itens ICMP dos roteadores/hosts para 15s, garantindo deteccao < 45s nos ensaios ao vivo
    icmp_items = api.call(
        "item.get",
        {
            "hostids": all_hosts,
            "filter": {"key_": ["icmpping", "icmppingloss", "icmppingsec"]},
            "output": ["itemid", "delay"],
        },
    )
    for it in icmp_items:
        if it.get("delay") != "15s":
            api.call("item.update", {"itemid": it["itemid"], "delay": "15s"})

    ensure_map_and_dashboard(api, all_hosts)
    ensure_telegram_and_action(api, bot_token, chat_id)
    cleanup_stale_lld_items(api, [r_matriz_id, r_filial_id])
    trigger_immediate_checks(api, all_hosts)

    print("OK: Zabbix provisionado com sucesso (8 hosts, templates, LLD 2m, web check 2 passos, dependencias, mapa Z7 e dashboard Z8).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
