# Contrato da API

> Vale para o `backend/` da versão anterior. O app atual não usa servidor.

Referência única para o backend e o app. Versão 1.

## Convenções

- Somente HTTPS em produção (TLS no proxy).
- `Authorization: Bearer <token>` em todas as rotas, menos `GET /api/health`.
  O token vem de `RASTREADOR_API_TOKEN`; sem ao menos 16 caracteres a API não sobe.
- JSON em UTF-8, chaves em `snake_case`. Campos sem valor vêm como `null`, nunca omitidos.
- Datas: `AAAA-MM-DD`. Instantes: ISO 8601 em UTC sem frações (`2026-12-08T09:00:00Z`).
- Valores em dinheiro: inteiros em centavos.
- Documentação interativa em `/docs`.

## Objeto Edital

```json
{
  "id": 42,
  "orgao": "Órgão de Exemplo",
  "numero": "1/2026",
  "titulo": "Edital nº 1/2026 - Abertura",
  "cargos": [
    { "nome": "Analista de Tecnologia da Informação", "vagas": 3, "salario_centavos": 1250000 }
  ],
  "vagas_total": 3,
  "salario_min_centavos": 1250000,
  "salario_max_centavos": 1250000,
  "inscricao_inicio": "2026-12-10",
  "inscricao_fim": "2027-01-10",
  "status": "desconhecido",
  "link_oficial": "https://exemplo.gov.br/editais/1-2026",
  "fonte": "dou",
  "publicado_em": "2026-12-08",
  "coletado_em": "2026-12-08T09:00:00Z",
  "criado_em": "2026-12-08T09:00:00Z",
  "atualizado_em": "2026-12-08T09:00:00Z",
  "novo": true,
  "favorito": false,
  "visto": false
}
```

- `cargos` pode ser `[]`; `numero`, vagas, salários, datas de inscrição e `publicado_em` podem ser `null`.
- `numero` é `número/ano`; séries paralelas de um órgão levam prefixo (`PLF-1/2026`).
- `status`, calculado com a data de `America/Sao_Paulo`:
  - `encerrado`: `inscricao_fim` anterior a hoje;
  - `aberto`: `inscricao_fim` hoje ou depois, e `inscricao_inicio` nula, hoje ou antes;
  - `desconhecido`: os demais casos, inclusive inscrições que ainda não começaram.
- `novo`: criado na execução de coleta mais recente já concluída.

## Rotas

### `GET /api/editais`

| Parâmetro | Tipo | Observação |
|---|---|---|
| `status` | `aberto`, `encerrado`, `desconhecido` | |
| `orgao` | texto | igualdade, sem acento e sem caixa |
| `q` | texto | procura em órgão, título e cargos, sem acento e sem caixa |
| `data_campo` | `publicado_em` (padrão), `inscricao_inicio`, `inscricao_fim`, `coletado_em` | |
| `data_de`, `data_ate` | data | inclusivas; em `coletado_em` vale a data em UTC |
| `favorito`, `visto` | booleano | |
| `pagina` | inteiro ≥ 1 | padrão 1 |
| `por_pagina` | 1 a 100 | padrão 20 |

Ordem: `criado_em` decrescente, depois `id` decrescente.

```json
{ "itens": [], "pagina": 1, "por_pagina": 20, "total": 0 }
```

### `GET /api/editais/{id}`

Devolve um Edital. `404` se não existir.

### `GET /api/editais/novos?desde=<instante>`

Editais com `criado_em >= desde`. Aceita `pagina` e `por_pagina`.

```json
{ "itens": [], "pagina": 1, "por_pagina": 20, "total": 0, "consultado_em": "2026-12-08T09:05:00Z" }
```

Use `consultado_em` como o próximo `desde` e descarte `id` repetido.

### Favorito e visto

- `POST /api/editais/{id}/favorito` e `DELETE /api/editais/{id}/favorito`
- `POST /api/editais/{id}/visto` e `DELETE /api/editais/{id}/visto`

Sem corpo, idempotentes. Devolvem o Edital atualizado; `404` se não existir.

### `GET /api/orgaos`

Para o filtro do app: `{ "itens": ["Órgão de Exemplo"] }`.

### Dispositivos (push)

- `PUT /api/dispositivos/{token_apns}` com `{ "ambiente": "sandbox" }` ou `"producao"`: `204`.
- `DELETE /api/dispositivos/{token_apns}`: `204`.

### `GET /api/health`

Sem autenticação. Não expõe mensagens de erro.

```json
{
  "status": "ok",
  "ultima_execucao": {
    "terminada_em": "2026-12-08T09:03:00Z",
    "fontes": [{ "fonte": "dou", "ok": true }]
  }
}
```

`status` é `degradado` se alguma fonte falhou. `ultima_execucao` é `null` antes da primeira coleta.

O teste de conexão do app chama `/api/health` e depois `/api/editais?por_pagina=1` para validar o token.

## Erros

```json
{ "erro": { "codigo": "token_invalido", "mensagem": "Token ausente ou inválido." } }
```

| HTTP | `codigo` |
|---|---|
| 401 | `token_invalido` |
| 404 | `nao_encontrado` |
| 405 | `metodo_nao_permitido` |
| 422 | `parametro_invalido` |
| 500 | `erro_interno` |

## Notificação push

```json
{
  "aps": { "alert": { "title": "Novo edital de TI", "body": "Órgão de Exemplo" }, "sound": "default" },
  "edital_id": 42
}
```

Com vários editais novos, vai um único push de resumo, sem `edital_id`.
