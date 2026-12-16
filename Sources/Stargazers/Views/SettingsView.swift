import StargazersCore
import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings()
                .tabItem { Label("General", systemImage: "gearshape") }
            RepositorySettings()
                .tabItem { Label("Projects", systemImage: "books.vertical") }
            AccountSettings()
                .tabItem { Label("Account", systemImage: "person.crop.circle") }
            AboutView()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 460, height: 400)
        // Covers the standard ⌘, command, which bypasses the panel's button.
        .onAppear {
            DispatchQueue.main.async { NSApp.activate(ignoringOtherApps: true) }
        }
    }
}

private struct GeneralSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        @Bindable var updater = model.updater
        Form {
            Section {
                LaunchAtLoginToggle()
                Toggle("Notify about star changes", isOn: $model.notificationsEnabled)
            }
            Section {
                Toggle("Check for updates daily", isOn: $updater.checksAutomatically)
                Toggle("Download updates automatically", isOn: $updater.downloadsAutomatically)
                    .disabled(!updater.checksAutomatically)
            }
            Section {
                Picker("Show in menu bar", selection: $model.menuBarDisplay) {
                    Text("Icon only").tag(MenuBarDisplay.icon)
                    Text("Growth in selected period").tag(MenuBarDisplay.growth)
                    Text("Stars received").tag(MenuBarDisplay.total)
                }
                Picker("Refresh every", selection: $model.refreshMinutes) {
                    ForEach([5, 15, 30, 60, 180], id: \.self) { minutes in
                        Text(
                            Duration.seconds(minutes * 60),
                            format: .units(allowed: [.hours, .minutes], width: .wide)
                        ).tag(minutes)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct RepositorySettings: View {
    @Environment(AppModel.self) private var model
    @State private var input = ""
    @State private var isInvalid = false

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                Toggle("Sources (no forks)", isOn: $model.filter.sources)
                Toggle("Forks", isOn: $model.filter.forks)
                Toggle("Public", isOn: $model.filter.publicRepositories)
                Toggle("Private", isOn: $model.filter.privateRepositories)
                Toggle("Archived", isOn: $model.filter.archived)
                Toggle("Show projects without stars", isOn: $model.filter.starless)
            } header: {
                HStack {
                    Text("My Projects")
                    Spacer()
                    Button("All") { model.filter.selectAllKinds() }
                        .disabled(model.filter.includesAllKinds)
                    Button("Only sources") { model.filter.selectOnlySources() }
                        .disabled(model.filter.includesOnlySources)
                }
                .controlSize(.small)
            } footer: {
                Text("Projects that are switched off count neither towards the totals nor trigger notifications.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Other Projects") {
                ForEach(model.customRepositories, id: \.self) { name in
                    HStack {
                        Text(name)
                        if model.unavailableRepositories.contains(name) {
                            Text("Not found").font(.caption).foregroundStyle(.red)
                        }
                        Spacer()
                        Button("Remove", systemImage: "minus.circle") { model.removeRepository(name) }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                    }
                }
                HStack {
                    TextField("Repository", text: $input, prompt: Text(verbatim: "owner/name"))
                        .labelsHidden()
                        .onSubmit(add)
                    Button("Add", action: add)
                        .disabled(input.isEmpty)
                }
                if isInvalid {
                    Text("Please enter owner/name or a GitHub link.")
                        .font(.caption).foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func add() {
        guard !input.isEmpty else { return }
        isInvalid = !model.addRepository(input)
        if !isInvalid { input = "" }
    }
}

private struct AccountSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.isConnected {
            Form {
                LabeledContent("Account", value: model.state.accountLogin ?? "–")
                LabeledContent("Login") {
                    if model.authMethod == .githubCLI {
                        Text("GitHub CLI")
                    } else {
                        Text("Personal access token")
                    }
                }
                Button("Disconnect", role: .destructive) { model.disconnect() }
            }
            .formStyle(.grouped)
        } else {
            ConnectView().frame(maxWidth: 360)
        }
    }
}

private struct AboutView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            Text(verbatim: AppInfo.name)
                .font(.title2.weight(.semibold))
            Text("Version \(AppInfo.version)")
                .foregroundStyle(.secondary)
            VStack(spacing: 4) {
                Text("Author: \(AppInfo.author)")
                Link(AppInfo.email, destination: AppInfo.emailURL)
            }
            .padding(.top, 6)
            Link(destination: AppInfo.projectURL) {
                Text(verbatim: "github.com/rtulke/Stargazers")
            }
            Group {
                if case .ready(let version) = model.updater.status {
                    Button("Relaunch and Install \(version)") { model.updater.installOrCheck() }
                } else {
                    Button("Check for Updates …") { model.updater.installOrCheck() }
                }
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
