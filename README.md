# Editais TI

Rastreador de editais de concursos públicos de TI: um backend em Python coleta e expõe os
editais, e um app para iPad os consulta. A coleta fica no servidor porque o iPadOS não
garante execução em segundo plano.

```
backend/   Python: coletores, SQLite, API, notificações e testes
ios/       App SwiftUI para iPad (projeto gerado pelo XcodeGen)
docs/      Arquitetura, contrato da API e instalação no servidor
```

- [Arquitetura e fontes](docs/arquitetura.md)
- [Contrato da API](docs/api.md)
- [Instalação no servidor e HTTPS](docs/instalacao.md)

## Estado atual

| Parte | Situação |
|---|---|
| Backend | Testes passando (Python 3.12 e 3.14). API e CLI executadas localmente. |
| Coletor da Câmara | Executado contra a página real. |
| Coletor do DOU | Testado só com amostras sintéticas; falta uma conta no INLABS. |
| App iPad | **Código escrito, nunca compilado.** Exige macOS. |
| Docker, push, e-mail, TestFlight | Não executados. |

Veja [o que não foi validado](#o-que-não-foi-validado).

## Backend

Requer Python 3.11 ou superior.

### Windows (PowerShell)

```powershell
cd backend
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install -e ".[dev]"
Copy-Item .env.example .env
```

### Linux ou macOS

```bash
cd backend
python3 -m venv .venv
. .venv/bin/activate
pip install -e ".[dev]"
cp .env.example .env
```

Preencha o `.env`:

| Variável | Para quê |
|---|---|
| `RASTREADOR_API_TOKEN` | Token da API (mínimo de 16 caracteres) |
| `RASTREADOR_CONTATO` | Contato enviado aos sites no User-Agent |
| `INLABS_EMAIL`, `INLABS_SENHA` | Conta gratuita em <https://inlabs.in.gov.br> |
| `SMTP_*` | Aviso por e-mail (opcional) |
| `APNS_*` | Push no iPad (opcional) |

Gere um token com `python -c "import secrets; print(secrets.token_urlsafe(32))"`.

### Comandos

```
python -m rastreador run                    # coleta completa e avisos
python -m rastreador serve                  # API em http://127.0.0.1:8000 (/docs)
python -m rastreador export --format csv    # CSV na saída padrão (--saida arquivo.csv)
pytest                                      # testes, sem acesso à internet
```

### Agendamento diário

O INLABS publica a edição do dia a partir das 10h de Brasília. Com cron:

```cron
0 11 * * * cd /opt/editais-ti/backend && .venv/bin/python -m rastreador run >> data/coleta.log 2>&1
```

Há também um `systemd timer` em [backend/deploy](backend/deploy); veja
[docs/instalacao.md](docs/instalacao.md).

### Docker

```bash
cd backend
docker compose up -d --build api
docker compose run --rm coleta
```

### Palavras-chave e fontes

- [backend/config/keywords.yaml](backend/config/keywords.yaml): o que conta como TI.
- [backend/config/sources.yaml](backend/config/sources.yaml): fontes ativas. Um órgão com
  listagem em HTML estático entra só por esse arquivo; leia antes o `robots.txt` e os termos
  do site. Páginas que dependem de JavaScript exigem um coletor novo.

`GET /api/health` responde `degradado` quando alguma fonte falhou na última coleta. O motivo
fica no log da coleta.

## App para iPad

Requer macOS, Xcode 16 ou superior e XcodeGen (`brew install xcodegen`). Alvo: iPadOS 17.

```bash
cd ios
xcodegen generate
open EditaisTI.xcodeproj
```

Testes em um simulador de iPad:

```bash
bash ios/scripts/testar.sh
```

No primeiro uso o app abre as Configurações: informe o endereço **HTTPS** do servidor e o
token (o nome é opcional e aparece só na saudação), e toque em "Testar conexão".

Atalhos de teclado: ⌘F busca, ⌘R atualiza, ⌘D favorita, ⌘, abre as Configurações.

Nome, bundle identifier e Team ID ficam no topo de [ios/project.yml](ios/project.yml).
Se trocar o bundle identifier, troque também `APNS_BUNDLE_ID` no `.env` do servidor.

### Sem um Mac

O arquivo [.github/workflows/ci.yml](.github/workflows/ci.yml) compila e testa o app em um
runner macOS do GitHub Actions a cada envio. Basta colocar esta pasta em um repositório no
GitHub. Em repositório privado, minutos de macOS consomem a cota bem mais rápido.

## Assinatura e publicação no TestFlight

Exige a conta paga do Apple Developer Program.

1. **Team ID:** em <https://developer.apple.com/account>, nos detalhes da associação.
   Coloque em `DEVELOPMENT_TEAM` no `project.yml`.
2. **Identificador do app:** em *Certificates, Identifiers & Profiles > Identifiers*, registre
   `br.com.raquelfontes.editaisti` com a capacidade **Push Notifications**.
3. **Chave de push:** em *Keys*, crie uma chave com *Apple Push Notifications service* e baixe
   o `.p8` (só é possível uma vez). No `.env` do servidor, preencha `APNS_ARQUIVO_CHAVE`,
   `APNS_KEY_ID`, `APNS_TEAM_ID` e `APNS_BUNDLE_ID`.
4. **Registro no App Store Connect:** *Apps > + > New App*, plataforma iOS, com o mesmo
   bundle identifier.
5. **Chave da API do App Store Connect:** *Users and Access > Integrations*. Use o papel
   *Admin*, necessário para a assinatura automática criar certificados.
6. **Certificado e provisioning profile:** o script usa assinatura automática
   (`-allowProvisioningUpdates`), que cria o certificado de distribuição e o perfil
   *App Store Connect*. Se preferir manual, crie ambos no portal e escolha-os no Xcode.
7. **Envio:**

   ```bash
   TEAM_ID=XXXXXXXXXX ASC_KEY_ID=YYYYYYYYYY ASC_ISSUER_ID=zzzz-zzzz \
   ASC_KEY_PATH=~/chaves/AuthKey_YYYYYYYYYY.p8 bash ios/scripts/testflight.sh
   ```

8. **Instalação:** após o processamento, adicione-se como testador interno na aba
   *TestFlight* e instale pelo app TestFlight no iPad.

Nenhuma chave (`.p8`) deve entrar no repositório; o `.gitignore` já as bloqueia.

## O que não foi validado

Este projeto foi escrito em Windows, sem macOS, sem conta Apple e sem conta no INLABS.

- **App iPad:** não houve geração pelo XcodeGen, compilação, XCTest nem XCUITest. Espere
  ajustes no primeiro build.
- **DOU:** o login e o download seguem o script oficial, mas nunca foram executados aqui. O
  formato do XML não tem documentação oficial; os nomes dos campos foram inferidos. Confira
  os primeiros resultados contra o próprio DOU.
- **Extração de campos:** vagas, salário, prazos, número e cargos saem de texto livre por
  padrões. Foram testados com amostras sintéticas, não com editais reais.
- **Push APNs, e-mail SMTP, TestFlight:** testados só com simulações ou não executados.
- **Docker, systemd, cron e Python 3.11:** não executados (o CI cobre Docker e 3.11).
- **Termos de uso** da Câmara e do TJDFT: não foram lidos; só os `robots.txt`.

## Fontes que ficaram de fora

| Fonte | Motivo |
|---|---|
| PCI Concursos | Os termos proíbem raspagem e republicação sem autorização escrita |
| Concursos no Brasil | Os termos proíbem armazenar o conteúdo em base de dados para terceiros |
| Ache Concursos | Os termos proíbem publicação sem autorização |
| TRE-DF (site próprio) | O `robots.txt` respondeu 403. Editais publicados no DOU seguem cobertos |
| TJDFT (site próprio) | Configurado, mas desligado: as páginas não citam os cargos |
| DODF, diários estaduais e municipais | Não estão no escopo desta versão |
