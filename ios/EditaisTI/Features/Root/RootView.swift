import SwiftUI

struct RootView: View {
    /// A partir desta largura cabem o menu lateral, a lista e o painel do edital.
    private static let larguraAmpla: CGFloat = 1060

    private let ambiente: AmbienteDoApp
    @State private var modelo: ListaViewModel
    @State private var caminho: [Int] = []
    @State private var mostrandoAjustes = false
    @State private var pedidosDeBusca = 0
    @Environment(\.scenePhase) private var fase

    init(ambiente: AmbienteDoApp) {
        self.ambiente = ambiente
        // Cada janela (Stage Manager) tem sua própria lista, filtros e seleção.
        _modelo = State(initialValue: ListaViewModel(api: ambiente.api, cache: ambiente.cache))
    }

    var body: some View {
        @Bindable var modelo = modelo

        NavigationStack(path: $caminho) {
            GeometryReader { geometria in
                let amplo = geometria.size.width >= Self.larguraAmpla
                Group {
                    if amplo {
                        HStack(spacing: 0) {
                            TrilhoLateral(secao: $modelo.filtros.secao) {
                                mostrandoAjustes = true
                            }
                            lista(amplo: true)
                            ResumoDoEdital(
                                modelo: modelo,
                                nome: ambiente.ajustes.nome,
                                atalhosAtivos: caminho.isEmpty
                            ) { caminho = [$0] }
                        }
                    } else {
                        VStack(spacing: 0) {
                            lista(amplo: false)
                            BarraInferior(
                                secao: $modelo.filtros.secao,
                                buscar: { pedidosDeBusca += 1 },
                                abrirAjustes: { mostrandoAjustes = true })
                        }
                    }
                }
                .frame(width: geometria.size.width, height: geometria.size.height)
            }
            .background { Tema.fundo.ignoresSafeArea() }
            .background { atalhosDeTeclado }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Int.self) { id in
                DestinoDoDetalhe(id: id, modelo: modelo)
                    .toolbar(.visible, for: .navigationBar)
            }
        }
        .fullScreenCover(isPresented: $mostrandoAjustes) {
            ConfiguracoesView(
                modelo: ConfiguracoesViewModel(
                    ajustes: ambiente.ajustes,
                    aoTrocarDeServidor: { try? ambiente.cache.limpar() }),
                aoSalvar: aoSalvarAjustes)
        }
        // Carrega ao abrir e a cada mudança de filtro, com uma pausa para a digitação.
        .task(id: modelo.filtros) {
            do {
                try await Task.sleep(for: .milliseconds(250))
            } catch {
                return
            }
            await modelo.carregar()
        }
        .task { await modelo.carregarResumo() }
        .task {
            guard !ambiente.emTesteDeInterface else { return }
            if ambiente.ajustes.configuracao == nil {
                mostrandoAjustes = true
            } else {
                await Notificacoes.solicitar()
            }
        }
        .onChange(of: fase) { _, nova in
            if nova == .active {
                Task { await atualizar() }
            }
        }
        .onChange(of: ambiente.roteador.avisosRecebidos) {
            Task { await atualizar() }
        }
        .onChange(of: ambiente.roteador.tokenDoDispositivo) {
            Task { await ambiente.registrarDispositivo() }
        }
        .onChange(of: ambiente.roteador.editalPendente, initial: true) { _, pendente in
            guard let id = pendente else { return }
            ambiente.roteador.editalPendente = nil
            Task {
                await modelo.abrir(id)
                if modelo.selecionadoID == id { caminho = [id] }
            }
        }
    }

    private func lista(amplo: Bool) -> some View {
        ListaView(
            modelo: modelo,
            nome: ambiente.ajustes.nome,
            amplo: amplo,
            pedidosDeBusca: pedidosDeBusca,
            atualizar: atualizar,
            abrirAjustes: { mostrandoAjustes = true },
            abrirEdital: { id in
                modelo.selecionadoID = id
                Task { await modelo.definirVisto(id, true) }
                // Na tela ampla o painel lateral já mostra o edital.
                if !amplo { caminho.append(id) }
            })
    }

    /// Botões invisíveis que mantêm ⌘F, ⌘R e ⌘, em qualquer largura.
    private var atalhosDeTeclado: some View {
        Group {
            Button("Buscar") { pedidosDeBusca += 1 }
                .keyboardShortcut("f", modifiers: .command)
            Button("Atualizar") { Task { await atualizar() } }
                .keyboardShortcut("r", modifiers: .command)
            Button("Configurações") { mostrandoAjustes = true }
                .keyboardShortcut(",", modifiers: .command)
        }
        .opacity(0)
        .accessibilityHidden(true)
    }

    private func atualizar() async {
        await modelo.carregar()
        await modelo.carregarResumo()
    }

    private func aoSalvarAjustes() {
        Task {
            await atualizar()
            await Notificacoes.solicitar()
            await ambiente.registrarDispositivo()
        }
    }
}
