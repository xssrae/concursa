# ADR-002: Concursa, app de estudos local com IA

**Status:** Aceita
**Data:** 2026-12-30
**Substitui:** ADR-001 (rastreador de editais com coleta no servidor)

## Requisitos

Funcionais:
- Escolher concursos em foco (órgão + banca), com cargo, matérias e datas.
- Resumos, questões no estilo da banca e tira-dúvidas com IA.
- Registrar o estudo e ver dias, semanas e meses estudados.
- Calendário de provas e de fim de inscrições.
- Buscar concursos em PCI Concursos, Quadrix, FGV e Cebraspe.

Não funcionais e restrições:
- Uma pessoa, um aparelho (iPhone ou iPad, iOS 17+).
- Funcionar sem servidor próprio e sem conta paga da Apple.
- Tudo, exceto IA e busca, funciona offline.

## Desenho

```
            ┌────────────────────── app (SwiftUI) ──────────────────────┐
            │  Início · Estudar · Calendário · Progresso · Concursos    │
            │        │                │                    │            │
            │   SwiftData        ServicoDeIA          SafariView        │
            │  (no aparelho)          │            (sites de concursos) │
            └─────────────────────────┼─────────────────────────────────┘
                          HTTPS + SSE │  chave no Keychain
                                      ▼
                       api.anthropic.com  /v1/messages
```

## Decisões e o que se perde com cada uma

| Decisão | A favor | Contra |
|---|---|---|
| Dados só no aparelho (SwiftData) | Sem servidor, offline, privado | Sem sincronização; apagar o app apaga o histórico |
| Chamar a API direto, com a chave de quem usa | Nada para hospedar; a chave não vai para o código | Só serve para uso pessoal. Para distribuir, é preciso um backend que guarde a chave |
| Busca abrindo os sites dentro do app | Respeita os termos de uso | O cadastro do concurso é manual ou pela importação do edital |
| Importar edital (PDF) com IA | Preenche órgão, banca, datas e matérias | Custa tokens; o resultado precisa ser conferido |

### Por que não há coleta automática

Conferido em 2026-12-30:

- **PCI Concursos:** os termos de uso proíbem raspagem e download automatizado, inclusive para
  uso pessoal, e a criação de apps sobre o conteúdo. Não há API nem feed.
- **Quadrix:** os termos restringem o acesso à interface oficial e proíbem redistribuição.
- **FGV:** o `robots.txt` permite a listagem, mas os termos (PDF) não foram lidos.
- **Cebraspe:** a listagem não vem no HTML.

## Dados

| Modelo | Campos principais |
|---|---|
| `Concurso` | órgão, banca, cargo, matérias, data da prova, fim das inscrições, link, em foco |
| `SessaoDeEstudo` | início, minutos, matéria, concurso |
| `Material` | resumo gerado e salvo |
| `RespostaDeQuestao` | matéria, concurso, acertou, data |

Semanas começam na segunda. As estatísticas são calculadas na leitura, sem totais gravados.

## IA

- Modelo `claude-opus-5-6`, esforço `medium`, sempre com streaming.
- Questões e leitura de edital usam saída estruturada (JSON Schema) e são validadas no app.
- O perfil de cada banca (formato e estilo) entra no prompt de sistema (`Banca.swift`).
- Recusas e respostas cortadas viram mensagem de erro; nada parcial é salvo.
- Questões geradas são treino. Não são questões oficiais e podem conter erros.

## O que rever se o app crescer

1. Várias pessoas: backend com contas, que guarda a chave e limita o custo.
2. Vários aparelhos: sincronização por CloudKit (exige conta paga da Apple).
3. Calendário automático: pedir autorização às bancas ou usar só o Diário Oficial. O
   coletor do DOU continua em [`backend/`](../backend), hoje sem uso pelo app.
4. Lembretes de prova com notificações locais.
