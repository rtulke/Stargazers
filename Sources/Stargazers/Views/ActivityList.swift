import StargazersCore
import SwiftUI

/// Chronological feed of gained and lost stars, grouped by day.
struct ActivityList: View {
    let entries: [ActivityEntry]
    let now: Date
    var search = ""

    private var days: [(day: Date, entries: [ActivityEntry])] {
        Dictionary(grouping: entries) { Calendar.current.startOfDay(for: $0.date) }
            .map { (day: $0.key, entries: $0.value) }
            .sorted { $0.day > $1.day }
    }

    var body: some View {
        if entries.isEmpty, !search.isEmpty {
            ContentUnavailableView.search(text: search)
                .frame(maxHeight: .infinity)
        } else if entries.isEmpty {
            ContentUnavailableView("No activity yet", systemImage: "clock")
                .frame(maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(days, id: \.day) { group in
                        Text(title(for: group.day))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.top, 8)
                            .padding(.bottom, 2)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(group.entries) { ActivityRow(entry: $0) }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
            }
        }
    }

    private func title(for day: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .full
        formatter.timeStyle = .none
        formatter.doesRelativeDateFormatting = now.timeIntervalSince(day) < 2 * 86_400
        return formatter.string(from: day)
    }
}

private struct ActivityRow: View {
    let entry: ActivityEntry
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                avatar
                    .frame(width: 28, height: 28)
                    .clipShape(.circle)
                VStack(alignment: .leading, spacing: 2) {
                    title
                        .fontWeight(.medium)
                        .lineLimit(1)
                    Text(entry.repository.nameWithOwner)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 0)
                Text(entry.date, format: .dateTime.hour().minute())
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(RowButtonStyle())
    }

    @ViewBuilder
    private var avatar: some View {
        switch entry.kind {
        case .gained(let event):
            AsyncImage(url: event.avatarURL) { image in
                image.resizable()
            } placeholder: {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .foregroundStyle(.tertiary)
            }
        case .lost:
            Image(systemName: "star.slash.fill")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .foregroundStyle(.red)
                .background(.red.opacity(0.12))
        }
    }

    private var title: Text {
        switch entry.kind {
        case .gained(let event): Text(event.login)
        case .lost(let count): Text("Stars lost: \(count)")
        }
    }

    private func open() {
        switch entry.kind {
        case .gained(let event): openURL(URL(string: "https://github.com/")!.appending(path: event.login))
        case .lost: openURL(entry.repository.stargazersURL)
        }
    }
}
