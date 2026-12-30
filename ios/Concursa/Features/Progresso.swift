import Charts
import SwiftData
import SwiftUI

private struct NovaSessao: Identifiable {
    let id = UUID()
    var minutos: Int
    var inicio: Date
}

struct ProgressoView: View {
    @Environment(Ajustes.self) private var ajustes
    @Environment(\.modelContext) private var banco
    @Query(sort: \SessaoDeEstudo.inicio, order: .reverse) private var sessoes: [SessaoDeEstudo]
    @State private var periodo = Periodo.dia
    @State private var registrando: NovaSessao?

    var body: some View {
        let estatisticas = Estatisticas(sessoes)
        VStack(spacing: 18) {
            Text("Seu progresso")
                .font(.largeTitle.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading)

            cronometro

            HStack(spacing: 10) {
                ForEach(Periodo.allCases) { item in
                    VStack(spacing: 4) {
                        Text("\(estatisticas.estudados(item))")
                            .font(.title.weight(.bold))
                            .foregroundStyle(Tema.roxo)
                        Text(item.estudados)
                            .font(.caption)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .cartao(Tema.lilas, contorno: false)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("total-\(item.rawValue)")
                }
            }

            VStack(alignment: .leading, spacing: 14) {
                Picker("Período", selection: $periodo) {
                    ForEach(Periodo.allCases) { Text($0.nome).tag($0) }
                }
                .pickerStyle(.segmented)
                Chart(estatisticas.serie(periodo, ate: .now)) { total in
                    BarMark(
                        x: .value("Período", Formato.curto(total.inicio, periodo: periodo)),
                        y: .value("Horas", Double(total.minutos) / 60)
                    )
                    .foregroundStyle(Tema.roxo)
                    .cornerRadius(5)
                }
                .chartYAxisLabel("horas")
                .chartXAxis {
                    AxisMarks { AxisValueLabel(orientation: .verticalReversed) }
                }
                .frame(height: 220)
                Text("Total: \(Estatisticas.duracao(estatisticas.minutosNoTotal))")
                    .font(.subheadline.weight(.semibold))
            }
            .cartao()

            HStack {
                TituloDeSecao("Registro de estudos")
                BotaoRedondo(icone: "plus", rotulo: "Registrar estudo") {
                    registrando = NovaSessao(minutos: 30, inicio: .now)
                }
                .accessibilityIdentifier("registrar-estudo")
            }
            ForEach(sessoes.prefix(30)) { sessao in
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(sessao.materia).font(.headline)
                        Text(Formato.diaPorExtenso(sessao.inicio))
                            .font(.caption).foregroundStyle(Tema.tintaSuave)
                    }
                    Spacer()
                    Text(Estatisticas.duracao(sessao.minutos)).font(.subheadline.weight(.semibold))
                    Menu {
                        Button("Excluir", systemImage: "trash", role: .destructive) {
                            banco.delete(sessao)
                        }
                    } label: {
                        Image(systemName: "ellipsis").frame(width: 36, height: 44)
                    }
                    .accessibilityLabel("Opções")
                }
                .cartao()
            }
        }
        .pagina()
        .sheet(item: $registrando) { RegistroView(sessao: $0) }
    }

    private var cronometro: some View {
        VStack(spacing: 12) {
            if let inicio = ajustes.inicioDoCronometro {
                Text(inicio, style: .timer)
                    .font(.system(size: 44, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .multilineTextAlignment(.center)
                Button("Parar e registrar") {
                    let minutos = max(1, Int(Date.now.timeIntervalSince(inicio) / 60))
                    registrando = NovaSessao(minutos: min(minutos, 720), inicio: inicio)
                    ajustes.inicioDoCronometro = nil
                }
                .buttonStyle(BotaoRoxo())
            } else {
                Button("Começar a estudar", systemImage: "timer") {
                    ajustes.inicioDoCronometro = .now
                }
                .buttonStyle(BotaoRoxo())
            }
        }
    }
}

private struct RegistroView: View {
    let sessao: NovaSessao

    @Environment(\.modelContext) private var banco
    @Environment(\.dismiss) private var fechar
    @Query(sort: \Concurso.criadoEm) private var concursos: [Concurso]
    @State private var materia = ""
    @State private var minutos = 30
    @State private var data = Date.now
    @State private var concursoID: UUID?

    var body: some View {
        NavigationStack {
            Form {
                TextField("Matéria", text: $materia)
                    .accessibilityIdentifier("campo-materia")
                Picker("Concurso", selection: $concursoID) {
                    Text("Nenhum").tag(UUID?.none)
                    ForEach(concursos) { Text($0.nome).tag(UUID?.some($0.id)) }
                }
                Stepper(
                    "Duração: \(Estatisticas.duracao(minutos))", value: $minutos, in: 1...720,
                    step: minutos < 15 ? 1 : 5)
                DatePicker("Quando", selection: $data, in: ...Date.now)
            }
            .environment(\.locale, Locale(identifier: "pt_BR"))
            .navigationTitle("Registrar estudo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Descartar") { fechar() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar") {
                        let nome = materia.trimmingCharacters(in: .whitespacesAndNewlines)
                        banco.insert(
                            SessaoDeEstudo(
                                inicio: data, minutos: minutos,
                                materia: nome.isEmpty ? "Estudo geral" : nome,
                                concursoID: concursoID))
                        fechar()
                    }
                    .accessibilityIdentifier("salvar-sessao")
                }
            }
            .onAppear {
                minutos = sessao.minutos
                data = sessao.inicio
                concursoID = concursos.first { $0.emFoco }?.id
            }
        }
        // O tempo cronometrado não se perde com um arrasto sem querer.
        .interactiveDismissDisabled()
    }
}
