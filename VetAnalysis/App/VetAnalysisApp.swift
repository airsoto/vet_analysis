import SwiftUI

@main
struct VetAnalysisApp: App {
    @AppStorage("appLanguage") private var language: AppLanguage = .es
    var body: some Scene {
        WindowGroup { ContentView().environment(\.locale, language.locale) }
    }
}
