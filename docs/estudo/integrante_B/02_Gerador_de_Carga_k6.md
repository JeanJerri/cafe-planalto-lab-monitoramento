# B2 — Gerador de Carga Contínua com `k6`

## 1. Por que isso existe?
Sem clientes acessando a loja continuamente, todos os gráficos de taxa, latência e erros ficariam zerados. Na **Tarefa 3** do novo barema (`POST /admin/caos` com `taxa_erro=0.2`), o professor destaca explicitamente que **sem requisições em andamento a taxa de erros não aparece no painel RED nem dispara o alerta**.

Por isso o **`cliente-carga`** roda continuamente na **Filial (`172.20.20.20`)**, simulando clientes comprando café o tempo todo através da WAN (`r-filial` → `r-matriz`).

---

## 2. Como funciona e onde está no projeto?

Usamos o **`k6`**, ferramenta leve da Grafana Labs que mantém taxa constante de requisições HTTP usando pouca RAM.

Os 3 arquivos ficam em [`integrante_B/loadgen/`](../../../integrante_B/loadgen/):
1. **[`Dockerfile`](../../../integrante_B/loadgen/Dockerfile):** combina o binário do `k6` com Alpine Linux equipado com `iproute2`, `ping`, `traceroute`, `curl` e `dig` — permitindo rodar tanto a carga contínua quanto os testes de rede da Filial (`traceroute`, `curl`, `ping`, `dig`) no mesmo contêiner.
2. **[`script.js`](../../../integrante_B/loadgen/script.js):** usa o executor `constant-arrival-rate` (`TARGET_RPS = 10` req/s):
   - **65%** consulta catálogo (`GET /produtos`)
   - **25%** cria pedido (`POST /pedidos` como cliente `filial-carga`)
   - **5%** abre `/` e **5%** consulta `/health`
   - *Por que `constant-arrival-rate`?* Garante pressão constante de `10 req/s` mesmo se houver atraso na rede ou na API, alocando VUs conforme necessário.
3. **[`entrypoint.sh`](../../../integrante_B/loadgen/entrypoint.sh):** aguarda `STARTUP_DELAY` segundos após `wait-data.sh` e executa o `k6` em loop contínuo.

---

## 3. Valide em 10 segundos + "E se eu tirasse isso?"

1. No terminal Ubuntu, confira os logs do gerador de carga na Filial:
   ```bash
   sudo docker logs --tail 8 clab-cafeplanalto-cliente-carga
   ```
2. Abra `http://127.0.0.1:8088` → aba **"Pedidos Recentes"** e clique em **"Atualizar lista"**: o total de pedidos e o faturamento crescem continuamente com compras do cliente `filial-carga`.
3. **E se o `cliente-carga` ficasse na LAN Serviços em vez da Filial?** O tráfego não atravessaria a WAN (`r-filial` → `r-matriz`), quebrando o cenário de degradação e queda da filial.
