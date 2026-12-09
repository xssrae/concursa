import SwiftUI

@main
struct EditaisTIApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegado
    @State private var ambiente = AmbienteDoApp()

    var body: some Scene {
        WindowGroup {
            RootView(ambiente: ambiente)
        }
    }
}
