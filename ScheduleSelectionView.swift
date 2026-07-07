import SwiftUI

struct ScheduleSelectionView: View {
    @EnvironmentObject var studyScheduleManager: StudyScheduleManager
    @State private var showingEditor = false
    @State private var editingBlock: StudyScheduleBlock?

    private var enabledCount: Int {
        studyScheduleManager.enabledBlocks.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header

                if studyScheduleManager.blocks.isEmpty {
                    emptyState
                } else {
                    scheduleList
                }

                Button {
                    showingEditor = true
                } label: {
                    Label("Add Focus Period", systemImage: "plus.circle.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)

                templateSection
            }
        }
        .sheet(isPresented: $showingEditor) {
            ScheduleBlockEditorView(block: nil) { block in
                studyScheduleManager.addBlock(block)
            }
        }
        .sheet(item: $editingBlock) { block in
            ScheduleBlockEditorView(block: block) { updatedBlock in
                studyScheduleManager.updateBlock(updatedBlock)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "calendar.badge.clock")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.accent)
                    .frame(width: 44, height: 44)
                    .background {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.accentColor.opacity(0.14))
                    }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Automatic Focus Periods")
                        .font(.title3.weight(.bold))

                    Text("Start blocking on a repeating schedule.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 8) {
                ScheduleSummaryPill(
                    title: "\(studyScheduleManager.blocks.count)",
                    subtitle: studyScheduleManager.blocks.count == 1 ? "period" : "periods",
                    color: .accentColor
                )

                ScheduleSummaryPill(
                    title: "\(enabledCount)",
                    subtitle: enabledCount == 1 ? "active" : "active",
                    color: enabledCount == 0 ? .secondary : .green
                )
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("No focus periods yet", systemImage: "calendar")
                .font(.headline)

            Text("Add one manually or choose a quick template below. Focus periods repeat automatically on the selected days.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var scheduleList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your Periods")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            VStack(spacing: 10) {
                ForEach(studyScheduleManager.blocks) { block in
                    ScheduleBlockRow(block: block) {
                        studyScheduleManager.toggleBlock(block)
                    } editAction: {
                        editingBlock = block
                    } deleteAction: {
                        studyScheduleManager.deleteBlock(block)
                    }
                }
            }
        }
    }

    private var templateSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Quick Start")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            VStack(spacing: 8) {
                ForEach(studyScheduleManager.templates) { template in
                    Button {
                        studyScheduleManager.addTemplate(template)
                    } label: {
                        TemplateRow(template: template)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct ScheduleSummaryPill: View {
    let title: String
    let subtitle: String
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.subheadline.weight(.bold))

            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(color.opacity(0.12), in: Capsule())
        .foregroundStyle(color)
    }
}

private struct ScheduleBlockRow: View {
    let block: StudyScheduleBlock
    let toggleAction: () -> Void
    let editAction: () -> Void
    let deleteAction: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Button(action: toggleAction) {
                    Image(systemName: block.isEnabled ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(block.isEnabled ? Color.green : Color.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(block.isEnabled ? "Disable focus period" : "Enable focus period")

                VStack(alignment: .leading, spacing: 3) {
                    Text(block.title)
                        .font(.headline)
                        .foregroundStyle(.primary)

                    Text(block.isEnabled ? "Enabled" : "Paused")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(block.isEnabled ? .green : .secondary)
                }

                Spacer()

                Menu {
                    Button(action: editAction) {
                        Label("Edit", systemImage: "pencil")
                    }

                    Button(role: .destructive, action: deleteAction) {
                        Label("Delete", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel("Focus period options")
            }

            HStack(spacing: 8) {
                ScheduleInfoBadge(systemImage: "calendar", text: block.formattedWeekdays)
                ScheduleInfoBadge(systemImage: "clock", text: "\(StudyScheduleBlock.formattedTime(block.startMinute))-\(StudyScheduleBlock.formattedTime(block.endMinute))")
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(block.isEnabled ? Color.green.opacity(0.22) : Color.secondary.opacity(0.14), lineWidth: 1)
        }
    }
}

private struct ScheduleInfoBadge: View {
    let systemImage: String
    let text: String

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(.background.opacity(0.65), in: Capsule())
    }
}

private struct TemplateRow: View {
    let template: StudyScheduleTemplate

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "plus")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.accent)
                .frame(width: 30, height: 30)
                .background {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.accentColor.opacity(0.14))
                }

            VStack(alignment: .leading, spacing: 2) {
                Text(template.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Text(template.block.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(.tertiary)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct ScheduleBlockEditorView: View {
    @Environment(\.dismiss) private var dismiss

    let originalBlock: StudyScheduleBlock?
    let saveAction: (StudyScheduleBlock) -> Void

    @State private var title: String
    @State private var selectedWeekdays: Set<Int>
    @State private var startDate: Date
    @State private var endDate: Date
    @State private var isEnabled: Bool

    private let weekdays = [2, 3, 4, 5, 6, 7, 1]

    init(block: StudyScheduleBlock?, saveAction: @escaping (StudyScheduleBlock) -> Void) {
        originalBlock = block
        self.saveAction = saveAction

        _title = State(initialValue: block?.title ?? "Study block")
        _selectedWeekdays = State(initialValue: block?.weekdays ?? [2, 3, 4, 5, 6])
        _startDate = State(initialValue: Self.date(forMinuteOfDay: block?.startMinute ?? 18 * 60))
        _endDate = State(initialValue: Self.date(forMinuteOfDay: block?.endMinute ?? 20 * 60))
        _isEnabled = State(initialValue: block?.isEnabled ?? true)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    editorHeader
                    nameSection
                    daysSection
                    timeSection
                    enabledSection
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(originalBlock == nil ? "Add Focus Period" : "Edit Focus Period")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                    }
                    .disabled(!canSave)
                }
            }
        }
    }

    private var editorHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Choose when Study Blocker should turn on automatically.")
                .font(.subheadline.weight(.semibold))

            Text("The same selected apps will be blocked during each focus period.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var nameSection: some View {
        EditorCard(title: "Name", systemImage: "textformat") {
            TextField("Focus period name", text: $title)
                .textFieldStyle(.roundedBorder)
        }
    }

    private var daysSection: some View {
        EditorCard(title: "Days", systemImage: "calendar") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(weekdays, id: \.self) { weekday in
                    Button {
                        toggleWeekday(weekday)
                    } label: {
                        Text(StudyScheduleBlock.shortWeekdayName(weekday))
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(selectedWeekdays.contains(weekday) ? Color.accentColor : Color.secondary.opacity(0.14))
                            .foregroundStyle(selectedWeekdays.contains(weekday) ? .white : .primary)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }

            if selectedWeekdays.isEmpty {
                Text("Select at least one day.")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    private var timeSection: some View {
        EditorCard(title: "Time", systemImage: "clock") {
            DatePicker("Starts", selection: $startDate, displayedComponents: .hourAndMinute)
            DatePicker("Ends", selection: $endDate, displayedComponents: .hourAndMinute)

            Text(timeSummary)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var enabledSection: some View {
        EditorCard(title: "Status", systemImage: "power") {
            Toggle("Enable this focus period", isOn: $isEnabled)
        }
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !selectedWeekdays.isEmpty &&
        minuteOfDay(from: startDate) != minuteOfDay(from: endDate)
    }

    private var timeSummary: String {
        if minuteOfDay(from: startDate) < minuteOfDay(from: endDate) {
            return "Blocks from \(startDate.formatted(date: .omitted, time: .shortened)) to \(endDate.formatted(date: .omitted, time: .shortened))."
        }

        return "This focus period continues past midnight."
    }

    private func toggleWeekday(_ weekday: Int) {
        if selectedWeekdays.contains(weekday) {
            selectedWeekdays.remove(weekday)
        } else {
            selectedWeekdays.insert(weekday)
        }
    }

    private func save() {
        let block = StudyScheduleBlock(
            id: originalBlock?.id ?? UUID(),
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            weekdays: selectedWeekdays,
            startMinute: minuteOfDay(from: startDate),
            endMinute: minuteOfDay(from: endDate),
            isEnabled: isEnabled
        )

        saveAction(block)
        dismiss()
    }

    private func minuteOfDay(from date: Date) -> Int {
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    private static func date(forMinuteOfDay minuteOfDay: Int) -> Date {
        Calendar.current.date(from: DateComponents(hour: minuteOfDay / 60, minute: minuteOfDay % 60)) ?? .now
    }
}

private struct EditorCard<Content: View>: View {
    let title: String
    let systemImage: String
    let content: Content

    init(title: String, systemImage: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

#Preview {
    ScheduleSelectionView()
        .environmentObject(StudyScheduleManager())
}
