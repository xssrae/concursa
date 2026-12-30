import SwiftData
import SwiftUI

struct Evento: Identifiable {
    enum Tipo: String {
        case prova = "Prova"
        case inscricao = "Fim das inscrições"
    }

    let tipo: Tipo
    let data: Date
    let concurso: Concurso
    var id: String { "\(concurso.id)-\(tipo.rawValue)" }

    static func de(_ concursos: [Concurso]) -> [Evento] {
        concursos.flatMap { concurso in
            [
                concurso.dataDaProva.map { Evento(tipo: .prova, data: $0, concurso: concurso) },
                concurso.fimDasInscricoes.map {
                    Evento(tipo: .inscricao, data: $0, concurso: concurso)
                },
            ].compactMap { $0 }
        }
        .sorted { $0.data < $1.data }
    }
}

struct CalendarioView: View {
    @Query private var concursos: [Concurso]
    @Query private var sessoes: [SessaoDeEstudo]
    @State private var selecionado = Date.now
    @State private var mesInteiro = false
    @State private var editando: Concurso?
    @State private var adicionando = false

    private let calendario = Calendar.deEstudo

    var body: some View {
        let eventos = Evento.de(concursos)
        VStack(spacing: 16) {
            HStack {
                Text("Calendário de provas").font(.title.weight(.semibold))
                Spacer()
                BotaoRedondo(icone: "plus", rotulo: "Adicionar concurso") { adicionando = true }
            }
            grade(eventos)

            TituloDeSecao(Formato.diaPorExtenso(selecionado))
            let doDia = eventos.filter { calendario.isDate($0.data, inSameDayAs: selecionado) }
            let minutos = Estatisticas(sessoes).minutos(.dia, contendo: selecionado)
            if minutos > 0 {
                Label(
                    "Você estudou \(Estatisticas.duracao(minutos))",
                    systemImage: "checkmark.circle.fill"
                )
                .foregroundStyle(Tema.verde)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if doDia.isEmpty {
                Text("Nenhuma prova ou prazo neste dia.")
                    .foregroundStyle(Tema.tintaSuave)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(doDia) { cartao($0) }

            TituloDeSecao("Próximas datas")
            let proximos = eventos.filter { Dia(data: $0.data) >= Dia(data: .now) }
            if proximos.isEmpty {
                Text("Cadastre um concurso com datas para vê-las aqui.")
                    .foregroundStyle(Tema.tintaSuave)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(proximos) { cartao($0) }
        }
        .pagina()
        .sheet(item: $editando) { FormularioDeConcurso(concurso: $0) }
        .sheet(isPresented: $adicionando) { FormularioDeConcurso(concurso: nil) }
    }

    private func grade(_ eventos: [Evento]) -> some View {
        let estatisticas = Estatisticas(sessoes)
        let passo: Calendar.Component = mesInteiro ? .month : .weekOfYear
        return VStack(spacing: 12) {
            HStack {
                Button("Anterior", systemImage: "chevron.left") { mover(passo, -1) }
                    .labelStyle(.iconOnly)
                    .frame(width: 36, height: 36)
                Text(Formato.mes(selecionado)).font(.headline)
                Button("Próximo", systemImage: "chevron.right") { mover(passo, 1) }
                    .labelStyle(.iconOnly)
                    .frame(width: 36, height: 36)
                Spacer()
                Button(mesInteiro ? "Ver semana" : "Ver mês") {
                    withAnimation { mesInteiro.toggle() }
                }
                .font(.subheadline.weight(.semibold))
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)) {
                ForEach(Array(["S", "T", "Q", "Q", "S", "S", "D"].enumerated()), id: \.offset) {
                    Text($0.element).font(.caption).foregroundStyle(Tema.tintaSuave)
                }
                ForEach(Array(dias().enumerated()), id: \.offset) { _, dia in
                    if let dia {
                        celula(
                            dia, temEvento: eventos.contains { calendario.isDate($0.data, inSameDayAs: dia) },
                            estudou: estatisticas.minutos(.dia, contendo: dia) > 0)
                    } else {
                        Color.clear.frame(height: 44)
                    }
                }
            }
        }
        .cartao()
    }

    private func celula(_ dia: Date, temEvento: Bool, estudou: Bool) -> some View {
        let atual = calendario.isDate(dia, inSameDayAs: selecionado)
        return Button {
            selecionado = dia
        } label: {
            VStack(spacing: 3) {
                Text("\(calendario.component(.day, from: dia))")
                    .font(.subheadline.weight(calendario.isDateInToday(dia) ? .bold : .regular))
                    .foregroundStyle(atual ? .white : Tema.tinta)
                    .frame(width: 40, height: 40)
                    .background {
                        if atual {
                            Circle().fill(Tema.degrade)
                        } else {
                            Circle().fill(estudou ? Tema.lilasForte : Tema.cinza)
                        }
                    }
                Circle().fill(temEvento ? Tema.vermelho : .clear).frame(width: 6, height: 6)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            Formato.diaPorExtenso(dia) + (temEvento ? ", com data de concurso" : "")
                + (estudou ? ", estudado" : ""))
        .accessibilityAddTraits(atual ? .isSelected : [])
    }

    private func cartao(_ evento: Evento) -> some View {
        Button {
            editando = evento.concurso
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Selo(texto: evento.concurso.banca.nome)
                    Spacer()
                    Selo(
                        texto: evento.tipo.rawValue,
                        cor: evento.tipo == .prova ? Tema.vermelho : Tema.verde)
                }
                Text(evento.concurso.orgao).font(.title3.weight(.semibold))
                Text("\(Formato.data(evento.data)) · \(Formato.faltam(evento.data))")
                    .font(.subheadline).foregroundStyle(Tema.tintaSuave)
            }
            .cartao()
        }
        .buttonStyle(.plain)
    }

    /// Dias da semana ou do mês exibido; `nil` alinha o primeiro dia do mês.
    private func dias() -> [Date?] {
        guard mesInteiro else {
            return Semana.dias(contendo: Dia(data: selecionado)).map { $0.data() }
        }
        guard let mes = calendario.dateInterval(of: .month, for: selecionado),
              let total = calendario.range(of: .day, in: .month, for: selecionado)?.count
        else { return [] }
        let vazios = (calendario.component(.weekday, from: mes.start) + 5) % 7
        return Array(repeating: nil, count: vazios)
            + (0..<total).map { calendario.date(byAdding: .day, value: $0, to: mes.start) }
    }

    private func mover(_ passo: Calendar.Component, _ valor: Int) {
        selecionado = calendario.date(byAdding: passo, value: valor, to: selecionado) ?? selecionado
    }
}
