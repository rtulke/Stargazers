import StarWatcherCore
import SwiftUI

/// Content of the menu bar window.
struct PanelView: View {
    enum Tab: Hashable { case projects, activity }

    @Environment(AppModel.self) private var model
    @State var tab = Tab.projects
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
        .padding(.vertical, 8)

        switch tab {
        case .projects: ProjectList(rows: model.projectRows(now: now))
        case .activity: ActivityList(entries: model.activity(), now: now)
        }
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
