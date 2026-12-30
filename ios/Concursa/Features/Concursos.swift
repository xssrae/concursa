import SafariServices
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct FormularioDeConcurso: View {
    private static let sugestoes = [
        "SEDES/DF", "CONFEF", "Banco Central", "TCU", "TJDFT", "Câmara dos Deputados",
        "Senado Federal", "INSS", "Receita Federal",
    ]

    let concurso: Concurso?

    @Environment(\.modelContext) private var contexto
    @Environment(\.dismiss) private var fechar
    @Environment(\.ia) private var ia
    @State private var orgao = ""
    @State private var banca = Banca.fgv
    @State private var cargo = ""
    @State private var materias = ""
    @State private var temProva = false
    @State private var prova = Date.now
    @State private var temFim = false
    @State private var fim = Date.now
    @State private var link = ""
    @State private var emFoco = true
    @State private var escolhendoPDF = false
    @State private var lendo = false
    @State private var erro: String?
    @State private var confirmandoExclusao = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        escolhendoPDF = true
                    } label: {
                        Label(
                            lendo ? "Lendo o edital…" : "Preencher pelo PDF do edital",
                            systemImage: "doc.viewfinder")
                    }
                    .disabled(lendo)
                    if lendo { ProgressView() }
                    if let erro { Text(erro).foregroundStyle(Tema.vermelho) }
                } footer: {
                    Text("O PDF é enviado à Anthropic. Confira os campos antes de salvar.")
                }

                Section("Órgão e banca") {
                    TextField("Órgão público", text: $orgao)
                        .accessibilityIdentifier("campo-orgao")
                    Menu("Sugestões de órgão") {
                        ForEach(Self.sugestoes, id: \.self) { nome in
                            Button(nome) { orgao = nome }
                        }
                    }
                    Picker("Banca", selection: $banca) {
                        ForEach(Banca.allCases) { Text($0.nome).tag($0) }
                    }
                    TextField("Cargo", text: $cargo)
                }

                Section("Matérias, uma por linha") {
                    TextField("Português\nDireito Administrativo", text: $materias, axis: .vertical)
                        .lineLimit(3...10)
                }

                Section("Datas") {
                    Toggle("Data da prova", isOn: $temProva)
                    if temProva {
                        DatePicker("Prova", selection: $prova, displayedComponents: .date)
                    }
                    Toggle("Fim das inscrições", isOn: $temFim)
                    if temFim {
                        DatePicker("Último dia", selection: $fim, displayedComponents: .date)
                    }
                }

                Section {
                    TextField("Link do edital", text: $link)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if let url = URL(string: link), url.scheme == "https" {
                        Link("Abrir o edital", destination: url)
                    }
                    Toggle("Focar os estudos neste concurso", isOn: $emFoco)
                }

                if concurso != nil {
                    Button("Excluir concurso", role: .destructive) { confirmandoExclusao = true }
                }
            }
            .environment(\.locale, Locale(identifier: "pt_BR"))
            .navigationTitle(concurso == nil ? "Novo concurso" : "Editar concurso")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { fechar() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar", action: salvar)
                        .disabled(orgao.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("salvar-concurso")
                }
            }
            .fileImporter(isPresented: $escolhendoPDF, allowedContentTypes: [.pdf]) { escolha in
                Task { await importar(escolha) }
            }
            .confirmationDialog(
                "Excluir este concurso? O histórico de estudo é mantido.",
                isPresented: $confirmandoExclusao, titleVisibility: .visible
            ) {
                Button("Excluir", role: .destructive) {
                    if let concurso { contexto.delete(concurso) }
                    fechar()
                }
            }
            .onAppear(perform: preencher)
        }
    }

    private func preencher() {
        guard let concurso, orgao.isEmpty else { return }
        orgao = concurso.orgao
        banca = concurso.banca
        cargo = concurso.cargo
        materias = concurso.materias.joined(separator: "\n")
        temProva = concurso.dataDaProva != nil
        prova = concurso.dataDaProva ?? .now
        temFim = concurso.fimDasInscricoes != nil
        fim = concurso.fimDasInscricoes ?? .now
        link = concurso.link
        emFoco = concurso.emFoco
    }

    private func importar(_ escolha: Result<URL, Error>) async {
        erro = nil
        lendo = true
        defer { lendo = false }
        do {
            let url = try escolha.get()
            let liberado = url.startAccessingSecurityScopedResource()
            defer { if liberado { url.stopAccessingSecurityScopedResource() } }
            let dados = try await ia.lerEdital(pdf: Data(contentsOf: url))
            if !dados.orgao.isEmpty { orgao = dados.orgao }
            if !dados.banca.isEmpty { banca = dados.bancaReconhecida }
            if !dados.cargo.isEmpty { cargo = dados.cargo }
            if !dados.materias.isEmpty { materias = dados.materias.joined(separator: "\n") }
            if let dia = Dia(iso: dados.data_prova) {
                temProva = true
                prova = dia.data()
            }
            if let dia = Dia(iso: dados.fim_inscricao) {
                temFim = true
                fim = dia.data()
            }
        } catch {
            erro = error.localizedDescription
        }
    }

    private func salvar() {
        let alvo = concurso ?? Concurso(orgao: "", banca: banca)
        alvo.orgao = orgao.trimmingCharacters(in: .whitespacesAndNewlines)
        alvo.banca = banca
        alvo.cargo = cargo.trimmingCharacters(in: .whitespacesAndNewlines)
        alvo.materias = materias.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        alvo.dataDaProva = temProva ? prova : nil
        alvo.fimDasInscricoes = temFim ? fim : nil
        alvo.link = link.trimmingCharacters(in: .whitespacesAndNewlines)
        alvo.emFoco = emFoco
        if concurso == nil { contexto.insert(alvo) }
        fechar()
    }
}

// MARK: - Busca

/// Sites consultados dentro do app. Nada é copiado deles automaticamente.
enum SiteDeConcursos: String, CaseIterable, Identifiable {
    case pci = "PCI Concursos"
    case quadrix = "Quadrix"
    case fgv = "FGV Conhecimento"
    case cebraspe = "Cebraspe"

    var id: String { rawValue }

    private var pagina: (dominio: String, endereco: String) {
        switch self {
        case .pci: ("pciconcursos.com.br", "https://www.pciconcursos.com.br/")
        case .quadrix: ("quadrix.org.br", "https://quadrix.org.br/")
        case .fgv: ("conhecimento.fgv.br", "https://conhecimento.fgv.br/concursos")
        case .cebraspe: ("cebraspe.org.br", "https://www.cebraspe.org.br/concursos/")
        }
    }

    /// Sem termo, abre a listagem do site; com termo, pesquisa dentro dele.
    func url(termo: String) -> URL {
        let limpo = termo.trimmingCharacters(in: .whitespacesAndNewlines)
        var busca = URLComponents(string: "https://duckduckgo.com/")!
        busca.queryItems = [URLQueryItem(name: "q", value: "site:\(pagina.dominio) \(limpo)")]
        return limpo.isEmpty ? URL(string: pagina.endereco)! : busca.url!
    }
}

private struct Endereco: Identifiable {
    let url: URL
    var id: URL { url }
}

struct BuscaDeConcursosView: View {
    @Environment(\.dismiss) private var fechar
    @State private var termo = ""
    @State private var aberto: Endereco?
    @State private var adicionando = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                TextField("Órgão ou concurso (ex.: SEDES DF)", text: $termo)
                    .submitLabel(.search)
                    .cartao(Tema.cinza, contorno: false)
                ForEach(SiteDeConcursos.allCases) { site in
                    Button {
                        aberto = Endereco(url: site.url(termo: termo))
                    } label: {
                        HStack {
                            Label(site.rawValue, systemImage: "safari")
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(Tema.tintaSuave)
                        }
                        .cartao()
                    }
                    .buttonStyle(.plain)
                }
                Text("Achou o concurso? Baixe o edital e cadastre aqui.")
                    .font(.subheadline)
                    .foregroundStyle(Tema.tintaSuave)
                Button("Cadastrar concurso") { adicionando = true }.buttonStyle(BotaoRoxo())
            }
            .pagina()
            .navigationTitle("Buscar concursos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fechar") { fechar() } }
            }
            .sheet(item: $aberto) { Navegador(url: $0.url).ignoresSafeArea() }
            .sheet(isPresented: $adicionando) { FormularioDeConcurso(concurso: nil) }
        }
    }
}

private struct Navegador: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
