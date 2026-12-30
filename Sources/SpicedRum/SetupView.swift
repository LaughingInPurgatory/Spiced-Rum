import SwiftUI
import AppKit
import SpicedRumCore

struct SetupView: View {
    @EnvironmentObject var store: LibraryStore
    @State private var showDownload = false
    @State private var runtimePendingRemoval: Runtime?
    @State private var runtimeRemovalDescription = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Runtimes & setup").font(.system(size: 30, weight: .semibold, design: .rounded))
                        Text("Choose the engine. Give each game its own shotglass.").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Download engine…", systemImage: "arrow.down.circle") { showDownload = true }.buttonStyle(PrimaryButtonStyle()).disabled(!store.storageAvailable || store.setupBusy)
                }
                if !store.setupMessage.isEmpty {
                    GroupBox {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(store.setupMessage)
                            if store.setupBusy { if let progress = store.setupProgress { ProgressView(value: progress) } else { ProgressView().controlSize(.small) } }
                            Button("Show setup log") { NSWorkspace.shared.selectFile(store.setupLog.path, inFileViewerRootedAtPath: store.support.path) }
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(8)
                    }
                }
                GroupBox {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Windows dependency tools").font(.headline)
                        Text(Dependencies.winetricks != nil ? "Winetricks is available. Open a shotglass and choose Install components for Visual C++, DirectX helpers, fonts or .NET." : "Install Winetricks and its extraction tools here. Then install Windows components into individual shotglasses when a game needs them.")
                            .font(.callout).foregroundStyle(.secondary)
                        HStack {
                            Button(Dependencies.winetricks == nil ? "Install dependency tools" : "Check / install dependency tools") { store.installDependencyTools() }.disabled(store.setupBusy)
                            if Dependencies.brew == nil { Button("Set up Homebrew…") { store.prepareHomebrew() }.disabled(store.setupBusy) }
                        }
                        if Dependencies.brew == nil {
                            Text("Homebrew is a macOS package manager used for Winetricks and extraction tools. Spiced-Rum downloads its official installer; Apple's Installer asks you to approve the system installation. Return here afterward to finish automatically.").font(.caption).foregroundStyle(.secondary)
                            Link("Homebrew installation details ↗", destination: URL(string: "https://docs.brew.sh/Installation")!)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(8)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Shotglass location").font(.headline)
                    HStack {
                        Image(systemName: "externaldrive").foregroundStyle(RumTheme.accent)
                        Text(store.catalog.defaultLocation.path).lineLimit(2).textSelection(.enabled).foregroundStyle(.secondary)
                        Spacer()
                        Button("Choose…") {
                            if let folder = chooseFolder(prompt: "Use for New Shotglasses", initial: store.catalog.defaultLocation) { store.setDefaultLocation(folder) }
                        }.disabled(!store.storageAvailable)
                    }
                    Text("Used for new shotglasses. You can choose a different folder for each shotglass, including an external drive.").font(.caption).foregroundStyle(.secondary)
                }
                Text("Graphics components come with each native engine. Choose the backend in each shotglass's Graphics panel.")
                    .font(.callout).foregroundStyle(.secondary)
                Divider()
                Text("Registered runtimes").font(.title3.weight(.semibold))
                if store.catalog.runtimes.isEmpty {
                    Text("Choose Download engine above for automatic setup. Complete engines are stored in Spiced-Rum's Application Support folder.").foregroundStyle(.secondary)
                }
                ForEach(store.catalog.runtimes) { runtime in
                    HStack(spacing: 14) {
                        Image(systemName: "shippingbox").font(.title2).foregroundStyle(RumTheme.accent)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(runtime.name).fontWeight(.medium)
                            Text(runtime.version).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            Text(runtime.executable.path).font(.caption2).foregroundStyle(.tertiary).lineLimit(1).truncationMode(.middle)
                        }
                        Spacer()
                        Text(runtime.usesNativeARM64 ? "Native ARM64 · FEX" : "Legacy · unsupported").font(.caption).foregroundStyle(.secondary)
                        Button("Reveal") { NSWorkspace.shared.selectFile(runtime.executable.path, inFileViewerRootedAtPath: "") }
                        Button("Remove…") { requestRuntimeRemoval(runtime) }
                            .disabled(store.setupBusy || !store.storageAvailable)
                    }.padding(14).rumGlassSurface(cornerRadius: 12)
                }
            }.padding(34)
        }
        .background { RumBackdrop() }
        .sheet(isPresented: $showDownload) { EngineDownloadView() }
        .confirmationDialog("Remove this engine?", isPresented: Binding(
            get: { runtimePendingRemoval != nil },
            set: { if !$0 { runtimePendingRemoval = nil } }
        ), titleVisibility: .visible) {
            if let runtime = runtimePendingRemoval {
                Button("Remove engine", role: .destructive) {
                    do { try store.removeRuntime(runtime) }
                    catch { store.error = error.localizedDescription }
                    runtimePendingRemoval = nil
                }
            }
            Button("Cancel", role: .cancel) { runtimePendingRemoval = nil }
        } message: {
            Text(runtimeRemovalDescription)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            store.resumeSetup()
        }
    }

    private func requestRuntimeRemoval(_ runtime: Runtime) {
        if let blocker = store.runtimeRemovalBlocker(for: runtime) {
            store.error = blocker
            return
        }
        runtimeRemovalDescription = store.runtimeRemovalPrompt(for: runtime)
        runtimePendingRemoval = runtime
    }
}
