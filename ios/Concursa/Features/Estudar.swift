import SwiftData
import SwiftUI

private enum Ferramenta: String, Identifiable {
    case resumo, questoes, tutor
    var id: String { rawValue }
}

struct EstudarView: View {
    @Query(sort: \Concurso.criadoEm) private var concursos: [Concurso]
    @Query(sort: \Material.criadoEm, order: .reverse) private var materiais: [Material]
    @Environment(\.modelContext) private var banco
    @State private var escolhido: UUID?
    @State private var tema = ""
    @State private var quantidade = 5
    @State private var formato: FormatoDeQuestao?
    @State private var aberta: Ferramenta?
    @State private var lendo: Material?

    private var concurso: Concurso? {
        concursos.first { $0.id == escolhido } ?? concursos.first { $0.emFoco }
    }

    private var formatoAtual: FormatoDeQuestao {
        formato ?? concurso?.banca.formatoPadrao ?? .multiplaEscolha
    }

    private var temaLimpo: String { tema.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Estudar com IA").font(.largeTitle.weight(.semibold))

            if !concursos.isEmpty {
                Fileira {
                    ForEach(concursos.filter(\.emFoco)) { item in
                        Pilula(texto: item.nome, selecionada: item.id == concurso?.id) {
                            escolhido = item.id
                            formato = nil
                        }
                    }
                }
            }
            if let concurso {
                Text(concurso.banca.perfil).font(.subheadline).foregroundStyle(Tema.tintaSuave)
            }

            TextField("Sobre o que vamos estudar?", text: $tema, axis: .vertical)
                .cartao(Tema.cinza, contorno: false)
                .accessibilityIdentifier("campo-tema")
            if let materias = concurso?.materias, !materias.isEmpty {
                Fileira {
                    ForEach(materias, id: \.self) { materia in
                        Pilula(texto: materia, selecionada: tema == materia) { tema = materia }
                    }
                }
            }

            acao(
                "Gerar resumo", "Conceitos, pegadinhas e revisão", "doc.text", .resumo,
                precisaDeTema: true)

            VStack(alignment: .leading, spacing: 12) {
                Picker(
                    "Formato",
                    selection: Binding(get: { formatoAtual }, set: { formato = $0 })
                ) {
                    ForEach(FormatoDeQuestao.allCases) { Text($0.nome).tag($0) }
                }
                .pickerStyle(.segmented)
                Stepper(
                    Formato.contar(quantidade, "questão", "questões"), value: $quantidade,
                    in: 1...15)
                Button("Praticar questões") { aberta = .questoes }
                    .buttonStyle(BotaoRoxo())
                    .disabled(temaLimpo.isEmpty)
                    .accessibilityIdentifier("gerar-questoes")
            }
            .cartao()

            acao(
                "Tirar dúvidas", "Converse com um professor especialista na banca",
                "bubble.left.and.text.bubble.right", .tutor, precisaDeTema: false)

            if !materiais.isEmpty {
                TituloDeSecao("Resumos salvos")
                ForEach(materiais) { material in
                    Button {
                        lendo = material
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(material.titulo).font(.headline)
                            Text(Formato.data(material.criadoEm))
                                .font(.caption).foregroundStyle(Tema.tintaSuave)
                        }
                        .cartao()
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Excluir", systemImage: "trash", role: .destructive) {
                            banco.delete(material)
                        }
                    }
                }
            }
        }
        .pagina()
        .sheet(item: $aberta) { ferramenta in
            let contexto = Contexto(concurso)
            switch ferramenta {
            case .resumo:
                ResumoView(tema: temaLimpo, contexto: contexto, concursoID: concurso?.id)
            case .questoes:
                QuestoesView(
                    tema: temaLimpo, quantidade: quantidade, formato: formatoAtual,
                    contexto: contexto, concursoID: concurso?.id)
            case .tutor:
                TutorView(contexto: contexto)
            }
        }
        .sheet(item: $lendo) { material in
            Folha(titulo: material.titulo) { TextoFormatado(texto: material.texto).pagina() }
        }
    }

    private func acao(
        _ titulo: String, _ descricao: String, _ icone: String, _ ferramenta: Ferramenta,
        precisaDeTema: Bool
    ) -> some View {
        Button {
            aberta = ferramenta
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icone)
                    .font(.title2)
                    .foregroundStyle(Tema.roxo)
                    .frame(width: 52, height: 52)
                    .background(Tema.lilas, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(titulo).font(.headline)
                    Text(descricao).font(.subheadline).foregroundStyle(Tema.tintaSuave)
                }
            }
            .cartao()
        }
        .buttonStyle(.plain)
        .disabled(precisaDeTema && temaLimpo.isEmpty)
        .opacity(precisaDeTema && temaLimpo.isEmpty ? 0.5 : 1)
        .accessibilityIdentifier("ferramenta-\(ferramenta.rawValue)")
    }
}

/// Janela modal com título e botão de fechar.
struct Folha<Conteudo: View>: View {
    let titulo: String
    @ViewBuilder let conteudo: Conteudo
    @Environment(\.dismiss) private var fechar

    var body: some View {
        NavigationStack {
            conteudo
                .navigationTitle(titulo)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Fechar") { fechar() } }
                }
        }
        .tint(Tema.roxo)
    }
}

private struct ResumoView: View {
    let tema: String
    let contexto: Contexto
    let concursoID: UUID?

    @Environment(\.ia) private var ia
    @Environment(\.modelContext) private var banco
    @State private var texto = ""
    @State private var erro: String?
    @State private var completo = false
    @State private var salvo = false
    @State private var tentativa = 0

    var body: some View {
        Folha(titulo: tema) {
            VStack(spacing: 16) {
                TextoFormatado(texto: texto)
                if let erro {
                    Text(erro).foregroundStyle(Tema.vermelho)
                    Button("Tentar de novo") { tentativa += 1 }.buttonStyle(BotaoRoxo())
                } else if !completo {
                    ProgressView(texto.isEmpty ? "Preparando o resumo…" : "Escrevendo…")
                } else {
                    Button(salvo ? "Resumo salvo" : "Salvar resumo") {
                        banco.insert(Material(titulo: tema, texto: texto, concursoID: concursoID))
                        salvo = true
                    }
                    .buttonStyle(BotaoRoxo())
                    .disabled(salvo)
                }
            }
            .pagina()
        }
        // Fechar a janela cancela a geração.
        .task(id: tentativa) {
            guard !completo else { return }
            texto = ""
            erro = nil
            do {
                for try await pedaco in ia.resumo(tema: tema, contexto: contexto) {
                    texto += pedaco
                }
                completo = !Task.isCancelled
            } catch {
                if !Task.isCancelled { erro = error.localizedDescription }
            }
        }
    }
}

private struct QuestoesView: View {
    let tema: String
    let quantidade: Int
    let formato: FormatoDeQuestao
    let contexto: Contexto
    let concursoID: UUID?

    @Environment(\.ia) private var ia
    @Environment(\.modelContext) private var banco
    @Environment(\.dismiss) private var fechar
    @State private var questoes: [Questao] = []
    @State private var posicao = 0
    @State private var resposta: Int?
    @State private var acertos = 0
    @State private var erro: String?
    @State private var tentativa = 0

    var body: some View {
        Folha(titulo: tema) {
            VStack(alignment: .leading, spacing: 14) {
                if let erro {
                    Text(erro).foregroundStyle(Tema.vermelho)
                    Button("Tentar de novo") { tentativa += 1 }.buttonStyle(BotaoRoxo())
                } else if questoes.isEmpty {
                    ProgressView("Criando as questões… pode levar um minuto.")
                        .frame(maxWidth: .infinity)
                } else if posicao < questoes.count {
                    questao(questoes[posicao])
                } else {
                    resultado
                }
            }
            .pagina()
        }
        .task(id: tentativa) {
            guard questoes.isEmpty else { return }
            erro = nil
            do {
                questoes = try await ia.questoes(
                    tema: tema, quantidade: quantidade, formato: formato, contexto: contexto)
            } catch {
                if !Task.isCancelled { erro = error.localizedDescription }
            }
        }
    }

    @ViewBuilder
    private func questao(_ atual: Questao) -> some View {
        Selo(texto: "\(posicao + 1) de \(questoes.count) · \(contexto.banca.nome)")
        Text(atual.enunciado)
        ForEach(Array(atual.alternativas.enumerated()), id: \.offset) { indice, alternativa in
            let certa = resposta != nil && indice == atual.correta
            let errada = resposta == indice && indice != atual.correta
            Button {
                responder(indice, a: atual)
            } label: {
                HStack(alignment: .top) {
                    Text(alternativa).multilineTextAlignment(.leading)
                    Spacer()
                    if certa { Image(systemName: "checkmark.circle.fill").foregroundStyle(Tema.verde) }
                    if errada { Image(systemName: "xmark.circle.fill").foregroundStyle(Tema.vermelho) }
                }
                .cartao(certa ? Tema.verde.opacity(0.12) : errada ? Tema.vermelho.opacity(0.12) : Tema.superficie)
            }
            .buttonStyle(.plain)
            .disabled(resposta != nil)
            .accessibilityValue(certa ? "Correta" : errada ? "Incorreta" : "")
            .accessibilityIdentifier("alternativa-\(indice)")
        }
        if resposta != nil {
            Text(atual.comentario)
                .cartao(Tema.lilas, contorno: false)
                .accessibilityIdentifier("comentario")
            Button(posicao + 1 == questoes.count ? "Ver resultado" : "Próxima") {
                posicao += 1
                resposta = nil
            }
            .buttonStyle(BotaoRoxo())
            .accessibilityIdentifier("proxima")
        }
        Text("Questão criada por IA para treino. Confira na fonte oficial.")
            .font(.caption).foregroundStyle(Tema.tintaSuave)
    }

    private var resultado: some View {
        VStack(spacing: 16) {
            Image(systemName: "trophy.fill").font(.system(size: 60)).foregroundStyle(Tema.roxo)
            Text("Você acertou \(acertos) de \(questoes.count)").font(.title2.weight(.semibold))
            Button("Concluir") { fechar() }.buttonStyle(BotaoRoxo())
        }
        .frame(maxWidth: .infinity)
    }

    private func responder(_ indice: Int, a questao: Questao) {
        resposta = indice
        let acertou = indice == questao.correta
        if acertou { acertos += 1 }
        banco.insert(RespostaDeQuestao(materia: tema, concursoID: concursoID, acertou: acertou))
    }
}

private struct TutorView: View {
    let contexto: Contexto

    @Environment(\.ia) private var ia
    @State private var mensagens: [Mensagem] = []
    @State private var digitado = ""
    @State private var respondendo = false
    @State private var erro: String?
    @State private var tarefa: Task<Void, Never>?

    var body: some View {
        Folha(titulo: "Tira-dúvidas · \(contexto.banca.nome)") {
            VStack(spacing: 14) {
                if mensagens.isEmpty {
                    ContentUnavailableView(
                        "Qual é a sua dúvida?", systemImage: "sparkles",
                        description: Text("A conversa não é salva."))
                }
                ForEach(mensagens) { mensagem in
                    if mensagem.autor == .user {
                        Text(mensagem.texto)
                            .padding(14)
                            .foregroundStyle(.white)
                            .background(Tema.degrade, in: RoundedRectangle(cornerRadius: 20))
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    } else {
                        TextoFormatado(texto: mensagem.texto).cartao(Tema.cinza, contorno: false)
                    }
                }
                if respondendo { ProgressView() }
                if let erro { Text(erro).foregroundStyle(Tema.vermelho) }
            }
            .pagina()
            .defaultScrollAnchor(.bottom)
            .safeAreaInset(edge: .bottom) {
                HStack(alignment: .bottom) {
                    TextField("Escreva sua dúvida", text: $digitado, axis: .vertical)
                        .lineLimit(1...5)
                        .padding(14)
                        .background(Tema.cinza, in: RoundedRectangle(cornerRadius: 22))
                    Button(action: enviar) {
                        Image(systemName: "arrow.up")
                            .foregroundStyle(.white)
                            .frame(width: 48, height: 48)
                            .background(Tema.degrade, in: Circle())
                    }
                    .disabled(respondendo || digitado.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityLabel("Enviar")
                }
                .padding(12)
                .background(Tema.fundo)
            }
        }
        .onDisappear { tarefa?.cancel() }
    }

    private func enviar() {
        erro = nil
        let pergunta = Mensagem(autor: .user, texto: digitado)
        mensagens.append(pergunta)
        digitado = ""
        respondendo = true
        let historico = mensagens
        tarefa = Task {
            var indice: Int?
            do {
                for try await pedaco in ia.conversa(historico, contexto: contexto) {
                    if let indice {
                        mensagens[indice].texto += pedaco
                    } else {
                        indice = mensagens.count
                        mensagens.append(Mensagem(autor: .assistant, texto: pedaco))
                    }
                }
            } catch {
                // Tira a pergunta sem resposta para o histórico continuar válido.
                mensagens.removeSubrange(historico.count - 1..<mensagens.count)
                digitado = pergunta.texto
                self.erro = error.localizedDescription
            }
            respondendo = false
        }
    }
}
