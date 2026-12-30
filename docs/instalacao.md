# Instalação no servidor

> Vale para o `backend/` da versão anterior. O app atual não usa servidor.

O app só fala **HTTPS** com certificado válido. Escolha um caminho para o TLS.

## Opção A: VPS com Docker e Caddy

Precisa de um domínio apontando para o servidor e das portas 80 e 443 abertas.

```bash
git clone <seu-repositorio> /opt/editais-ti
cd /opt/editais-ti/backend
cp .env.example .env        # preencha, inclusive DOMINIO
mkdir -p segredos           # coloque aqui o .p8 do APNs, se houver
docker compose --profile https up -d --build
docker compose run --rm coleta
```

O contêiner roda como o usuário 10001. Para ele ler a chave:
`sudo chown 10001 segredos/*.p8 && chmod 400 segredos/*.p8`.

Agende a coleta no `crontab -e` do servidor:

```cron
0 11 * * * cd /opt/editais-ti/backend && docker compose run --rm coleta >> coleta.log 2>&1
```

## Opção B: Linux ou Raspberry Pi com systemd

```bash
sudo useradd --system --home /opt/editais-ti rastreador
sudo git clone <seu-repositorio> /opt/editais-ti
cd /opt/editais-ti/backend
sudo python3 -m venv .venv
sudo .venv/bin/pip install -e .
sudo cp .env.example .env   # preencha
sudo mkdir -p data
sudo chown rastreador data .env
sudo chmod 600 .env
sudo cp deploy/rastreador-*.service deploy/rastreador-coleta.timer /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now rastreador-api.service rastreador-coleta.timer
sudo systemctl start rastreador-coleta.service   # primeira coleta
journalctl -u rastreador-coleta.service
```

A API escuta só em `127.0.0.1:8000`. Para o HTTPS em casa, sem abrir portas no roteador:

- **Tailscale** (acesso só pelos seus aparelhos): instale no servidor e no iPhone ou iPad e rode
  `sudo tailscale serve --bg 8000`. Use no app o endereço `https://...ts.net` mostrado.
- **Cloudflare Tunnel** (endereço público no seu domínio): crie um túnel apontando para
  `http://localhost:8000`.

## Depois de instalar

1. `https://seu-endereco/api/health` deve responder `{"status": "ok", ...}`.
2. No app, informe o endereço e o token e toque em "Testar conexão".
3. Faça cópia periódica do banco (`data/editais.db`, ou o volume `dados`): ele guarda seus
   favoritos e o que já foi lido.

## Observações

- Servidores fora do Brasil podem ser recusados por sites públicos. Se as coletas falharem
  por conexão, teste a partir de um endereço brasileiro.
- Para exigir uma troca de token, altere `RASTREADOR_API_TOKEN`, reinicie a API e atualize o
  app.
