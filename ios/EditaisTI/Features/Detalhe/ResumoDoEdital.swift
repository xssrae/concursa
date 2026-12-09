import SwiftUI

/// Painel direito da tela ampla: situação da coleta e o edital escolhido.
struct ResumoDoEdital: View {
    let modelo: ListaViewModel
    let nome: String
    /// Falso quando o detalhe completo está por cima, para ⌘D não valer duas vezes.
    let atalhosAtivos: Bool
    let abrirDetalhe: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ColetaDoServidor(nome: nome, coleta: modelo.coleta)

            if let id = modelo.selecionadoID, let edital = modelo.edital(id) {
                conteudo(edital)
            } else {
                ContentUnavailableView("Selecione um edital", systemImage: "doc.text.magnifyingglass")
                    .frame(maxHeight: .infinity)
            }
        }
        .foregroundStyle(Tema.tinta)
        .padding(22)
        .frame(width: 320)
        .background { Tema.superficie.ignoresSafeArea() }
    }

    @ViewBuilder
    private func conteudo(_ edital: Edital) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(edital.orgao)
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text(edital.titulo)
                        .font(.footnote)
                        .foregroundStyle(Tema.tintaSuave)
                    SeloDeStatus(status: edital.status)
                }

                HStack(alignment: .top, spacing: 8) {
                    quadro("Inscrições até", edital.inscricaoFim?.formatado)
                    quadro("Vagas", edital.vagasTotal.map { String($0) })
                }

                Text("Cargos")
                    .font(.headline)
                ListaDeCargos(cargos: edital.cargos)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        HStack(spacing: 8) {
            acao(
                edital.favorito ? "Remover dos favoritos" : "Favoritar",
                icone: edital.favorito ? "star.fill" : "star"
            ) { Task { await modelo.alternarFavorito(edital.id) } }
            .keyboardShortcut(atalhosAtivos ? KeyboardShortcut("d", modifiers: .command) : nil)

            acao(
                edital.visto ? "Marcar como não lido" : "Marcar como lido",
                icone: edital.visto ? "envelope.badge" : "envelope.open"
            ) { Task { await modelo.definirVisto(edital.id, !edital.visto) } }
        }

        Button("Ver edital completo") { abrirDetalhe(edital.id) }
            .buttonStyle(BotaoAmarelo())
            .accessibilityIdentifier("ver-edital-completo")

        Text("Confira sempre os dados no edital oficial.")
            .font(.caption2)
            .foregroundStyle(Tema.tintaSuave)
            .frame(maxWidth: .infinity)
    }

    private func quadro(_ titulo: LocalizedStringKey, _ valor: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(titulo)
                .font(.caption2)
                .foregroundStyle(Tema.tintaSuave)
            Text(valor ?? String(localized: "Não informado"))
                .font(.subheadline.bold())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bloco(Tema.fundo, raio: 16)
    }

    private func acao(
        _ titulo: LocalizedStringKey, icone: String, executar: @escaping () -> Void
    ) -> some View {
        Button(action: executar) {
            Label(titulo, systemImage: icone)
                .labelStyle(.iconOnly)
                .frame(maxWidth: .infinity, minHeight: 44)
                .bloco(Tema.fundo, raio: 22)
        }
        .buttonStyle(.plain)
    }
}

/// Cargos numerados, como um sumário.
struct ListaDeCargos: View {
    let cargos: [Cargo]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if cargos.isEmpty {
                Text("Não informado")
                    .foregroundStyle(Tema.tintaSuave)
            }
            ForEach(Array(cargos.enumerated()), id: \.offset) { posicao, cargo in
                HStack(spacing: 14) {
                    Text(verbatim: String(format: "%02d", posicao + 1))
                        .font(.title.weight(.heavy))
                        .foregroundStyle(Tema.numeracao)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(cargo.nome)
                            .font(.subheadline.weight(.semibold))
                        Text(Formato.resumo(cargo))
                            .font(.footnote)
                            .foregroundStyle(Tema.tintaSuave)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct ColetaDoServidor: View {
    let nome: String
    let coleta: Saude?

    var body: some View {
        HStack(spacing: 12) {
            avatar
            VStack(alignment: .leading, spacing: 2) {
                titulo
                    .font(.subheadline.bold())
                if let execucao = coleta?.ultimaExecucao {
                    Text(verbatim: Formato.instante(execucao.terminadaEm))
                        .font(.caption)
                        .foregroundStyle(Tema.tintaSuave)
                    Text("\(execucao.fontes.filter(\.ok).count) de \(execucao.fontes.count) fontes ok")
                        .font(.caption)
                        .foregroundStyle(Tema.tintaSuave)
                }
                Capsule()
                    .fill(cor)
                    .frame(height: 4)
                    .padding(.top, 4)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var avatar: some View {
        Group {
            if let inicial = nome.first {
                Text(verbatim: String(inicial).uppercased())
                    .font(.title3.weight(.heavy))
            } else {
                Image(systemName: "person.fill")
            }
        }
        .foregroundStyle(Tema.sobreAmarelo)
        .frame(width: 48, height: 48)
        .background(Tema.laranja, in: Circle())
        .accessibilityHidden(true)
    }

    private var titulo: Text {
        switch coleta?.situacao() {
        case .emDia?: Text("Coleta em dia")
        case .atrasada?: Text("Coleta atrasada")
        case .comFalha?: Text("Coleta com falha")
        case .semColeta?: Text("Nenhuma coleta ainda")
        case nil: Text("Coleta sem informação")
        }
    }

    private var cor: Color {
        switch coleta?.situacao() {
        case .emDia?: Color(rgb: 0x8FA63A)
        case .atrasada?, .comFalha?: Tema.laranja
        case .semColeta?, nil: Tema.areia
        }
    }
}
