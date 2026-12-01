#!/bin/sh
set -eu

CONF=/etc/zabbix/cafeplanalto-agent2.conf

zabbix_agent2 -T -c "$CONF"

su -s /bin/sh -c \
  'nohup /usr/sbin/zabbix_agent2 -c /etc/zabbix/cafeplanalto-agent2.conf </dev/null >/tmp/zabbix-agent2-startup.log 2>&1 &' \
  zabbix

echo "Inicializacao do Agent 2 solicitada"
