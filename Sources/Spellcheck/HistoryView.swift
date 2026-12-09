import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Which entry the history window shows. The menu bar's recent corrections set it.
@MainActor
final class HistoryNavigator: ObservableObject {
    static let shared = HistoryNavigator()
    @Published var selection: History.Entry.ID?
}

struct LiveHistoryView: View {
    @ObservedObject private var history = History.shared
    @ObservedObject private var navigator = HistoryNavigator.shared
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        HistoryView(
            entries: history.entries,
            selection: $navigator.selection,
            hotKeyLabel: settings.hotKey.label,
            keepsHistory: settings.keepHistory,
            onDelete: history.remove
        )
    }
}

/// The app's main window: every correction, newest first, grouped by day.
struct HistoryView: View {
    static let contentSize = NSSize(width: 800, height: 520)
    static let minimumSize = NSSize(width: 640, height: 380)

    let entries: [History.Entry]
    @Binding var selection: History.Entry.ID?
    var hotKeyLabel: String
    var keepsHistory = true
    let onDelete: (History.Entry.ID) -> Void
    @State private var query = ""

    private var filtered: [History.Entry] {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !search.isEmpty else { return entries }
        return entries.filter {
            $0.original.localizedCaseInsensitiveContains(search)
                || $0.corrected.localizedCaseInsensitiveContains(search)
                || ($0.app?.localizedCaseInsensitiveContains(search) ?? false)
        }
    }

    var body: some View {
        let results = filtered
        let selected = results.first { $0.id == selection }
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(HistoryDay.group(results)) { day in
                    Section(day.title) {
                        ForEach(day.entries) { entry in
                            HistoryRow(entry: entry)
                                .tag(entry.id)
                                .contextMenu { menu(for: entry) }
                        }
                    }
                }
            }
            .onDeleteCommand { if let selection { delete(selection) } }
            .overlay {
                if results.isEmpty, !entries.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !keepsHistory {
                    Label("기록 남기기가 꺼져 있어 앱을 끄면 지워집니다.", systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                }
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 360)
        } detail: {
            Group {
                if let selected {
                    HistoryDetail(entry: selected, onDelete: { delete(selected.id) })
                        .id(selected.id)
                } else if entries.isEmpty {
                    ContentUnavailableView {
                        Label("아직 고친 글이 없습니다", systemImage: "text.badge.checkmark")
                    } description: {
                        Text("다른 앱에서 글을 선택하고 \(hotKeyLabel)를 누르면 고친 내용이 여기에 남습니다.")
                    }
                } else {
                    ContentUnavailableView("왼쪽에서 기록을 고르세요", systemImage: "sidebar.left")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .textBackgroundColor))
        }
        .searchable(text: $query, placement: .sidebar, prompt: "검색")
        .onAppear {
            if selection == nil { selection = results.first?.id }
        }
        .onChange(of: entries) { _, entries in
            if let selection, !entries.contains(where: { $0.id == selection }) {
                self.selection = entries.first?.id
            }
        }
    }

    @ViewBuilder private func menu(for entry: History.Entry) -> some View {
        Button("고친 글 복사") { _ = Clipboard.put(entry.corrected) }
        Button("원문 복사") { _ = Clipboard.put(entry.original) }
        Divider()
        Button("삭제", role: .destructive) { delete(entry.id) }
    }

    /// Deletes an entry and selects the one below it, or above it at the end of the list.
    private func delete(_ id: History.Entry.ID) {
        let list = filtered
        var next: History.Entry.ID?
        if let index = list.firstIndex(where: { $0.id == id }) {
            if list.indices.contains(index + 1) {
                next = list[index + 1].id
            } else if index > 0 {
                next = list[index - 1].id
            }
        }
        onDelete(id)
        if selection == id { selection = next }
    }
}

/// Entries that fall on one calendar day, titled the way Notes and Mail do.
struct HistoryDay: Identifiable {
    let id: Date
    let title: String
    let entries: [History.Entry]

    static let locale = Locale(identifier: "ko_KR")

    static func group(_ entries: [History.Entry], calendar: Calendar = .current, now: Date = .now) -> [HistoryDay] {
        var days: [HistoryDay] = []
        for entry in entries {
            let start = calendar.startOfDay(for: entry.date)
            if let last = days.last, last.id == start {
                days[days.count - 1] = HistoryDay(id: start, title: last.title, entries: last.entries + [entry])
            } else {
                days.append(HistoryDay(id: start, title: title(for: start, calendar: calendar, now: now), entries: [entry]))
            }
        }
        return days
    }

    static func title(for day: Date, calendar: Calendar, now: Date) -> String {
        if calendar.isDate(day, inSameDayAs: now) { return "오늘" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(day, inSameDayAs: yesterday) { return "어제" }
        if calendar.isDate(day, equalTo: now, toGranularity: .year) {
            return day.formatted(.dateTime.month().day().weekday(.wide).locale(locale))
        }
        return day.formatted(.dateTime.year().month().day().locale(locale))
    }
}

/// The red of the pen circle in the app icon. Whatever the correction touched is marked in it.
enum Pen {
    static let red = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 1.00, green: 0.45, blue: 0.40, alpha: 1)
            : NSColor(srgbRed: 0.80, green: 0.16, blue: 0.12, alpha: 1)
    })

    /// The corrected text with every changed span in pen red.
    static func marked(_ pieces: [Diff.Piece]) -> AttributedString {
        var text = AttributedString()
        for piece in pieces {
            switch piece {
            case .same(let same):
                text += AttributedString(same)
            case .change(let change):
                guard !change.new.isEmpty else { continue }
                var span = AttributedString(change.new)
                span.swiftUI.foregroundColor = red
                span.swiftUI.backgroundColor = red.opacity(0.1)
                text += span
            }
        }
        return text
    }
}

/// The icon of the app a correction was made in.
@MainActor
enum AppIcon {
    private static var cache: [String: NSImage] = [:]
    private static let generic = NSWorkspace.shared.icon(for: .application)

    static func image(for entry: History.Entry) -> NSImage {
        let key = entry.bundleID ?? entry.app ?? ""
        if let cached = cache[key] { return cached }
        var url = entry.bundleID.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
        if url == nil, let name = entry.app {
            // Entries from older versions only kept the app's name.
            url = NSWorkspace.shared.runningApplications.first { $0.localizedName == name }?.bundleURL
        }
        let icon = url.map { NSWorkspace.shared.icon(forFile: $0.path) } ?? generic
        cache[key] = icon
        return icon
    }
}

private struct AppIconView: View {
    let entry: History.Entry
    let size: CGFloat

    var body: some View {
        Image(nsImage: AppIcon.image(for: entry))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

private struct HistoryRow: View {
    let entry: History.Entry

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(entry.corrected.split(whereSeparator: \.isNewline).first.map(String.init) ?? entry.corrected)
                .lineLimit(1)
            HStack(spacing: 5) {
                AppIconView(entry: entry, size: 14)
                Text(entry.app ?? "알 수 없는 앱")
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(entry.date.formatted(.dateTime.hour().minute().locale(HistoryDay.locale)))
                    .monospacedDigit()
                    .fixedSize()
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 3)
    }
}

/// One correction, laid out like a page: where and when, the corrected text with the
/// changes in pen red, then each change on its own line.
private struct HistoryDetail: View {
    let entry: History.Entry
    let onDelete: () -> Void
    @State private var copied: String?

    var body: some View {
        let pieces = Diff.pieces(from: entry.original, to: entry.corrected)
        let changes = pieces?.compactMap { piece -> Diff.Change? in
            if case .change(let change) = piece { change } else { nil }
        }
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    AppIconView(entry: entry, size: 16)
                    if let app = entry.app {
                        Text(app).foregroundStyle(.primary)
                    }
                    Text(entry.date.formatted(
                        .dateTime.month().day().weekday(.abbreviated).hour().minute().locale(HistoryDay.locale)))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 12)
                    HStack(spacing: 14) {
                        Button {
                            _ = Clipboard.put(entry.corrected)
                            copied = "corrected"
                        } label: {
                            Image(systemName: copied == "corrected" ? "checkmark" : "doc.on.doc")
                                .frame(width: 18)
                        }
                        .help("고친 글 복사")
                        .accessibilityLabel("고친 글 복사")
                        Button(action: onDelete) {
                            Image(systemName: "trash")
                        }
                        .help("이 기록 삭제")
                        .accessibilityLabel("삭제")
                    }
                    .buttonStyle(.borderless)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                }
                .font(.callout)
                .frame(height: HistoryDetail.headerHeight)

                Text(pieces.map(Pen.marked) ?? AttributedString(entry.corrected))
                    .font(.title2)
                    .lineSpacing(6)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 14)

                VStack(alignment: .leading, spacing: 10) {
                    Text(changes.map { $0.isEmpty ? "고친 곳" : "고친 곳 \($0.count)" } ?? "고친 곳")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.secondary)
                    if let changes, !changes.isEmpty {
                        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 8) {
                            ForEach(changes.indices, id: \.self) { index in
                                ChangeRow(change: changes[index])
                            }
                        }
                        .textSelection(.enabled)
                    } else {
                        Text(changes == nil ? "글이 길어 고친 곳을 따로 표시하지 않았습니다." : "줄바꿈이나 띄어쓰기만 바뀌었습니다.")
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 32)

                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("원문")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(copied == "original" ? "복사함" : "원문 복사") {
                            _ = Clipboard.put(entry.original)
                            copied = "original"
                        }
                        .buttonStyle(.link)
                        .font(.callout)
                    }
                    Text(entry.original)
                        .lineSpacing(4)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 32)
            }
            .frame(maxWidth: 600, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, HistoryDetail.margin)
            .padding(.top, HistoryDetail.top)
            .padding(.bottom, 24)
        }
        .task(id: copied) {
            guard copied != nil else { return }
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { copied = nil }
        }
    }

    /// The page's left and right margin.
    static let margin: CGFloat = 20
    /// The first row lines up with the sidebar's search field: same top, same height.
    static let top: CGFloat = 0
    static let headerHeight: CGFloat = 28
}

private struct ChangeRow: View {
    let change: Diff.Change

    var body: some View {
        GridRow {
            Group {
                if change.old.isEmpty {
                    Text("추가").foregroundStyle(.tertiary)
                } else {
                    Text(change.old)
                        .strikethrough(color: Pen.red)
                        .foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            Image(systemName: "arrow.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .accessibilityLabel("에서")

            Group {
                if change.new.isEmpty {
                    Text("지움").foregroundStyle(.tertiary)
                } else {
                    Text(change.new).foregroundStyle(Pen.red)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
