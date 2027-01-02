import SwiftUI
import TVCore

/// Picking the days Playback History narrows to (#11800): a month of day cells in a
/// system sheet. Days holding titles are marked; dragging across cells
/// picks or unpicks them, swiping the month title (or its chevrons) changes month,
/// and the choice is by day, so it survives moving between months. The panel edits a
/// draft: Done hands it back; dismissing the sheet cancels it.
struct HistoryCalendarView: View {
    /// Days holding titles, marked with a dot and the accent colour.
    let daysWithRecords: Set<Date>
    let onDone: (Set<Date>) -> Void
    let onCancel: () -> Void

    @State private var picked: Set<Date>
    /// The month on show, as its first day.
    @State private var month: Date
    #if !os(tvOS)
    @State private var drag: HistoryDayFilter.DragSelection?
    @State private var monthSwipeStepped = false
    #endif

    init(pickedDays: Set<Date>, daysWithRecords: Set<Date>,
         onDone: @escaping (Set<Date>) -> Void, onCancel: @escaping () -> Void) {
        // Normalize to local starts of day on open: days picked before a timezone
        // change are starts of day in the old zone, and would miss every cell here.
        let calendar = Calendar.current
        self.daysWithRecords = Set(daysWithRecords.map { calendar.startOfDay(for: $0) })
        self.onDone = onDone
        self.onCancel = onCancel
        let picked = Set(pickedDays.map { calendar.startOfDay(for: $0) })
        _picked = State(initialValue: picked)
        // Open on the newest picked day's month, else the current month.
        let anchor = picked.max() ?? Date()
        _month = State(initialValue: HistoryDayFilter.month(containing: anchor, offsetBy: 0) ?? anchor)
    }

    /// Cell sizes from the space the system presentation gives us: the sheet
    /// (detents on iPhone, 560x480 on iPad/Mac, full screen on Apple TV) owns
    /// the outer size, so cells just share the width and fit the height.
    private struct Metrics {
        var cellWidth: CGFloat
        var cellHeight: CGFloat
    }

    private func metrics(in size: CGSize) -> Metrics {
        #if os(tvOS)
        // Big cells and type for the remote, across the full screen.
        let cellWidth = (min(size.width, 1100) - 96 - 24) / 7
        return Metrics(cellWidth: cellWidth, cellHeight: 88)
        #else
        let cellWidth = (size.width - 36 - 24) / 7
        // Title, six rows and footer share the sheet height; never below 36.
        let cellHeight = min(56, max(36, (size.height - 150) / 6))
        return Metrics(cellWidth: cellWidth, cellHeight: cellHeight)
        #endif
    }

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 14) {
                titleRow
                dayGrid(metrics(in: geo.size))
                footer
                Spacer(minLength: 0)
            }
            .padding(18)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .accessibilityIdentifier("history.calendar")
        }
        #if os(tvOS)
        .padding(.horizontal, 48)
        // The remote's Back cancels the draft.
        .onExitCommand { onCancel() }
        #endif
    }

    /// The month and year, with chevrons either side. Swiping the title changes month
    /// too; the drag starts here, never on the cells, so it cannot fight picking days.
    private var titleRow: some View {
        HStack(spacing: 8) {
            Button { stepMonth(-1) } label: {
                Image(systemName: "chevron.left").font(.body.weight(.semibold))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.text("Previous Month"))
            .accessibilityIdentifier("history.calendar.previousMonth")
            Spacer()
            Text(month.formatted(Date.FormatStyle().year().month(.wide).locale(L10n.locale)))
                .font(.headline)
                .monospacedDigit()
            Spacer()
            Button { stepMonth(1) } label: {
                Image(systemName: "chevron.right").font(.body.weight(.semibold))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.text("Next Month"))
            .accessibilityIdentifier("history.calendar.nextMonth")
        }
        #if !os(tvOS)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 24)
                .onChanged { value in
                    guard !monthSwipeStepped, abs(value.translation.width) > 48,
                          abs(value.translation.width) > abs(value.translation.height) else { return }
                    monthSwipeStepped = true
                    stepMonth(value.translation.width < 0 ? 1 : -1)
                }
                .onEnded { _ in monthSwipeStepped = false }
        )
        #endif
    }

    private var cells: [Date?] { HistoryDayFilter.monthCells(containing: month) }

    /// Seven columns of day cells. Off Apple TV one drag picks across cells (the first
    /// cell decides pick or unpick); on Apple TV each cell is a focusable button the
    /// remote toggles, since there is no finger to drag.
    private func dayGrid(_ metrics: Metrics) -> some View {
        let columns = Array(repeating: GridItem(.fixed(metrics.cellWidth), spacing: 4), count: 7)
        return LazyVGrid(columns: columns, spacing: 4) {
            ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                if let day {
                    #if os(tvOS)
                    Button { toggle(day) } label: { dayCell(day, height: metrics.cellHeight) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("history.calendar.day")
                    #else
                    // Focusable and VoiceOver-actionable without a Button, whose
                    // tap would fight the grid's drag-to-pick gesture.
                    dayCell(day, height: metrics.cellHeight)
                        .focusable()
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { toggle(day) }
                        .accessibilityIdentifier("history.calendar.day")
                    #endif
                } else {
                    Color.clear.frame(height: metrics.cellHeight)
                }
            }
        }
        #if !os(tvOS)
        .coordinateSpace(name: "historyCalendarGrid")
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named("historyCalendarGrid"))
                .onChanged { value in
                    guard let day = day(at: value.location, metrics: metrics) else { return }
                    if drag == nil {
                        drag = HistoryDayFilter.DragSelection(startingOn: day, picked: picked)
                    }
                    drag?.visit(day, picked: &picked)
                }
                .onEnded { _ in drag = nil }
        )
        #endif
    }

    private func dayCell(_ day: Date, height cellHeight: CGFloat) -> some View {
        let isPicked = picked.contains(day)
        let hasRecords = daysWithRecords.contains(day)
        return VStack(spacing: 2) {
            Text(day.formatted(Date.FormatStyle().day().locale(L10n.locale)))
                .font(.body.weight(hasRecords || isPicked ? .bold : .regular))
                .monospacedDigit()
                .foregroundStyle(isPicked ? Brand.onAccent : hasRecords ? Brand.accent : .primary)
            Circle()
                .fill(hasRecords ? (isPicked ? Brand.onAccent : Brand.accent) : .clear)
                .frame(width: 5, height: 5)
        }
        .frame(maxWidth: .infinity)
        .frame(height: cellHeight)
        .background {
            if isPicked { Circle().fill(Brand.accent).frame(width: cellHeight - 6, height: cellHeight - 6) }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(day.formatted(Date.FormatStyle().year().month().day().locale(L10n.locale)))
        .accessibilityAddTraits(isPicked ? [.isSelected] : [])
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Button(L10n.text("Cancel")) { onCancel() }
                .controlButton()
                .accessibilityIdentifier("history.calendar.cancel")
            Button(L10n.text("Clear")) { picked.removeAll() }
                .controlButton()
                .disabled(picked.isEmpty)
                .accessibilityIdentifier("history.calendar.clear")
            Spacer()
            if !picked.isEmpty {
                Text(L10n.text("%lld days selected", picked.count))
                    .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
            }
            Button(L10n.text("Done")) { onDone(picked) }
                .controlButton(prominent: true)
                .accessibilityIdentifier("history.calendar.done")
        }
    }

    private func toggle(_ day: Date) {
        if picked.contains(day) { picked.remove(day) } else { picked.insert(day) }
    }

    private func stepMonth(_ offset: Int) {
        guard let next = HistoryDayFilter.month(containing: month, offsetBy: offset) else { return }
        withAnimation(.smooth(duration: 0.25)) { month = next }
    }

    #if !os(tvOS)
    /// The day under a point in the grid, from the grid's own size: cells are laid out
    /// in fixed columns and rows, so the point names its cell without collecting
    /// frames. Points in the gaps or on a blank cell pick nothing.
    private func day(at point: CGPoint, metrics: Metrics) -> Date? {
        let cellWidth = metrics.cellWidth
        let cellHeight = metrics.cellHeight
        let rows = (cells.count + 6) / 7
        let width = 7 * cellWidth + 6 * 4
        let height = CGFloat(rows) * cellHeight + CGFloat(max(rows - 1, 0)) * 4
        guard point.x >= 0, point.y >= 0, point.x < width, point.y < height else { return nil }
        let column = Int(point.x / (cellWidth + 4))
        let row = Int(point.y / (cellHeight + 4))
        // The 4pt gaps between cells pick nothing, so a drag threading a gap
        // does not claim the cell beside it.
        guard point.x - CGFloat(column) * (cellWidth + 4) < cellWidth,
              point.y - CGFloat(row) * (cellHeight + 4) < cellHeight else { return nil }
        let index = row * 7 + column
        guard cells.indices.contains(index) else { return nil }
        return cells[index]
    }
    #endif
}
