import SwiftUI
import SwiftData

@main
struct ToDoApp: App {
    let container: ModelContainer
    
    init() {
        do {
            container = try ModelContainer(for: TodoItem.self)
        } catch {
            let url = URL.applicationSupportDirectory.appending(path: "default.store")
            try? FileManager.default.removeItem(at: url)
            try? FileManager.default.removeItem(at: url.appendingPathExtension("shm"))
            try? FileManager.default.removeItem(at: url.appendingPathExtension("wal"))
            
            do {
                container = try ModelContainer(for: TodoItem.self)
            } catch {
                fatalError("Failed database creation: \(error)")
            }
        }
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 350, maxWidth: .infinity, minHeight: 700, maxHeight: .infinity)
        }
        .defaultSize(width: 350, height: 700)
        .windowStyle(.hiddenTitleBar)
        .modelContainer(container)
    }
}
