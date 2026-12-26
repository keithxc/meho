import SwiftUI

struct MehoPopoverOption<Value: Hashable>: Identifiable {
    let value: Value
    let title: String
    let subtitle: String?
    let icon: MehoIcon?

    var id: Value { value }

    init(value: Value, title: String, subtitle: String? = nil, icon: MehoIcon? = nil) {
        self.value = value
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
    }
}

/// Silex-style concentric anchored option popover:
/// 100% opaque elevated 18pt card, crisp 1px rim, compact header + divider,
/// 8pt body inset with concentric 10pt inner option pills and accent border + checkmark.
struct MehoAnchoredPicker<Value: Hashable, Trigger: View>: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.mehoMetrics) private var metrics
    let title: String
    let note: String?
    let options: [MehoPopoverOption<Value>]
    let selection: Value
    let onSelect: (Value) -> Void
    let trigger: () -> Trigger

    @State private var isPresented = false

    init(
        title: String,
        note: String? = nil,
        options: [MehoPopoverOption<Value>],
        selection: Value,
        onSelect: @escaping (Value) -> Void,
        @ViewBuilder trigger: @escaping () -> Trigger
    ) {
        self.title = title
        self.note = note
        self.options = options
        self.selection = selection
        self.onSelect = onSelect
        self.trigger = trigger
    }

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            trigger()
        }
        .buttonStyle(.plain)
        .popover(isPresented: $isPresented, attachmentAnchor: .rect(.bounds), arrowEdge: .top) {
            popoverCard
                .presentationCompactAdaptation(.popover)
        }
    }

    private var hasSubtitles: Bool {
        options.contains { $0.subtitle != nil }
    }

    private var popoverCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 14)
            .frame(height: 36)

            Rectangle()
                .fill(MehoTheme.divider(scheme))
                .frame(height: 1)

            if let note, !note.isEmpty {
                Text(note)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                Rectangle()
                    .fill(MehoTheme.divider(scheme))
                    .frame(height: 1)
            }

            Group {
                if options.count > 6 {
                    ScrollView {
                        VStack(spacing: 4) {
                            ForEach(options) { option in
                                optionRow(option)
                            }
                        }
                        .padding(8)
                    }
                    .frame(maxHeight: min(380, max(220, metrics.windowSize.height * 0.58)))
                } else {
                    VStack(spacing: 4) {
                        ForEach(options) { option in
                            optionRow(option)
                        }
                    }
                    .padding(8)
                }
            }
        }
        .frame(width: min(hasSubtitles ? 312 : 244, max(220, metrics.windowSize.width - 28)))
        .background(MehoTheme.popoverSurface(scheme))
        .clipShape(RoundedRectangle(cornerRadius: MehoTheme.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: MehoTheme.cardRadius, style: .continuous)
                .strokeBorder(MehoTheme.hairlineRim(scheme), lineWidth: 1)
        )
    }

    private func optionRow(_ option: MehoPopoverOption<Value>) -> some View {
        let selected = option.value == selection
        let fillOpacity = scheme == .dark ? 0.20 : 0.13

        return Button {
            onSelect(option.value)
            isPresented = false
        } label: {
            HStack(spacing: 10) {
                if let icon = option.icon {
                    LucideIconView(icon: icon, size: 15, strokeWidth: 1.8)
                        .foregroundStyle(selected ? MehoTheme.accent : .secondary)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.title)
                        .font(.system(size: 14, weight: selected ? .semibold : .regular))
                        .foregroundStyle(.primary)
                    if let subtitle = option.subtitle {
                        Text(subtitle)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 8)
                if selected {
                    LucideIconView(icon: .check, size: 14, strokeWidth: 2.0)
                        .foregroundStyle(MehoTheme.accent)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: MehoTheme.pillRadius, style: .continuous)
                    .fill(selected ? MehoTheme.accent.opacity(fillOpacity) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: MehoTheme.pillRadius, style: .continuous)
                    .strokeBorder(
                        selected ? MehoTheme.accent.opacity(0.82) : Color.clear,
                        lineWidth: 1.25
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
