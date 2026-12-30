import SwiftData
import SwiftUI

@main
struct ConcursaApp: App {
    @State private var ambiente = Ambiente()

    var body: some Scene {
        WindowGroup {
            RaizView()
                .environment(ambiente.ajustes)
                .environment(\.ia, ambiente.ia)
        }
        .modelContainer(ambiente.container)
    }
}
