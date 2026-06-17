import SwiftUI

/// Fields the user confirmed in the scan review, applied back to the add-bag form.
/// A nil field means "leave whatever the form already has."
struct ScannedFields {
    var roaster: String?
    var bean: String?
    var origin: String?
    var roast: RoastLevel?
    var process: ProcessMethod?
    var notes: [String]?
}

/// Confirmation step after OCR. Shows best-effort detected fields (pre-selected, toggleable) and
/// every recognized line as a chip the user can assign to Roaster / Bean / Origin. Nothing reaches
/// the form until "Add to bag".
struct ScanLabelReviewSheet: View {
    let scanned: ScannedLabel
    let imageData: Data?
    let onApply: (ScannedFields) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var roaster = ""
    @State private var bean = ""
    @State private var origin = ""
    @State private var roast: RoastLevel?
    @State private var process: ProcessMethod?
    @State private var notes: [String] = []
    @State private var hydrated = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    header
                    if scanned.lines.isEmpty {
                        emptyState
                    } else {
                        assignSection
                        detectedSection
                        recognizedSection
                    }
                }
                .padding(.horizontal, Theme.screenPadding)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .background(Theme.background.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) { bottomBar }
            .navigationTitle("Scan the label")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Scan the label")
                        .font(Theme.display(17, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                }
            }
            .task { hydrate() }
        }
    }

    // MARK: - Sections

    private var header: some View {
        HStack(spacing: 16) {
            if let imageData, let img = UIImage(data: imageData) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 72, height: 72)
                    .clipShape(.rect(cornerRadius: 14, style: .continuous))
            }
            Text(scanned.lines.isEmpty
                 ? "Couldn't read the label. Add the details manually."
                 : "Confirm what we read, then add it to the bag.")
                .font(Theme.body(15))
                .foregroundStyle(Theme.ink2)
        }
    }

    private var emptyState: some View {
        EmptyView()
    }

    private var assignSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Eyebrow("Identity", color: Theme.ink2)
            assignRow(label: "Roaster", value: roaster)
            assignRow(label: "Bean", value: bean)
            assignRow(label: "Origin", value: origin)
        }
    }

    private func assignRow(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Eyebrow(label, color: Theme.ink2)
            Text(value.isEmpty ? "Tap a line below to assign" : value)
                .font(Theme.body(17))
                .foregroundStyle(value.isEmpty ? Theme.ink2.opacity(0.7) : Theme.ink)
                .padding(.bottom, 6)
            HairRule(color: Theme.ink4)
        }
    }

    private var detectedSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            Eyebrow("Detected", color: Theme.ink2)

            VStack(alignment: .leading, spacing: 10) {
                Eyebrow("Roast", color: Theme.ink2)
                chipScroller(RoastLevel.allCases, id: \.self, selected: roast) { level in
                    roast = (roast == level) ? nil : level
                } title: { $0.displayName }
            }

            VStack(alignment: .leading, spacing: 10) {
                Eyebrow("Process", color: Theme.ink2)
                chipScroller(ProcessMethod.allCases, id: \.self, selected: process) { p in
                    process = (process == p) ? nil : p
                } title: { $0.displayName }
            }

            if !notes.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Eyebrow("Tasting notes", color: Theme.ink2)
                    FlowChips(notes) { note in
                        ReviewChip(title: note, selected: true, trailingSystemImage: "xmark") {
                            notes.removeAll { $0 == note }
                        }
                    }
                }
            }
        }
    }

    private var recognizedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow("Recognized text", color: Theme.ink2)
            Text("Tap a line to use it as the roaster, bean, or origin.")
                .font(Theme.body(12))
                .foregroundStyle(Theme.ink2)
            VStack(spacing: 8) {
                ForEach(Array(scanned.lines.enumerated()), id: \.offset) { _, line in
                    Menu {
                        Button("Use as Roaster") { roaster = line }
                        Button("Use as Bean") { bean = line }
                        Button("Use as Origin") { origin = line }
                    } label: {
                        HStack {
                            Text(line)
                                .font(Theme.body(15))
                                .foregroundStyle(Theme.ink)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            Image(systemName: "plus.circle")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Theme.accent)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Theme.card)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Theme.rule, lineWidth: 0.5)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            Button("Skip") { dismiss() }
                .buttonStyle(.outlinePill)
            Spacer()
            Button("Add to bag") {
                onApply(resolvedFields)
                dismiss()
            }
            .buttonStyle(.primaryPill)
        }
        .padding(.horizontal, Theme.screenPadding)
        .padding(.vertical, 12)
        .background(.bar)
    }

    // MARK: - Logic

    private func hydrate() {
        guard !hydrated else { return }
        hydrated = true
        origin = scanned.suggestedOrigin ?? ""
        roast = scanned.suggestedRoast
        process = scanned.suggestedProcess
        notes = scanned.suggestedNotes
    }

    private var resolvedFields: ScannedFields {
        func clean(_ s: String) -> String? {
            let t = s.trimmingCharacters(in: .whitespaces)
            return t.isEmpty ? nil : t
        }
        return ScannedFields(
            roaster: clean(roaster),
            bean: clean(bean),
            origin: clean(origin),
            roast: roast,
            process: process,
            notes: notes.isEmpty ? nil : notes
        )
    }

    // MARK: - Chip helpers

    private func chipScroller<T, ID: Hashable>(
        _ items: [T],
        id: KeyPath<T, ID>,
        selected: T?,
        onTap: @escaping (T) -> Void,
        title: @escaping (T) -> String
    ) -> some View where T: Equatable {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(items, id: id) { item in
                    ReviewChip(title: title(item), selected: selected == item) {
                        onTap(item)
                    }
                }
            }
        }
    }
}

/// Capsule chip matching the pill controls in `NewBagSheet`.
private struct ReviewChip: View {
    let title: String
    var selected: Bool
    var trailingSystemImage: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                    .font(Theme.body(14, weight: selected ? .semibold : .regular))
                if let trailingSystemImage {
                    Image(systemName: trailingSystemImage)
                        .font(.system(size: 11, weight: .semibold))
                }
            }
            .foregroundStyle(selected ? Color.white : Theme.ink)
            .padding(.vertical, 10)
            .padding(.horizontal, 16)
            .background(
                Capsule(style: .continuous)
                    .fill(selected ? Theme.accent : Theme.card)
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(selected ? Color.clear : Theme.rule, lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
    }
}

/// Minimal wrapping layout for note chips — reuses the shared `FlowLayout`.
private struct FlowChips<Content: View>: View {
    let items: [String]
    let content: (String) -> Content

    init(_ items: [String], @ViewBuilder content: @escaping (String) -> Content) {
        self.items = items
        self.content = content
    }

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(items, id: \.self) { content($0) }
        }
    }
}
