import SwiftUI
import SpicedRumCore

struct NewShotglassView: View {
    @EnvironmentObject var store: LibraryStore
    @Environment(\.dismiss) var dismiss
    @State private var name = ""
    @State private var runtimeID: UUID?
    @State private var location: URL?
    @State private var error: String?
    @State private var downloadEngine = false
    var runtime: Runtime? { store.catalog.runtimes.first { $0.id == runtimeID && $0.usesNativeARM64 } }
    private var engines: [Runtime] { store.catalog.runtimes.filter(\.usesNativeARM64) }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 12) {
                ShotglassMark().frame(width: 34, height: 40)
                VStack(alignment: .leading, spacing: 5) {
                    Text("A fresh shotglass").font(.title2.weight(.semibold))
                    Text("One Windows x64 environment. Your choice of home.").foregroundStyle(.secondary)
                }
            }
            TextField("Shotglass name, e.g. Steam or My Games", text: $name).textFieldStyle(.roundedBorder)
            if engines.isEmpty {
                Text("Download a gaming engine first. Spiced-Rum will install its files and configure its graphics components for you.").foregroundStyle(.secondary)
            } else {
                Picker("Runtime", selection: $runtimeID) {
                    ForEach(engines) { runtime in Text(runtime.name).tag(Optional(runtime.id)) }
                }
            }
            HStack {
                Button("Download an engine…") { downloadEngine = true }
            }
            Text("Each engine includes its own graphics components. Choose graphics options after creating the shotglass.")
                .font(.callout).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 10) {
                Text("Shotglass location").font(.headline)
                HStack {
                    Text((location ?? store.catalog.defaultLocation).path).font(.caption).foregroundStyle(.secondary).lineLimit(2).textSelection(.enabled)
                    Spacer()
                    Button("Choose…") { if let folder = chooseFolder(prompt: "Create Shotglass Here", initial: location ?? store.catalog.defaultLocation) { location = folder } }
                }
                Text("A new .spicedrum folder will hold the Windows drive, settings, shortcuts and logs.").font(.caption).foregroundStyle(.secondary)
            }
            if let error { Text(error).foregroundStyle(.red).font(.callout) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Create shotglass") {
                    guard let runtime else { return }
                    do {
                        _ = try store.create(name: name, runtime: runtime, graphics: .wine, parent: location ?? store.catalog.defaultLocation, dxvk: nil)
                        dismiss()
                    } catch { self.error = error.localizedDescription }
                }.buttonStyle(PrimaryButtonStyle()).keyboardShortcut(.defaultAction)
                    .disabled(runtime == nil || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }.padding(30).frame(width: 560)
        .onAppear { runtimeID = engines.first?.id }
        .onChange(of: store.catalog.runtimes.count) { _, _ in if runtimeID == nil { runtimeID = engines.last?.id } }
        .sheet(isPresented: $downloadEngine) { EngineDownloadView() }
    }
}
