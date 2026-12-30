import SwiftData
import SwiftUI

private enum FiltroDeConcurso: String, CaseIterable, Identifiable {
    case foco = "Em foco"
    case todos = "Todos"
    case encerrados = "Provas passadas"
    var id: String { rawValue }

    func aceita(_ concurso: Concurso) -> Bool {
        let passou = concurso.dataDaProva.map { Dia(data: $0) < Dia(data: .now) } ?? false
        return switch self {
        case .foco: concurso.emFoco && !passou
        case .todos: true
        case .encerrados: passou
        }
    }
}

struct InicioView: View {
    let irPara: (Aba) -> Void

    @Environment(Ajustes.self) private var ajustes
    @Query(sort: \Concurso.criadoEm) private var concursos: [Concurso]
    @Query private var sessoes: [SessaoDeEstudo]
    @Query private var respostas: [RespostaDeQuestao]
    @State private var filtro = FiltroDeConcurso.foco
    @State private var editando: Concurso?
    @State private var adicionando = false
    @State private var buscando = false
    @State private var mostrandoAjustes = false

    var body: some View {
        VStack(spacing: 18) {
            cabecalho
            destaqueDaIA
            progressoDaSemana
            HStack {
                TituloDeSecao("Meus concursos")
                BotaoRedondo(icone: "magnifyingglass", rotulo: "Buscar concursos") {
                    buscando = true
                }
                BotaoRedondo(icone: "plus", rotulo: "Adicionar concurso") { adicionando = true }
                    .accessibilityIdentifier("adicionar-concurso")
            }
            Fileira {
                ForEach(FiltroDeConcurso.allCases) { opcao in
                    Pilula(texto: opcao.rawValue, selecionada: filtro == opcao) { filtro = opcao }
                }
            }
            lista
        }
        .pagina()
        .sheet(isPresented: $adicionando) { FormularioDeConcurso(concurso: nil) }
        .sheet(item: $editando) { FormularioDeConcurso(concurso: $0) }
        .sheet(isPresented: $buscando) { BuscaDeConcursosView() }
        .sheet(isPresented: $mostrandoAjustes) { AjustesView() }
    }

    private var cabecalho: some View {
        HStack(spacing: 12) {
            Text(ajustes.nome.first.map { String($0).uppercased() } ?? "★")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .background(Tema.degrade, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(ajustes.nome.isEmpty ? "Olá!" : "Olá, \(ajustes.nome)")
                    .font(.title3.weight(.semibold))
                Text("Vamos estudar hoje?").foregroundStyle(Tema.tintaSuave)
            }
            Spacer()
            BotaoRedondo(icone: "gearshape", rotulo: "Ajustes") { mostrandoAjustes = true }
        }
    }

    private var destaqueDaIA: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Assistente de estudos", systemImage: "sparkles")
                .font(.title2.weight(.semibold))
            Text("Resumos, questões no estilo da sua banca e tira-dúvidas com IA.")
                .font(.subheadline)
                .padding(.trailing, 48)
            Button("Acessar agora") { irPara(.estudar) }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 22)
                .frame(minHeight: 46)
                .background(Tema.lilasForte, in: Capsule())
                .buttonStyle(.plain)
                .accessibilityIdentifier("acessar-ia")
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            LinearGradient(
                colors: [Tema.lilas, Tema.lilasForte, Tema.adaptavel(0xB793F7, 0x5A3D9E)],
                startPoint: .bottomLeading, endPoint: .topTrailing)
        }
        .overlay(alignment: .topTrailing) {
            Image(systemName: "sparkles")
                .font(.system(size: 54))
                .foregroundStyle(.white.opacity(0.85))
                .padding(16)
                .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var progressoDaSemana: some View {
        let estatisticas = Estatisticas(sessoes)
        let calendario = Calendar.deEstudo
        let dias = Semana.dias(contendo: Dia(data: .now))
        let estudados = dias.map {
            estatisticas.minutos(.dia, contendo: $0.data(calendario: calendario)) > 0
        }
        return Button {
            irPara(.progresso)
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Sua semana").font(.headline)
                    Spacer()
                    Label(
                        Formato.contar(estatisticas.sequencia(ate: .now), "dia", "dias")
                            + " seguidos", systemImage: "flame.fill"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Tema.roxo)
                }
                HStack(spacing: 6) {
                    ForEach(Array(estudados.enumerated()), id: \.offset) { _, estudou in
                        Capsule().fill(estudou ? Tema.roxo : Tema.lilasForte).frame(height: 8)
                    }
                }
                HStack {
                    Text("\(estudados.filter { $0 }.count)/7 dias estudados")
                    Spacer()
                    Text(Estatisticas.duracao(estatisticas.minutos(.semana, contendo: .now)))
                }
                .font(.subheadline.weight(.semibold))
            }
            .cartao(Tema.lilas, contorno: false)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var lista: some View {
        let visiveis = concursos.filter(filtro.aceita)
        if visiveis.isEmpty {
            ContentUnavailableView(
                "Nenhum concurso aqui", systemImage: "graduationcap",
                description: Text("Toque em + para escolher o órgão e a banca."))
        }
        ForEach(visiveis) { concurso in
            CartaoDeConcurso(
                concurso: concurso,
                respostas: respostas.filter { $0.concursoID == concurso.id },
                estudar: { irPara(.estudar) },
                editar: { editando = concurso })
        }
    }
}

private struct CartaoDeConcurso: View {
    let concurso: Concurso
    let respostas: [RespostaDeQuestao]
    let estudar: () -> Void
    let editar: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Selo(texto: concurso.banca.nome)
                Spacer()
                Button(action: editar) {
                    Image(systemName: "ellipsis").frame(width: 44, height: 28)
                }
                .foregroundStyle(Tema.tintaSuave)
                .accessibilityLabel("Editar \(concurso.orgao)")
            }
            Text(concurso.orgao).font(.title2.weight(.semibold))
            if !concurso.cargo.isEmpty {
                Text(concurso.cargo).foregroundStyle(Tema.tintaSuave)
            }
            HStack {
                if let prova = concurso.dataDaProva {
                    Selo(texto: "Prova: \(Formato.faltam(prova).lowercased())", cor: Tema.vermelho)
                    Text(Formato.data(prova)).font(.caption).foregroundStyle(Tema.tintaSuave)
                } else {
                    Selo(texto: "Data da prova não informada", cor: Tema.tintaSuave)
                }
            }
            HStack {
                Text(aproveitamento).font(.subheadline).foregroundStyle(Tema.tintaSuave)
                Spacer()
                Button(action: estudar) {
                    Image(systemName: "play.fill")
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(Tema.degrade, in: Circle())
                }
                .accessibilityLabel("Estudar para \(concurso.orgao)")
            }
        }
        .buttonStyle(.plain)
        .cartao(concurso.emFoco ? Tema.lilas : Tema.cinza, contorno: false)
    }

    private var aproveitamento: String {
        guard !respostas.isEmpty else { return "Nenhuma questão respondida" }
        let acertos = respostas.filter(\.acertou).count
        return "\(acertos * 100 / respostas.count)% de acerto em "
            + Formato.contar(respostas.count, "questão", "questões")
    }
}

extension Estatisticas {
    init(_ sessoes: [SessaoDeEstudo]) {
        self.init(registros: sessoes.map { Registro(inicio: $0.inicio, minutos: $0.minutos) })
    }
}
