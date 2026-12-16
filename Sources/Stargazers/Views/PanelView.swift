import StargazersCore
import SwiftUI

/// Content of the menu bar window.
struct PanelView: View {
    enum Tab: Hashable { case projects, activity }

    @Environment(AppModel.self) private var model
    @State var tab = Tab.projects
    @State private var search = ""
    @FocusState private var isSearchFocused: Bool
    /// Fixed reference date for screenshots.
    var fixedDate: Date?

    var body: some View {
        // Keeps the rolling windows and relative dates current while the panel stays alive.
        TimelineView(.periodic(from: .now, by: 60)) { context in
            VStack(spacing: 0) {
                if model.isConnected {
                    content(now: fixedDate ?? context.date)
                } else {
                    ConnectView()
                }
                Divider()
                if model.updater.status != .idle {
                    UpdateBanner(updater: model.updater)
                    Divider()
                }
                FooterView()
            }
        }
        .frame(width: 380, height: 580)
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        @Bindable var model = model

        VStack(spacing: 12) {
            SummaryView(growth: model.totalGrowth(now: now), period: model.period)
            Picker("Period", selection: $model.period) {
                Text("Day").tag(Period.day)
                Text("Week").tag(Period.week)
                Text("Month").tag(Period.month)
                Text("Year").tag(Period.year)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
        .padding(16)

        Divider()

        HStack(spacing: 14) {
            TabButton(title: "Projects", tab: .projects, selection: $tab)
            TabButton(title: "Activity", tab: .activity, selection: $tab)
            Spacer()
            FilterMenu()
            if tab == .projects {
                Menu {
                    Picker("Sort by", selection: $model.sortOrder) {
                        Text("Growth").tag(SortOrder.growth)
                        Text("Stars").tag(SortOrder.stars)
                        Text("Name").tag(SortOrder.name)
                    }
                    .pickerStyle(.inline)
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Sort by")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)

        SearchField(text: $search, isFocused: $isSearchFocused)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

        if model.isFilterHidingEverything {
            ContentUnavailableView {
                Label("All projects are filtered out", systemImage: "line.3.horizontal.decrease.circle")
            } actions: {
                Button("Show All") { model.filter.selectAllKinds() }
            }
            .frame(maxHeight: .infinity)
        } else {
            let query = search.trimmingCharacters(in: .whitespaces)
            switch tab {
            case .projects: ProjectList(rows: model.projectRows(now: now, search: query), search: query)
            case .activity: ActivityList(entries: model.activity(search: query), now: now, search: query)
            }
        }
    }
}

private struct SearchField: View {
    @Binding var text: String
    var isFocused: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search", text: $text)
                .textFieldStyle(.plain)
                .focused(isFocused)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 7))
        .background {
            // Invisible target for the keyboard shortcut.
            Button("Search") { isFocused.wrappedValue = true }
                .keyboardShortcut("f")
                .opacity(0)
                .accessibilityHidden(true)
        }
    }
}

private struct UpdateBanner: View {
    let updater: Updater

    var body: some View {
        HStack {
            switch updater.status {
            case .idle:
                EmptyView()
            case .available(let version):
                Label("Version \(version) is available", systemImage: "arrow.down.circle.fill")
                Spacer()
                Button("Install …") { updater.installOrCheck() }
            case .ready(let version):
                Label("Version \(version) is ready", systemImage: "checkmark.circle.fill")
                Spacer()
                Button("Relaunch") { updater.installOrCheck() }
            }
        }
        .font(.callout)
        .controlSize(.small)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.accentColor.opacity(0.12))
    }
}

/// Selects which repositories are listed and counted.
private struct FilterMenu: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let isActive = !model.filter.includesAllKinds
        Menu {
            Button("All") { model.filter.selectAllKinds() }
                .disabled(model.filter.includesAllKinds)
            Button("Only sources") { model.filter.selectOnlySources() }
                .disabled(model.filter.includesOnlySources)
            Divider()
            Toggle("Sources (no forks)", isOn: $model.filter.sources)
            Toggle("Forks", isOn: $model.filter.forks)
            Divider()
            Toggle("Public", isOn: $model.filter.publicRepositories)
            Toggle("Private", isOn: $model.filter.privateRepositories)
            Divider()
            Toggle("Archived", isOn: $model.filter.archived)
        } label: {
            Image(systemName: "line.3.horizontal.decrease.circle" + (isActive ? ".fill" : ""))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Filter")
        .accessibilityLabel("Filter")
    }
}

private struct TabButton: View {
    let title: LocalizedStringKey
    let tab: PanelView.Tab
    @Binding var selection: PanelView.Tab

    var body: some View {
        Button(title) { selection = tab }
            .buttonStyle(.plain)
            .font(.headline)
            .foregroundStyle(selection == tab ? .primary : .secondary)
            .accessibilityAddTraits(selection == tab ? .isSelected : [])
    }
}

private struct FooterView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        HStack(spacing: 12) {
            status
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Spacer()
            if model.isConnected {
                Button {
                    model.refreshNow()
                } label: {
                    if model.isRefreshing {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .disabled(model.isRefreshing)
                .keyboardShortcut("r")
                .help("Refresh")
                .accessibilityLabel("Refresh")
            }
            Button {
                openSettings()
                // Menu bar apps are not active, so the window would open behind others.
                // The cooperative `activate()` is not honored reliably in this case.
                DispatchQueue.main.async {
                    NSApp.activate(ignoringOtherApps: true)
                }
            } label: {
                Image(systemName: "gearshape")
            }
            .keyboardShortcut(",")
            .help("Settings")
            .accessibilityLabel("Settings")
            Button {
                NSApp.terminate(nil)
            } label: {
                Image(systemName: "power")
            }
            .keyboardShortcut("q")
            .help("Quit")
            .accessibilityLabel("Quit")
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 16)
        .frame(height: 40)
    }

    @ViewBuilder
    private var status: some View {
        if let error = model.lastError {
            Label(error, systemImage: "exclamationmark.triangle.fill")
                .symbolRenderingMode(.multicolor)
                .help(error)
        } else if let date = model.state.lastRefresh {
            Text("Updated at \(date.formatted(date: .omitted, time: .shortened))")
        } else if model.isRefreshing {
            Text("Loading …")
        }
    }
}
