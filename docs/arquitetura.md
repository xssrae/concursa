# ADR-001: Coleta no servidor e app nativo no iPad

**Status:** Aceita (fontes e bundle identifier confirmados)
**Data:** 2026-12-08
**Decide:** dona/dono do projeto

## Contexto

Rastrear editais de concursos de TI e consultá-los no iPad, com aviso de editais novos.
O iPadOS não garante quando, nem por quanto tempo, uma tarefa em segundo plano roda.
Uso previsto: uma pessoa, uma coleta por dia, centenas ou poucos milhares de editais.

## Decisão

Backend em Python (coleta, SQLite, API, notificações) e app SwiftUI que só consome a API.

```
INLABS (XML do DOU) ─┐
Páginas de órgãos ───┼─> coletores ─> filtro de TI ─> dedup ─> SQLite ─> API (HTTPS) ─> app iPad
                     ┘                                            └────> APNs / SMTP
```

A coleta (`rastreador run`, agendada) e a API (`rastreador serve`) são processos separados
que compartilham o arquivo SQLite em modo WAL.

## Opções consideradas

| Opção | Complexidade | Custo | A favor | Contra |
|---|---|---|---|---|
| **A. Backend + app SwiftUI** (escolhida) | Alta | Servidor + conta Apple paga | Coleta confiável, push nativo, offline | Exige macOS para compilar |
| B. Coleta no próprio iPad | Média | Conta Apple | Sem servidor | Execução em segundo plano não garantida |
| C. Cron em CI publicando JSON estático | Baixa | Quase zero | Sem servidor para manter | Favoritos, token e registro de push não cabem bem |
| D. Backend + app web instalável (PWA) | Média | Só servidor | Sem Mac, sem conta Apple, desenvolve no Windows | Não é nativo: sem Keychain, SwiftData e TestFlight |

A D é a alternativa a considerar se não houver Mac nem conta Apple. O backend e o
contrato da API são os mesmos em A e D, então essa escolha não bloqueia o backend.

## Consequências

- O app fica simples: nenhuma lógica de coleta, só leitura, cache e marcações.
- É preciso operar um servidor com HTTPS válido (o ATS fica sem exceções).
- Seletores e formatos de fonte quebram; `/api/health` mostra o resultado da última coleta por fonte.
- Um token fixo serve a uma pessoa. Vários usuários exigiriam contas e tabelas por usuário.
- SQLite basta nessa escala; migrar só se houver várias instâncias escrevendo.

## Fontes

Checagem feita em 2026-12-08.

| Fonte | O que foi visto | Situação |
|---|---|---|
| **DOU, seção 3, via INLABS** | Canal oficial de XML/PDF com script de download publicado pela Imprensa Nacional; exige cadastro | **Ativa** (fonte principal) |
| **Câmara dos Deputados** | Listagem em `www2.camara.leg.br`, permitida pelo `robots.txt`; títulos nem sempre citam a especialidade | **Ativa**; só lê a listagem |
| TJDFT | Páginas permitidas, mas sem menção a cargos; os editais saem no DOU | Configurada e **desligada** |
| TRE-DF | `robots.txt` respondeu 403 | Fora |
| PCI Concursos | Termos proíbem raspagem e republicação sem autorização escrita | Fora |
| Concursos no Brasil | Termos proíbem armazenar o conteúdo em base de dados para terceiros | Fora |
| Ache Concursos | Termos proíbem publicação sem autorização | Fora |

**Não há agregador.** Para ter um, é preciso pedir autorização escrita. Os termos de uso da
Câmara e do TJDFT não foram lidos.

### Regra de robots.txt

- Fonte HTML: só coleta se o `robots.txt` puder ser lido (404 conta como "sem restrições").
  Resposta 4xx ou uma página HTML no lugar do arquivo bloqueiam a fonte.
- **Exceção, só para o INLABS:** o firewall do site rejeita o pedido do `robots.txt`. Por ser
  um canal oficial de download automatizado, aplica-se a RFC 9309: `robots.txt` indisponível
  não proíbe o acesso. Um `Disallow` legível seria obedecido, e erros 5xx bloqueiam.

**Cobertura:** o DOU traz órgãos federais. Concursos do GDF (DODF), estaduais e municipais
não aparecem nele.

## Pontos de projeto que mudam a implementação

1. **O DOU é texto livre.** Vagas, salário e datas de inscrição são extraídos por padrões e
   podem ficar nulos; o status então é `desconhecido`.
2. **Nem todo ato é um edital de abertura.** Retificações e prorrogações atualizam o edital
   existente; resultados e convocações são descartados.
3. **Dedup.** O link do DOU pode apontar para uma página com vários atos. A chave é
   `(fonte, id da matéria)`; o link só deduplica quando é exclusivo do edital. A segunda
   chave é `(órgão normalizado, número/ano)`.
4. **Filtro.** "TI" e "DBA" só casam como palavra inteira. "redes" e "infraestrutura" geram
   falsos positivos ("redes de ensino", obras), então `keywords.yaml` aceita também `excluir`.
5. **robots.txt com curingas.** `urllib.robotparser` não interpreta `*` no caminho; usar `protego`.
6. **User-Agent.** O contato vem de `RASTREADOR_CONTATO`; sem ele a coleta não inicia.

## Modelo de dados (SQLite)

```sql
CREATE TABLE execucoes (
  id INTEGER PRIMARY KEY,
  iniciada_em TEXT NOT NULL,
  terminada_em TEXT
);
CREATE TABLE execucao_fontes (
  execucao_id INTEGER NOT NULL REFERENCES execucoes(id),
  fonte TEXT NOT NULL,
  ok INTEGER NOT NULL,
  encontrados INTEGER NOT NULL DEFAULT 0,
  novos INTEGER NOT NULL DEFAULT 0,
  erro TEXT,
  PRIMARY KEY (execucao_id, fonte)
);
CREATE TABLE editais (
  id INTEGER PRIMARY KEY,
  orgao TEXT NOT NULL,
  orgao_norm TEXT NOT NULL,
  numero TEXT,                      -- "1/2026"
  titulo TEXT NOT NULL,
  link_oficial TEXT NOT NULL,
  link_exclusivo INTEGER NOT NULL DEFAULT 1,
  fonte TEXT NOT NULL,
  id_na_fonte TEXT,
  publicado_em TEXT,                -- data
  inscricao_inicio TEXT,            -- data
  inscricao_fim TEXT,               -- data
  vagas_total INTEGER,
  salario_min_centavos INTEGER,
  salario_max_centavos INTEGER,
  texto_busca TEXT NOT NULL,        -- minúsculo e sem acento
  coletado_em TEXT NOT NULL,        -- última coleta
  criado_em TEXT NOT NULL,
  atualizado_em TEXT NOT NULL,
  execucao_criacao_id INTEGER NOT NULL REFERENCES execucoes(id),
  favorito INTEGER NOT NULL DEFAULT 0,
  visto INTEGER NOT NULL DEFAULT 0
);
CREATE UNIQUE INDEX ux_editais_fonte ON editais(fonte, id_na_fonte) WHERE id_na_fonte IS NOT NULL;
CREATE UNIQUE INDEX ux_editais_link ON editais(link_oficial) WHERE link_exclusivo = 1;
CREATE UNIQUE INDEX ux_editais_numero ON editais(orgao_norm, numero) WHERE numero IS NOT NULL;

CREATE TABLE cargos (
  id INTEGER PRIMARY KEY,
  edital_id INTEGER NOT NULL REFERENCES editais(id) ON DELETE CASCADE,
  nome TEXT NOT NULL,
  vagas INTEGER,
  salario_centavos INTEGER
);
CREATE TABLE dispositivos (
  token_apns TEXT PRIMARY KEY,
  ambiente TEXT NOT NULL CHECK (ambiente IN ('sandbox','producao')),
  atualizado_em TEXT NOT NULL
);
CREATE TABLE notificacoes (
  edital_id INTEGER NOT NULL REFERENCES editais(id) ON DELETE CASCADE,
  canal TEXT NOT NULL,
  enviada_em TEXT NOT NULL,
  PRIMARY KEY (edital_id, canal)
);
```

O `status` não é gravado: é calculado na leitura (ver [api.md](api.md)), para não envelhecer.

## Etapas

1. Contrato da API e modelo de dados: feito.
2. Backend com testes, coletores, Dockerfile e agendamento: feito.
3. App SwiftUI, testes e script de TestFlight: escrito, **falta compilar em macOS**.

Um órgão novo entra só pelo `sources.yaml` se a listagem for HTML estático. Páginas que
dependem de JavaScript ou têm outro formato exigem código.

## Pendências

- [ ] Criar a conta no INLABS e conferir a primeira coleta real.
- [ ] Compilar e testar o app (Mac próprio ou o workflow de CI).
- [ ] Conta paga do Apple Developer Program (push e TestFlight).
- [ ] Escolher a hospedagem (ver [instalacao.md](instalacao.md)).
