import SwiftUI

/// Tela inicial: saudação, semana de prazos, destaque e cartões dos editais.
struct ListaView: View {
    let modelo: ListaViewModel
    let nome: String
    let amplo: Bool
    let pedidosDeBusca: Int
    let atualizar: () async -> Void
    let abrirAjustes: () -> Void
    let abrirEdital: (Int) -> Void

    @State private var focoDoDestaque = CartaoDestaque.Foco.novos
    @State private var mostrandoFiltros = false
    @State private var mostrandoBusca = false
    @FocusState private var buscaEmFoco: Bool

    init(
        modelo: ListaViewModel,
        nome: String,
        amplo: Bool,
        pedidosDeBusca: Int,
        atualizar: @escaping () async -> Void,
        abrirAjustes: @escaping () -> Void,
        abrirEdital: @escaping (Int) -> Void
    ) {
        self.modelo = modelo
        self.nome = nome
        self.amplo = amplo
        self.pedidosDeBusca = pedidosDeBusca
        self.atualizar = atualizar
        self.abrirAjustes = abrirAjustes
        self.abrirEdital = abrirEdital
    }

    var body: some View {
        let hoje = Dia.hojeNoBrasil()
        let prazos = modelo.prazos(desde: hoje)

        VStack(spacing: 0) {
            cabecalho(hoje: hoje)
                .padding(.horizontal, margem)
                .padding(.vertical, 16)

            if let erro = modelo.erro {
                FaixaDeErro(
                    erro: erro,
                    mostrandoCache: modelo.semConexao,
                    tentarDeNovo: { Task { await atualizar() } },
                    abrirAjustes: abrirAjustes,
                    fechar: { modelo.erro = nil })
                .padding(.horizontal, margem)
                .padding(.bottom, 12)
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    FaixaDaSemana(
                        hoje: hoje,
                        diasComPrazo: Set(prazos.compactMap(\.inscricaoFim)),
                        diaEscolhido: modelo.filtros.diaDePrazo
                    ) { modelo.filtros.alternarPrazo(em: $0) }

                    CartaoDestaque(
                        foco: $focoDoDestaque,
                        novos: modelo.novos.count,
                        prazos: prazos,
                        alto: !amplo,
                        verNaoLidos: verNaoLidos,
                        verPrazo: verPrazo)

                    if !amplo && !prazos.isEmpty {
                        PrazosDaSemana(editais: prazos, hoje: hoje, abrir: abrirEdital)
                    }

                    tituloDaLista
                    cartoes

                    if modelo.temMais {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .id(modelo.editais.count)  // nova tarefa a cada página
                            .task { await modelo.carregarMais() }
                    }
                }
                .padding(.horizontal, margem)
                .padding(.bottom, 24)
            }
            .refreshable { await atualizar() }
            .scrollDismissesKeyboard(.immediately)
        }
        .foregroundStyle(Tema.tinta)
        .onChange(of: pedidosDeBusca) {
            mostrandoBusca = true
            buscaEmFoco = true
        }
    }

    private var margem: CGFloat { amplo ? 28 : 24 }

    // MARK: - Cabeçalho

    private func cabecalho(hoje: Dia) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    saudacao
                        .font(.largeTitle.bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .accessibilityAddTraits(.isHeader)
                    Text(Formato.diaPorExtenso(hoje))
                        .font(.subheadline)
                        .foregroundStyle(Tema.tintaSuave)
                }
                Spacer(minLength: 0)
                if amplo {
                    campoDeBusca.frame(width: 280)
                }
                botaoDeAtualizar
            }
            if !amplo && (mostrandoBusca || !modelo.filtros.texto.isEmpty) {
                campoDeBusca
                    .onAppear {
                        if mostrandoBusca { buscaEmFoco = true }
                    }
            }
        }
    }

    private var saudacao: Text {
        nome.isEmpty ? Text("Olá!") : Text("Olá, \(nome)")
    }

    private var campoDeBusca: some View {
        @Bindable var modelo = modelo

        return HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Tema.tintaSuave)
                .accessibilityHidden(true)
            TextField("Órgão, cargo ou número", text: $modelo.filtros.texto)
                .focused($buscaEmFoco)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .accessibilityIdentifier("campo-de-busca")
            if !modelo.filtros.texto.isEmpty {
                Button {
                    modelo.filtros.texto = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Tema.tintaSuave)
                }
                .accessibilityLabel("Limpar busca")
            }
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 48)
        .background(Tema.superficie, in: Capsule())
    }

    private var botaoDeAtualizar: some View {
        Button {
            Task { await atualizar() }
        } label: {
            Group {
                if modelo.carregando {
                    ProgressView()
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.body.weight(.semibold))
                }
            }
            .frame(width: 48, height: 48)
            .background(Tema.superficie, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Atualizar")
    }

    // MARK: - Lista

    private var tituloDaLista: some View {
        @Bindable var modelo = modelo

        return HStack(spacing: 12) {
            Group {
                if let dia = modelo.filtros.diaDePrazo {
                    Text("Terminam em \(dia.formatado)")
                } else {
                    Text(modelo.filtros.secao.nome)
                }
            }
            .font(.title3.bold())
            .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 0)

            if modelo.filtros != FiltrosEditais() {
                Button("Limpar") { modelo.filtros = FiltrosEditais() }
                    .font(.subheadline.weight(.semibold))
                    .underline()
                    .frame(minHeight: 44)
            }

            Button {
                mostrandoFiltros = true
            } label: {
                Label("Filtros", systemImage: "line.3.horizontal.decrease")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 18)
                    .frame(minHeight: 44)
                    .background(Tema.superficie, in: Capsule())
            }
            .accessibilityIdentifier("abrir-filtros")
            .popover(isPresented: $mostrandoFiltros) {
                FiltrosView(filtros: $modelo.filtros, orgaos: modelo.orgaos)
            }
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }

    @ViewBuilder
    private var cartoes: some View {
        if modelo.editais.isEmpty {
            Group {
                if modelo.carregando {
                    ProgressView("Carregando editais…")
                } else {
                    ContentUnavailableView(
                        "Nenhum edital",
                        systemImage: "tray",
                        description: Text("Ajuste os filtros ou atualize a lista."))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 200)
            .bloco()
        } else {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: amplo ? 210 : 300), spacing: 12)],
                spacing: 12
            ) {
                ForEach(modelo.editais) { edital in
                    EditalCard(
                        edital: edital,
                        selecionado: amplo && modelo.selecionadoID == edital.id,
                        abrir: { abrirEdital(edital.id) },
                        alternarFavorito: { Task { await modelo.alternarFavorito(edital.id) } })
                    .contextMenu { acoes(edital) }
                }
            }
        }
    }

    @ViewBuilder
    private func acoes(_ edital: Edital) -> some View {
        Button {
            Task { await modelo.alternarFavorito(edital.id) }
        } label: {
            Label(
                edital.favorito ? "Remover dos favoritos" : "Favoritar",
                systemImage: edital.favorito ? "star.slash" : "star")
        }
        Button {
            Task { await modelo.definirVisto(edital.id, !edital.visto) }
        } label: {
            Label(
                edital.visto ? "Marcar como não lido" : "Marcar como lido",
                systemImage: edital.visto ? "envelope.badge" : "envelope.open")
        }
    }

    // MARK: - Destaque

    private func verNaoLidos() {
        var filtros = FiltrosEditais()
        filtros.secao = .naoLidos
        modelo.filtros = filtros
    }

    private func verPrazo(_ edital: Edital) {
        if amplo, let fim = edital.inscricaoFim {
            var filtros = FiltrosEditais()
            filtros.alternarPrazo(em: fim)
            modelo.filtros = filtros
        }
        abrirEdital(edital.id)
    }
}

struct FaixaDeErro: View {
    let erro: APIError
    let mostrandoCache: Bool
    let tentarDeNovo: () -> Void
    let abrirAjustes: () -> Void
    let fechar: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(erro.mensagem, systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
            if mostrandoCache {
                Text("Mostrando a última lista salva neste iPad.")
                    .font(.footnote)
            }
            HStack {
                if erro == .naoConfigurado || erro == .tokenInvalido || erro == .enderecoInseguro {
                    Button("Configurações", action: abrirAjustes)
                } else {
                    Button("Tentar de novo", action: tentarDeNovo)
                }
                Spacer()
                Button("Fechar", action: fechar)
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .bloco(Tema.pessego)
        .accessibilityIdentifier("faixa-de-erro")
    }
}
