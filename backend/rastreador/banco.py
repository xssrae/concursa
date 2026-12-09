"""Persistência em SQLite: esquema, deduplicação e consultas."""

from __future__ import annotations

import sqlite3
from collections.abc import Iterator
from contextlib import contextmanager
from dataclasses import dataclass
from datetime import date, timedelta
from pathlib import Path

from .modelos import EditalColetado, agora_utc, calcular_status, formatar_instante
from .texto import normalizar

_ESQUEMA = """
CREATE TABLE IF NOT EXISTS execucoes (
  id INTEGER PRIMARY KEY,
  iniciada_em TEXT NOT NULL,
  terminada_em TEXT
);
CREATE TABLE IF NOT EXISTS execucao_fontes (
  execucao_id INTEGER NOT NULL REFERENCES execucoes(id),
  fonte TEXT NOT NULL,
  ok INTEGER NOT NULL,
  encontrados INTEGER NOT NULL DEFAULT 0,
  novos INTEGER NOT NULL DEFAULT 0,
  erro TEXT,
  PRIMARY KEY (execucao_id, fonte)
);
CREATE TABLE IF NOT EXISTS editais (
  id INTEGER PRIMARY KEY,
  orgao TEXT NOT NULL,
  orgao_norm TEXT NOT NULL,
  numero TEXT,
  titulo TEXT NOT NULL,
  link_oficial TEXT NOT NULL,
  link_exclusivo INTEGER NOT NULL DEFAULT 1,
  fonte TEXT NOT NULL,
  id_na_fonte TEXT,
  publicado_em TEXT,
  inscricao_inicio TEXT,
  inscricao_fim TEXT,
  vagas_total INTEGER,
  salario_min_centavos INTEGER,
  salario_max_centavos INTEGER,
  texto_busca TEXT NOT NULL,
  coletado_em TEXT NOT NULL,
  criado_em TEXT NOT NULL,
  atualizado_em TEXT NOT NULL,
  execucao_criacao_id INTEGER NOT NULL REFERENCES execucoes(id),
  favorito INTEGER NOT NULL DEFAULT 0,
  visto INTEGER NOT NULL DEFAULT 0
);
CREATE UNIQUE INDEX IF NOT EXISTS ux_editais_fonte
  ON editais(fonte, id_na_fonte) WHERE id_na_fonte IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS ux_editais_link
  ON editais(link_oficial) WHERE link_exclusivo = 1;
CREATE UNIQUE INDEX IF NOT EXISTS ux_editais_numero
  ON editais(orgao_norm, numero) WHERE numero IS NOT NULL;

CREATE TABLE IF NOT EXISTS cargos (
  id INTEGER PRIMARY KEY,
  edital_id INTEGER NOT NULL REFERENCES editais(id) ON DELETE CASCADE,
  nome TEXT NOT NULL,
  vagas INTEGER,
  salario_centavos INTEGER
);
CREATE INDEX IF NOT EXISTS ix_cargos_edital ON cargos(edital_id);
CREATE TABLE IF NOT EXISTS dispositivos (
  token_apns TEXT PRIMARY KEY,
  ambiente TEXT NOT NULL CHECK (ambiente IN ('sandbox','producao')),
  atualizado_em TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS notificacoes (
  edital_id INTEGER NOT NULL REFERENCES editais(id) ON DELETE CASCADE,
  canal TEXT NOT NULL,
  enviada_em TEXT NOT NULL,
  PRIMARY KEY (edital_id, canal)
);
"""

_CAMPOS_COMPLEMENTARES = (
    "publicado_em",
    "inscricao_inicio",
    "inscricao_fim",
    "vagas_total",
    "salario_min_centavos",
    "salario_max_centavos",
)

CAMPOS_DE_DATA = ("publicado_em", "inscricao_inicio", "inscricao_fim", "coletado_em")


@dataclass
class FiltrosEditais:
    status: str | None = None
    orgao: str | None = None
    q: str | None = None
    data_campo: str = "publicado_em"
    data_de: date | None = None
    data_ate: date | None = None
    favorito: bool | None = None
    visto: bool | None = None
    criado_desde: str | None = None


def _valor(item: EditalColetado, campo: str):
    valor = getattr(item, campo)
    return valor.isoformat() if isinstance(valor, date) else valor


def _texto_de_busca(orgao: str, titulo: str, numero: str | None, cargos: list[str]) -> str:
    return normalizar(" ".join([orgao, titulo, numero or "", *cargos]))


class Banco:
    def __init__(self, caminho: str | Path) -> None:
        self.caminho = Path(caminho)

    @contextmanager
    def conexao(self) -> Iterator[sqlite3.Connection]:
        con = sqlite3.connect(self.caminho, timeout=30)
        con.row_factory = sqlite3.Row
        con.execute("PRAGMA foreign_keys = ON")
        try:
            with con:  # transação: commit no sucesso, rollback na exceção
                yield con
        finally:
            con.close()

    def inicializar(self) -> None:
        self.caminho.parent.mkdir(parents=True, exist_ok=True)
        with self.conexao() as con:
            con.execute("PRAGMA journal_mode = WAL")
            con.executescript(_ESQUEMA)

    # ---------- execuções ----------

    def iniciar_execucao(self) -> int:
        with self.conexao() as con:
            cur = con.execute(
                "INSERT INTO execucoes (iniciada_em) VALUES (?)", (formatar_instante(agora_utc()),)
            )
            return cur.lastrowid

    def registrar_fonte(
        self, execucao_id: int, fonte: str, ok: bool, encontrados: int, novos: int, erro: str | None
    ) -> None:
        with self.conexao() as con:
            con.execute(
                "INSERT OR REPLACE INTO execucao_fontes VALUES (?, ?, ?, ?, ?, ?)",
                (execucao_id, fonte, int(ok), encontrados, novos, erro),
            )

    def terminar_execucao(self, execucao_id: int) -> None:
        with self.conexao() as con:
            con.execute(
                "UPDATE execucoes SET terminada_em = ? WHERE id = ?",
                (formatar_instante(agora_utc()), execucao_id),
            )

    def ultima_execucao(self) -> dict | None:
        with self.conexao() as con:
            execucao = con.execute(
                "SELECT * FROM execucoes WHERE terminada_em IS NOT NULL ORDER BY id DESC LIMIT 1"
            ).fetchone()
            if execucao is None:
                return None
            fontes = con.execute(
                "SELECT fonte, ok FROM execucao_fontes WHERE execucao_id = ? ORDER BY fonte",
                (execucao["id"],),
            ).fetchall()
        return {
            "id": execucao["id"],
            "terminada_em": execucao["terminada_em"],
            "fontes": [{"fonte": f["fonte"], "ok": bool(f["ok"])} for f in fontes],
        }

    # ---------- gravação ----------

    def _localizar(self, con: sqlite3.Connection, item: EditalColetado) -> sqlite3.Row | None:
        if item.id_na_fonte:
            achado = con.execute(
                "SELECT * FROM editais WHERE fonte = ? AND id_na_fonte = ?",
                (item.fonte, item.id_na_fonte),
            ).fetchone()
            if achado:
                return achado
        if item.link_exclusivo:
            achado = con.execute(
                "SELECT * FROM editais WHERE link_oficial = ? AND link_exclusivo = 1",
                (item.link_oficial,),
            ).fetchone()
            if achado:
                return achado
        if item.numero:
            return con.execute(
                "SELECT * FROM editais WHERE orgao_norm = ? AND numero = ?",
                (normalizar(item.orgao), item.numero),
            ).fetchone()
        return None

    def salvar(self, item: EditalColetado, execucao_id: int) -> tuple[bool, int]:
        """Insere ou completa um edital. Devolve (é_novo, id)."""
        agora = formatar_instante(agora_utc())
        with self.conexao() as con:
            atual = self._localizar(con, item)
            if atual is None:
                return True, self._inserir(con, item, execucao_id, agora)
            self._atualizar(con, atual, item, agora)
            return False, atual["id"]

    def _inserir(
        self, con: sqlite3.Connection, item: EditalColetado, execucao_id: int, agora: str
    ) -> int:
        linha = {
            "orgao": item.orgao,
            "orgao_norm": normalizar(item.orgao),
            "numero": item.numero,
            "titulo": item.titulo,
            "link_oficial": item.link_oficial,
            "link_exclusivo": int(item.link_exclusivo),
            "fonte": item.fonte,
            "id_na_fonte": item.id_na_fonte,
            **{campo: _valor(item, campo) for campo in _CAMPOS_COMPLEMENTARES},
            "texto_busca": _texto_de_busca(
                item.orgao, item.titulo, item.numero, [c.nome for c in item.cargos]
            ),
            "coletado_em": agora,
            "criado_em": agora,
            "atualizado_em": agora,
            "execucao_criacao_id": execucao_id,
        }
        colunas = ", ".join(linha)
        marcas = ", ".join("?" for _ in linha)
        cur = con.execute(
            f"INSERT INTO editais ({colunas}) VALUES ({marcas})", tuple(linha.values())
        )
        self._gravar_cargos(con, cur.lastrowid, item)
        return cur.lastrowid

    def _gravar_cargos(self, con: sqlite3.Connection, edital_id: int, item: EditalColetado) -> None:
        con.execute("DELETE FROM cargos WHERE edital_id = ?", (edital_id,))
        con.executemany(
            "INSERT INTO cargos (edital_id, nome, vagas, salario_centavos) VALUES (?, ?, ?, ?)",
            [(edital_id, c.nome, c.vagas, c.salario_centavos) for c in item.cargos],
        )

    def _cargos(self, con: sqlite3.Connection, ids: list[int]) -> dict[int, list[dict]]:
        cargos: dict[int, list[dict]] = {i: [] for i in ids}
        if ids:
            marcas = ", ".join("?" for _ in ids)
            for c in con.execute(
                f"SELECT * FROM cargos WHERE edital_id IN ({marcas}) ORDER BY id", ids
            ):
                cargos[c["edital_id"]].append(
                    {
                        "nome": c["nome"],
                        "vagas": c["vagas"],
                        "salario_centavos": c["salario_centavos"],
                    }
                )
        return cargos

    def _atualizar(
        self, con: sqlite3.Connection, atual: sqlite3.Row, item: EditalColetado, agora: str
    ) -> None:
        """Ato imutável (DOU) só preenche lacunas; página mutável sobrescreve."""
        mudancas: dict[str, object] = {}
        for campo in _CAMPOS_COMPLEMENTARES:
            novo = _valor(item, campo)
            pode = atual[campo] is None or (not item.imutavel and atual["fonte"] == item.fonte)
            if novo is not None and pode and novo != atual[campo]:
                mudancas[campo] = novo
        if not item.imutavel and atual["fonte"] == item.fonte and item.titulo != atual["titulo"]:
            mudancas["titulo"] = item.titulo
        if item.numero and atual["numero"] is None:
            ocupado = con.execute(
                "SELECT 1 FROM editais WHERE orgao_norm = ? AND numero = ?",
                (atual["orgao_norm"], item.numero),
            ).fetchone()
            if not ocupado:
                mudancas["numero"] = item.numero

        cargos_atuais = self._cargos(con, [atual["id"]])[atual["id"]]
        nomes_atuais = [c["nome"] for c in cargos_atuais]
        nomes_novos = [c.nome for c in item.cargos]
        trocar_cargos = bool(nomes_novos) and nomes_novos != nomes_atuais and (
            not nomes_atuais or (not item.imutavel and atual["fonte"] == item.fonte)
        )
        if trocar_cargos:
            self._gravar_cargos(con, atual["id"], item)

        if mudancas or trocar_cargos:
            mudancas["texto_busca"] = _texto_de_busca(
                atual["orgao"],
                mudancas.get("titulo", atual["titulo"]),
                mudancas.get("numero", atual["numero"]),
                nomes_novos if trocar_cargos else nomes_atuais,
            )
            mudancas["atualizado_em"] = agora
        mudancas["coletado_em"] = agora
        self._aplicar(con, atual["id"], mudancas)

    def _aplicar(self, con: sqlite3.Connection, edital_id: int, mudancas: dict) -> None:
        atribuicoes = ", ".join(f"{coluna} = ?" for coluna in mudancas)
        con.execute(
            f"UPDATE editais SET {atribuicoes} WHERE id = ?", (*mudancas.values(), edital_id)
        )

    def aplicar_alteracao(self, item: EditalColetado) -> int | None:
        """Aplica retificação ou prorrogação ao edital referido, se ele já existir."""
        with self.conexao() as con:
            for numero in item.numeros_referidos:
                atual = con.execute(
                    "SELECT * FROM editais WHERE orgao_norm = ? AND numero = ?",
                    (normalizar(item.orgao), numero),
                ).fetchone()
                if atual is None:
                    continue
                mudancas = {
                    campo: _valor(item, campo)
                    for campo in ("inscricao_inicio", "inscricao_fim", "vagas_total")
                    if _valor(item, campo) is not None and _valor(item, campo) != atual[campo]
                }
                if mudancas:
                    mudancas["atualizado_em"] = formatar_instante(agora_utc())
                    self._aplicar(con, atual["id"], mudancas)
                return atual["id"]
        return None

    # ---------- consultas ----------

    def _montar(
        self, linha: sqlite3.Row, cargos: list[dict], ultima: int | None, hoje: date
    ) -> dict:
        inicio = linha["inscricao_inicio"]
        fim = linha["inscricao_fim"]
        return {
            "id": linha["id"],
            "orgao": linha["orgao"],
            "numero": linha["numero"],
            "titulo": linha["titulo"],
            "cargos": cargos,
            "vagas_total": linha["vagas_total"],
            "salario_min_centavos": linha["salario_min_centavos"],
            "salario_max_centavos": linha["salario_max_centavos"],
            "inscricao_inicio": inicio,
            "inscricao_fim": fim,
            "status": calcular_status(
                date.fromisoformat(inicio) if inicio else None,
                date.fromisoformat(fim) if fim else None,
                hoje,
            ),
            "link_oficial": linha["link_oficial"],
            "fonte": linha["fonte"],
            "publicado_em": linha["publicado_em"],
            "coletado_em": linha["coletado_em"],
            "criado_em": linha["criado_em"],
            "atualizado_em": linha["atualizado_em"],
            "novo": linha["execucao_criacao_id"] == ultima,
            "favorito": bool(linha["favorito"]),
            "visto": bool(linha["visto"]),
        }

    def _id_ultima_execucao(self, con: sqlite3.Connection) -> int | None:
        return con.execute(
            "SELECT MAX(id) FROM execucoes WHERE terminada_em IS NOT NULL"
        ).fetchone()[0]

    def listar(
        self,
        filtros: FiltrosEditais,
        hoje: date,
        pagina: int = 1,
        por_pagina: int | None = 20,
    ) -> tuple[list[dict], int]:
        """Lista editais. `por_pagina=None` devolve todos (exportação)."""
        condicoes: list[str] = []
        parametros: list[object] = []

        def exigir(condicao: str, *valores: object) -> None:
            condicoes.append(condicao)
            parametros.extend(valores)

        dia = hoje.isoformat()
        aberto = (
            "(inscricao_fim IS NOT NULL AND inscricao_fim >= ? "
            "AND (inscricao_inicio IS NULL OR inscricao_inicio <= ?))"
        )
        if filtros.status == "aberto":
            exigir(aberto, dia, dia)
        elif filtros.status == "encerrado":
            exigir("(inscricao_fim IS NOT NULL AND inscricao_fim < ?)", dia)
        elif filtros.status == "desconhecido":
            exigir(
                "(inscricao_fim IS NULL OR (inscricao_fim >= ? AND inscricao_inicio > ?))", dia, dia
            )
        if filtros.orgao:
            exigir("orgao_norm = ?", normalizar(filtros.orgao))
        for termo in normalizar(filtros.q or "").split():
            escapado = termo.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
            exigir("texto_busca LIKE ? ESCAPE '\\'", f"%{escapado}%")
        if filtros.data_campo not in CAMPOS_DE_DATA:
            raise ValueError(f"campo de data inválido: {filtros.data_campo}")
        coluna = f"substr({filtros.data_campo}, 1, 10)"
        if filtros.data_de:
            exigir(f"{coluna} >= ?", filtros.data_de.isoformat())
        if filtros.data_ate:
            exigir(f"{coluna} <= ?", filtros.data_ate.isoformat())
        if filtros.favorito is not None:
            exigir("favorito = ?", int(filtros.favorito))
        if filtros.visto is not None:
            exigir("visto = ?", int(filtros.visto))
        if filtros.criado_desde:
            exigir("criado_em >= ?", filtros.criado_desde)

        onde = f" WHERE {' AND '.join(condicoes)}" if condicoes else ""
        consulta = f"SELECT * FROM editais{onde} ORDER BY criado_em DESC, id DESC"
        extras: list[int] = []
        if por_pagina is not None:
            consulta += " LIMIT ? OFFSET ?"
            extras = [por_pagina, (pagina - 1) * por_pagina]

        with self.conexao() as con:
            total = con.execute(f"SELECT COUNT(*) FROM editais{onde}", parametros).fetchone()[0]
            linhas = con.execute(consulta, [*parametros, *extras]).fetchall()
            cargos = self._cargos(con, [x["id"] for x in linhas])
            ultima = self._id_ultima_execucao(con)
        return [self._montar(x, cargos[x["id"]], ultima, hoje) for x in linhas], total

    def obter(self, edital_id: int, hoje: date) -> dict | None:
        with self.conexao() as con:
            linha = con.execute("SELECT * FROM editais WHERE id = ?", (edital_id,)).fetchone()
            if linha is None:
                return None
            cargos = self._cargos(con, [edital_id])[edital_id]
            return self._montar(linha, cargos, self._id_ultima_execucao(con), hoje)

    def marcar(self, edital_id: int, campo: str, valor: bool) -> bool:
        if campo not in ("favorito", "visto"):
            raise ValueError(f"marcação inválida: {campo}")
        with self.conexao() as con:
            cur = con.execute(
                f"UPDATE editais SET {campo} = ? WHERE id = ?", (int(valor), edital_id)
            )
            return cur.rowcount > 0

    def orgaos(self) -> list[str]:
        with self.conexao() as con:
            linhas = con.execute(
                "SELECT MIN(orgao) AS orgao FROM editais GROUP BY orgao_norm ORDER BY orgao_norm"
            ).fetchall()
        return [x["orgao"] for x in linhas]

    # ---------- notificações ----------

    def registrar_dispositivo(self, token: str, ambiente: str) -> None:
        with self.conexao() as con:
            con.execute(
                "INSERT OR REPLACE INTO dispositivos VALUES (?, ?, ?)",
                (token.lower(), ambiente, formatar_instante(agora_utc())),
            )

    def remover_dispositivo(self, token: str) -> None:
        with self.conexao() as con:
            con.execute("DELETE FROM dispositivos WHERE token_apns = ?", (token.lower(),))

    def dispositivos(self) -> list[tuple[str, str]]:
        with self.conexao() as con:
            linhas = con.execute("SELECT token_apns, ambiente FROM dispositivos").fetchall()
        return [(x["token_apns"], x["ambiente"]) for x in linhas]

    def pendentes_de_notificacao(self, canal: str, hoje: date, dias: int = 7) -> list[dict]:
        """Editais recentes ainda não avisados neste canal."""
        corte = formatar_instante(agora_utc() - timedelta(days=dias))
        with self.conexao() as con:
            linhas = con.execute(
                "SELECT * FROM editais e WHERE e.criado_em >= ? AND NOT EXISTS "
                "(SELECT 1 FROM notificacoes n WHERE n.edital_id = e.id AND n.canal = ?) "
                "ORDER BY e.id",
                (corte, canal),
            ).fetchall()
            cargos = self._cargos(con, [x["id"] for x in linhas])
            ultima = self._id_ultima_execucao(con)
        return [self._montar(x, cargos[x["id"]], ultima, hoje) for x in linhas]

    def marcar_notificados(self, canal: str, ids: list[int]) -> None:
        agora = formatar_instante(agora_utc())
        with self.conexao() as con:
            con.executemany(
                "INSERT OR IGNORE INTO notificacoes VALUES (?, ?, ?)",
                [(i, canal, agora) for i in ids],
            )
