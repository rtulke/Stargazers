import StargazersCore
import SwiftUI

struct ProjectList: View {
    let rows: [ProjectRow]
    var search = ""

    var body: some View {
        if rows.isEmpty, !search.isEmpty {
            ContentUnavailableView.search(text: search)
                .frame(maxHeight: .infinity)
        } else if rows.isEmpty {
            ContentUnavailableView("No projects with stars yet", systemImage: "star")
                .frame(maxHeight: .infinity)
        } else {
            // A shared scale keeps the sparklines comparable between projects.
            let scale = rows.flatMap { $0.growth.buckets.map(\.gained) }.max() ?? 0
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { ProjectRowView(row: $0, scale: scale) }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
            }
        }
    }
}

private struct ProjectRowView: View {
    let row: ProjectRow
    let scale: Int
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    private var repository: Repository { row.repository }

    var body: some View {
        Button {
            openURL(repository.url)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(title)
                            .fontWeight(.medium)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        badges
                    }
                    details
                }
                Spacer(minLength: 0)
                Sparkline(values: row.growth.buckets.map(\.gained), scale: scale)
                    .frame(width: 72, height: 22)
                GrowthLabel(growth: row.growth)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: 56, alignment: .trailing)
            }
        }
        .buttonStyle(RowButtonStyle())
        .help(repository.nameWithOwner)
        .contextMenu {
            Button("Open on GitHub") { openURL(repository.url) }
            Button("Show Who Starred This") { openURL(repository.stargazersURL) }
            Button("Copy Link") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(repository.url.absoluteString, forType: .string)
            }
        }
    }

    private var title: String {
        repository.displayName(for: model.state.accountLogin)
    }

    @ViewBuilder
    private var badges: some View {
        Group {
            if repository.isPrivate { Image(systemName: "lock.fill").help("Private") }
            if repository.isFork { Image(systemName: "tuningfork").help("Fork") }
            if repository.isArchived { Image(systemName: "archivebox").help("Archived") }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }

    private var details: some View {
        HStack(spacing: 8) {
            HStack(spacing: 3) {
                Image(systemName: "star.fill").imageScale(.small)
                Text(repository.stars, format: .number).monospacedDigit()
            }
            if let language = repository.languageName {
                HStack(spacing: 4) {
                    Circle()
                        .fill(Color(hex: repository.languageColor) ?? .secondary)
                        .frame(width: 8, height: 8)
                    Text(language).lineLimit(1)
                }
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

/// Tiny bar chart without axes.
private struct Sparkline: View {
    let values: [Int]
    let scale: Int

    var body: some View {
        Canvas { context, size in
            let step = size.width / CGFloat(values.count)
            let width = max(step * 0.7, 1)
            for (index, value) in values.enumerated() {
                let isEmpty = value == 0 || scale == 0
                let height = isEmpty ? 1 : max(3, size.height * CGFloat(value) / CGFloat(scale))
                let bar = CGRect(
                    x: CGFloat(index) * step + (step - width) / 2, y: size.height - height,
                    width: width, height: height)
                context.fill(
                    Path(roundedRect: bar, cornerRadius: min(width / 2, 1.5)),
                    with: isEmpty ? .style(.quaternary) : .color(.accentColor))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Full-width row with the hover highlight known from system menus.
struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Row(configuration: configuration)
    }

    private struct Row: View {
        let configuration: Configuration
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .padding(.horizontal, 8)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    .primary.opacity(configuration.isPressed ? 0.12 : isHovered ? 0.07 : 0),
                    in: .rect(cornerRadius: 8)
                )
                .contentShape(.rect)
                .onHover { isHovered = $0 }
        }
    }
}

extension Color {
    /// Parses "#RRGGBB" as delivered by GitHub.
    init?(hex: String?) {
        guard let hex, hex.count == 7, let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        self.init(
            red: Double(value >> 16 & 0xFF) / 255,
            green: Double(value >> 8 & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255)
    }
}
