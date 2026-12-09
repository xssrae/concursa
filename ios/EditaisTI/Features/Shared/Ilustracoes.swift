import SwiftUI

/// Área de TI deduzida do nome dos cargos. Escolhe a cor e o desenho do cartão.
/// É só decoração: nada é filtrado por ela.
enum AreaDoCargo: CaseIterable {
    case seguranca, dados, redes, desenvolvimento, infraestrutura

    init(edital: Edital) {
        let nomes = edital.cargos.map(\.nome)
        self.init(texto: nomes.isEmpty ? edital.titulo : nomes.joined(separator: " "))
    }

    init(texto: String) {
        let normalizado = texto.folding(
            options: [.diacriticInsensitive, .caseInsensitive],
            locale: Locale(identifier: "pt_BR"))
        func cita(_ termos: String...) -> Bool {
            termos.contains { normalizado.contains($0) }
        }
        if cita("seguranca") {
            self = .seguranca
        } else if cita("dados") {
            self = .dados
        } else if cita("rede") {
            self = .redes
        } else if cita("desenvolv", "software", "sistema", "programa") {
            self = .desenvolvimento
        } else {
            self = .infraestrutura
        }
    }

    var fundo: Color {
        switch self {
        case .seguranca: Tema.adaptavel(0xD9F1EA, 0x123A31)
        case .dados: Tema.lilas
        case .redes: Tema.pessego
        case .desenvolvimento: Tema.adaptavel(0xFFF0C7, 0x453610)
        case .infraestrutura: Tema.adaptavel(0xDCE0EB, 0x242C40)
        }
    }

    var traco: Color {
        switch self {
        case .seguranca: Tema.adaptavel(0x13806A, 0x5FD0B4)
        case .dados: Tema.adaptavel(0x5A45B0, 0xB3A2F5)
        case .redes: Tema.adaptavel(0xC2561F, 0xFFA270)
        case .desenvolvimento: Tema.adaptavel(0x9A6B00, 0xFFCF5C)
        case .infraestrutura: Tema.adaptavel(0x2F4A7A, 0x9DB6EA)
        }
    }
}

struct IlustracaoDaArea: View {
    let area: AreaDoCargo
    var tamanho: CGFloat = 84

    var body: some View {
        DesenhoDaArea(area: area)
            .stroke(area.traco, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            .frame(width: tamanho, height: tamanho)
            .accessibilityHidden(true)
    }
}

/// Desenhos de linha em uma grade de 64 × 64.
private struct DesenhoDaArea: Shape {
    let area: AreaDoCargo

    func path(in rect: CGRect) -> Path {
        var caminho = Path()

        func ponto(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: x, y: y)
        }
        func linha(_ pontos: CGPoint...) {
            caminho.addLines(pontos)
        }
        func retangulo(_ x: CGFloat, _ y: CGFloat, _ largura: CGFloat, _ altura: CGFloat) {
            caminho.addRect(CGRect(x: x, y: y, width: largura, height: altura))
        }

        switch area {
        case .seguranca:
            caminho.move(to: ponto(32, 6))
            caminho.addLine(to: ponto(52, 14))
            caminho.addLine(to: ponto(52, 28))
            caminho.addCurve(to: ponto(32, 58), control1: ponto(52, 43), control2: ponto(43, 53))
            caminho.addCurve(to: ponto(12, 28), control1: ponto(21, 53), control2: ponto(12, 43))
            caminho.addLine(to: ponto(12, 14))
            caminho.closeSubpath()
            linha(ponto(23, 31), ponto(30, 38), ponto(42, 24))
        case .dados:
            caminho.addEllipse(in: CGRect(x: 12, y: 7, width: 40, height: 14))
            linha(ponto(12, 14), ponto(12, 50))
            linha(ponto(52, 14), ponto(52, 50))
            for altura: CGFloat in [26, 38, 50] {
                caminho.move(to: ponto(12, altura))
                caminho.addCurve(
                    to: ponto(32, altura + 7),
                    control1: ponto(12, altura + 4), control2: ponto(21, altura + 7))
                caminho.addCurve(
                    to: ponto(52, altura),
                    control1: ponto(43, altura + 7), control2: ponto(52, altura + 4))
            }
        case .redes:
            retangulo(24, 8, 16, 12)
            retangulo(6, 44, 16, 12)
            retangulo(42, 44, 16, 12)
            linha(ponto(32, 20), ponto(32, 32))
            linha(ponto(14, 44), ponto(14, 32), ponto(50, 32), ponto(50, 44))
        case .desenvolvimento:
            retangulo(8, 10, 48, 36)
            linha(ponto(2, 54), ponto(62, 54))
            linha(ponto(24, 22), ponto(16, 28), ponto(24, 34))
            linha(ponto(40, 22), ponto(48, 28), ponto(40, 34))
            linha(ponto(35, 20), ponto(29, 36))
        case .infraestrutura:
            for topo: CGFloat in [8, 26, 44] {
                retangulo(10, topo, 44, 14)
                linha(ponto(18, topo + 7), ponto(20, topo + 7))
                linha(ponto(32, topo + 7), ponto(46, topo + 7))
            }
        }

        let escala = min(rect.width, rect.height) / 64
        return caminho.applying(
            CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: escala, y: escala))
    }
}

/// Sol, morros e árvores sobre o fundo amarelo.
struct PaisagemDoSol: View {
    var centrado = false
    /// Distância do centro do sol até a base do desenho.
    var alturaDoSol: CGFloat = 92

    var body: some View {
        Canvas { contexto, tamanho in
            let largura = tamanho.width
            let altura = tamanho.height
            let sol = CGPoint(x: largura * (centrado ? 0.5 : 0.74), y: altura - alturaDoSol)

            for origem in [CGPoint(x: largura * 0.44, y: altura * 0.3),
                           CGPoint(x: largura * 0.84, y: altura * 0.42)] {
                var nuvem = Path()
                nuvem.addEllipse(in: CGRect(x: origem.x, y: origem.y, width: 30, height: 14))
                nuvem.addEllipse(in: CGRect(x: origem.x + 16, y: origem.y - 8, width: 32, height: 22))
                nuvem.addEllipse(in: CGRect(x: origem.x + 36, y: origem.y, width: 28, height: 14))
                contexto.fill(nuvem, with: .color(Color(rgb: 0xFFE9B8)))
            }

            var raios = Path()
            for indice in 0..<8 {
                let angulo = CGFloat(indice) * .pi / 4
                raios.move(to: CGPoint(x: sol.x + 42 * cos(angulo), y: sol.y + 42 * sin(angulo)))
                raios.addLine(to: CGPoint(x: sol.x + 52 * cos(angulo), y: sol.y + 52 * sin(angulo)))
            }
            contexto.stroke(
                raios, with: .color(Tema.laranja), style: StrokeStyle(lineWidth: 5, lineCap: .round))

            contexto.fill(
                Path(ellipseIn: CGRect(x: sol.x - 34, y: sol.y - 34, width: 68, height: 68)),
                with: .color(Tema.laranja))
            for deslocamento: CGFloat in [-10, 10] {
                contexto.fill(
                    Path(ellipseIn: CGRect(x: sol.x + deslocamento - 4, y: sol.y - 8, width: 8, height: 8)),
                    with: .color(Tema.sobreAmarelo))
            }
            var sorriso = Path()
            sorriso.move(to: CGPoint(x: sol.x - 8, y: sol.y + 9))
            sorriso.addQuadCurve(
                to: CGPoint(x: sol.x + 8, y: sol.y + 9), control: CGPoint(x: sol.x, y: sol.y + 18))
            contexto.stroke(
                sorriso, with: .color(Tema.sobreAmarelo),
                style: StrokeStyle(lineWidth: 2.5, lineCap: .round))

            var morro = Path()
            morro.move(to: CGPoint(x: 0, y: altura - 14))
            morro.addQuadCurve(
                to: CGPoint(x: largura * 0.5, y: altura - 18),
                control: CGPoint(x: largura * 0.22, y: altura - 46))
            morro.addQuadCurve(
                to: CGPoint(x: largura, y: altura - 48),
                control: CGPoint(x: largura * 0.75, y: altura - 2))
            morro.addLine(to: CGPoint(x: largura, y: altura))
            morro.addLine(to: CGPoint(x: 0, y: altura))
            morro.closeSubpath()
            contexto.fill(morro, with: .color(Color(rgb: 0xA8BC55)))

            var frente = Path()
            frente.move(to: CGPoint(x: largura * 0.3, y: altura))
            frente.addQuadCurve(
                to: CGPoint(x: largura, y: altura - 18),
                control: CGPoint(x: largura * 0.62, y: altura - 40))
            frente.addLine(to: CGPoint(x: largura, y: altura))
            frente.closeSubpath()
            contexto.fill(frente, with: .color(Color(rgb: 0x8FA63A)))

            var arvores = Path()
            func arvore(x: CGFloat, base: CGFloat, tamanho: CGFloat) {
                arvores.move(to: CGPoint(x: x, y: base - tamanho))
                arvores.addLine(to: CGPoint(x: x + tamanho * 0.22, y: base))
                arvores.addLine(to: CGPoint(x: x - tamanho * 0.22, y: base))
                arvores.closeSubpath()
            }
            arvore(x: largura - 50, base: altura - 10, tamanho: 84)
            arvore(x: largura - 22, base: altura - 4, tamanho: 66)
            arvore(x: largura - 80, base: altura - 8, tamanho: 52)
            if centrado {
                arvore(x: 40, base: altura - 12, tamanho: 100)
                arvore(x: 82, base: altura - 4, tamanho: 70)
            }
            contexto.fill(arvores, with: .color(Color(rgb: 0x4C6B22)))
        }
        .accessibilityHidden(true)
    }
}
