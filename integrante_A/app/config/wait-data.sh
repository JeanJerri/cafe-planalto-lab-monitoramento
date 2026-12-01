#!/bin/sh
set -eu

echo "[startup] Aguardando rede de dados..."

while ! ip -4 addr show dev eth1 2>/dev/null \
    | grep -q 'inet 172\.20\.'; do
    sleep 1
done

while ! ip -4 route show 172.20.0.0/16 \
    | grep -q 'via'; do
    sleep 1
done

echo "[startup] Rede de dados configurada"

exec "$@"
