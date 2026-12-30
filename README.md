# Concursa

App para iPhone e iPad de estudo para concursos públicos: resumos, questões no estilo da banca e
tira-dúvidas com IA, registro de estudo e calendário de provas.

- **Meus concursos:** órgão, banca, cargo, matérias e datas. O PDF do edital preenche os campos.
- **Estudar:** resumos (podem ser salvos), questões comentadas e conversa com um professor IA.
- **Agenda:** provas, fim das inscrições e dias estudados.
- **Progresso:** cronômetro, registro manual e totais por dia, semana e mês.
- **Busca:** abre PCI Concursos, Quadrix, FGV e Cebraspe dentro do app. Nada é copiado
  automaticamente; [veja o motivo](docs/arquitetura.md#por-que-não-há-coleta-automática).

Os dados ficam só no aparelho. Não há servidor para instalar.

## Rodar

Requer macOS, Xcode 16 ou superior e XcodeGen (`brew install xcodegen`). Alvo: iOS e iPadOS 17.

```bash
cd ios
xcodegen generate
open Concursa.xcodeproj
```

Testes (iPad por padrão):

```bash
bash ios/scripts/testar.sh
```

```bash
DISPOSITIVO=iPhone bash ios/scripts/testar.sh
```

## Ligar a IA

Crie uma chave em <https://platform.claude.com/settings/keys> e informe-a no app, em
**Ajustes**. Ela fica no Keychain. O uso é cobrado na sua conta da Anthropic (o modelo
`claude-opus-5-6` custa US$ 4 por milhão de tokens de entrada e US$ 20 de saída, preço
consultado em dezembro de 2026) e a API retém os dados por 30 dias.

## Instalar por cabo

Basta um Apple ID gratuito.

1. Ligue o aparelho ao Mac e toque em **Confiar**.
2. No aparelho, ative *Ajustes > Privacidade e Segurança > Modo de Desenvolvedor*.
3. No Xcode, adicione seu Apple ID em *Settings > Accounts*.
4. Rode `bash ios/scripts/instalar.sh` (`DEMO=1` abre com dados fictícios, sem chave).

Com a conta gratuita o app expira em 7 dias; rode o script de novo para renovar. Os dados
continuam no aparelho.

## TestFlight

Exige a conta paga do Apple Developer Program. Registre o identificador
`br.com.raquelfontes.editaisti` (mantido da versão anterior), crie o app no App Store Connect e
uma chave da API, e rode:

```bash
TEAM_ID=XXXXXXXXXX ASC_KEY_ID=YYYYYYYYYY ASC_ISSUER_ID=zzzz-zzzz ASC_KEY_PATH=~/chaves/AuthKey_YYYYYYYYYY.p8 bash ios/scripts/testflight.sh
```

Antes de distribuir a outras pessoas, veja o [ADR](docs/arquitetura.md): a chave por aparelho
serve só para uso pessoal.

## O que não foi validado

- **Chamadas reais à IA:** testadas só com respostas simuladas; nenhuma chave foi usada.
- **App em aparelho real:** executado apenas em simulador.
- **Perfis das bancas** ([Banca.swift](ios/Concursa/Models/Banca.swift)): são descrições gerais
  do estilo de cada uma; ajuste conforme as provas que você estudar.

## Backend antigo

[`backend/`](backend) é o coletor de editais da versão anterior (Editais TI). O app não o usa
mais. Ele continua com seus testes; a documentação está em [docs/api.md](docs/api.md) e
[docs/instalacao.md](docs/instalacao.md).
