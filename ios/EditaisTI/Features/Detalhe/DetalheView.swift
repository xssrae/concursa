import SafariServices
import SwiftUI

/// Lê o edital do modelo a cada atualização, para favorito e lido não ficarem velhos.
struct DestinoDoDetalhe: View {
    let id: Int
    let modelo: ListaViewModel

    var body: some View {
        if let edital = modelo.edital(id) {
            DetalheView(edital: edital, modelo: modelo)
                .id(id)
        } else {
            ContentUnavailableView("Selecione um edital", systemImage: "doc.text.magnifyingglass")
        }
    }
}

struct DetalheView: View {
    let edital: Edital
    let modelo: ListaViewModel
    @State private var mostrandoEdital = false

    init(edital: Edital, modelo: ListaViewModel) {
        self.edital = edital
        self.modelo = modelo
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                cabecalho
                numeros
                cargos
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 300), spacing: 12, alignment: .top)],
                    spacing: 12
                ) {
                    inscricoes
                    origem
                }
                rodape
            }
            .frame(maxWidth: 770)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(Tema.tinta)
        .background { Tema.fundo.ignoresSafeArea() }
        .navigationTitle("Detalhe")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    Task { await modelo.alternarFavorito(edital.id) }
                } label: {
                    Label(
                        edital.favorito ? "Remover dos favoritos" : "Favoritar",
                        systemImage: edital.favorito ? "star.fill" : "star")
                }
                .keyboardShortcut("d", modifiers: .command)

                Button {
                    Task { await modelo.definirVisto(edital.id, !edital.visto) }
                } label: {
                    Label(
                        edital.visto ? "Marcar como não lido" : "Marcar como lido",
                        systemImage: edital.visto ? "envelope.badge" : "envelope.open")
                }
            }
        }
        .fullScreenCover(isPresented: $mostrandoEdital) {
            if let url = edital.url {
                NavegadorInterno(url: url).ignoresSafeArea()
            }
        }
        .onAppear {
            // Tarefa solta: não é cancelada se a pessoa sair logo do detalhe.
            Task { await modelo.definirVisto(edital.id, true) }
        }
    }

    // MARK: - Blocos

    private var cabecalho: some View {
        let area = AreaDoCargo(edital: edital)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                SeloDeStatus(status: edital.status)
                if let faltam = diasRestantes {
                    Text(Formato.faltam(faltam))
                        .font(.caption.weight(.semibold))
                }
            }
            Text(edital.orgao)
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("detalhe-titulo")
            Text(edital.titulo)
                .font(.body)
        }
        .padding(28)
        .padding(.trailing, 96)
        .frame(maxWidth: .infinity, minHeight: 200, alignment: .topLeading)
        .background(alignment: .bottomTrailing) {
            IlustracaoDaArea(area: area, tamanho: 170)
                .offset(x: -16, y: 18)
        }
        .background(area.fundo)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private var numeros: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 12)], spacing: 12) {
            numero("Vagas", edital.vagasTotal.map { String($0) })
            numero("Salário", Formato.faixaSalarial(edital))
            numero("Inscrições até", edital.inscricaoFim?.formatado, destaque: true)
        }
    }

    private func numero(
        _ titulo: LocalizedStringKey, _ valor: String?, destaque: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(titulo)
                .font(.footnote)
            Text(valor ?? naoInformado)
                .font(.title2.weight(.heavy))
                .lineLimit(2)
                .minimumScaleFactor(0.6)
        }
        .foregroundStyle(destaque ? Tema.sobreAmarelo : Tema.tinta)
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
        .bloco(destaque ? Tema.amareloDestaque : Tema.superficie)
        .accessibilityElement(children: .combine)
    }

    private var cargos: some View {
        VStack(alignment: .leading, spacing: 14) {
            titulo("Cargos")
            ListaDeCargos(cargos: edital.cargos)
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bloco()
    }

    private var inscricoes: some View {
        VStack(alignment: .leading, spacing: 12) {
            titulo("Inscrições")
            linha("Início", edital.inscricaoInicio?.formatado)
            linha("Fim", edital.inscricaoFim?.formatado)
            if let andamento {
                ProgressView(value: Double(andamento.passados), total: Double(andamento.total))
                    .tint(AreaDoCargo.dados.traco)
                Text("Dias passados: \(andamento.passados) de \(andamento.total)")
                    .font(.footnote)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bloco(Tema.lilas)
    }

    private var origem: some View {
        VStack(alignment: .leading, spacing: 12) {
            titulo("Origem")
            linha("Número", edital.numero)
            linha("Fonte", edital.fonte)
            linha("Publicado em", edital.publicadoEm?.formatado)
            linha("Coletado em", Formato.instante(edital.coletadoEm))
            Text(edital.linkOficial)
                .font(.footnote)
                .textSelection(.enabled)
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bloco(Tema.pessego)
    }

    private var rodape: some View {
        VStack(spacing: 10) {
            Button {
                mostrandoEdital = true
            } label: {
                Label("Abrir edital oficial", systemImage: "safari")
            }
            .buttonStyle(BotaoAmarelo())
            .disabled(edital.url == nil)
            .accessibilityIdentifier("abrir-edital")

            Text("Confira sempre os dados no edital oficial.")
                .font(.footnote)
                .foregroundStyle(Tema.tintaSuave)
        }
        .frame(maxWidth: .infinity)
    }

    private func titulo(_ texto: LocalizedStringKey) -> some View {
        Text(texto)
            .font(.title3.bold())
            .accessibilityAddTraits(.isHeader)
    }

    private func linha(_ rotulo: LocalizedStringKey, _ valor: String?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(rotulo)
            Spacer(minLength: 12)
            Text(valor ?? naoInformado)
                .fontWeight(.semibold)
                .multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Contas de prazo

    /// Só para editais abertos com fim próximo; "faltam 900 dias" não ajuda ninguém.
    private var diasRestantes: Int? {
        guard edital.status == .aberto, let fim = edital.inscricaoFim else { return nil }
        let faltam = Dia.hojeNoBrasil().dias(ate: fim)
        return (0...60).contains(faltam) ? faltam : nil
    }

    private var andamento: (passados: Int, total: Int)? {
        guard let inicio = edital.inscricaoInicio, let fim = edital.inscricaoFim else { return nil }
        let total = inicio.dias(ate: fim)
        guard total > 0 else { return nil }
        let passados = inicio.dias(ate: Dia.hojeNoBrasil())
        return (min(max(passados, 0), total), total)
    }

    private var naoInformado: String { String(localized: "Não informado") }
}

struct NavegadorInterno: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ controlador: SFSafariViewController, context: Context) {}
}
