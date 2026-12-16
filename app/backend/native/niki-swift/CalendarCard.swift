import EventKit
import SwiftUI

struct CalendarCard: View {
    let close: () -> Void
    @State private var selected: Date
    @State private var calendar = EKEventStore()
    @State private var rows: [EventRow] = []
    @State private var status: Status = .loading

    private struct EventRow: Identifiable {
        let id: String
        let title: String
        let date: Date
        let allDay: Bool
    }

    private enum Status { case loading, ready, permission, unavailable }

    init(day: Date, close: @escaping () -> Void) {
        _selected = State(initialValue: day)
        self.close = close
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Calendario", systemImage: "calendar").font(.headline)
                Spacer()
                Button { selected = .now } label: { Text("Hoy") }
                    .buttonStyle(.plain)
                Button(action: close) { Image(systemName: "xmark") }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Cerrar calendario")
            }
            DatePicker("Fecha", selection: $selected, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .environment(\.locale, Locale(identifier: "es"))
                .frame(maxWidth: .infinity)
                .tint(.pink)
            Group {
                switch status {
                case .loading:
                    ProgressView().controlSize(.small)
                case .permission:
                    Text("Permití acceso a Calendarios en Ajustes del Sistema para ver tus eventos.")
                case .unavailable:
                    Text("El calendario de macOS no está disponible.")
                case .ready:
                    if rows.isEmpty {
                        Text("No hay eventos para este día.").foregroundStyle(.secondary)
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 9) {
                                ForEach(rows) { event in
                                    HStack(alignment: .firstTextBaseline) {
                                        (event.allDay ? Text("Todo el día") : Text(event.date, style: .time))
                                            .font(.caption.monospacedDigit()).foregroundStyle(.pink)
                                        Text(event.title).frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                }
                            }
                        }
                    }
                }
            }.font(.callout).frame(maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(16)
        .frame(width: 350, height: 390)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24))
        .task(id: selected) {
            guard Bundle.main.object(forInfoDictionaryKey: "NSCalendarsFullAccessUsageDescription") is String else {
                status = .unavailable
                return
            }
            do {
                let granted: Bool
                switch EKEventStore.authorizationStatus(for: .event) {
                case .fullAccess: granted = true
                case .denied, .restricted: granted = false
                default: granted = try await calendar.requestFullAccessToEvents()
                }
                guard !Task.isCancelled else { return }
                guard granted else { status = .permission; return }
                reload()
            } catch {
                if !Task.isCancelled { status = .unavailable }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in
            if status == .ready { reload() }
        }
    }

    private func reload() {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess,
              let day = Calendar.current.dateInterval(of: .day, for: selected) else { return }
        let predicate = calendar.predicateForEvents(withStart: day.start, end: day.end, calendars: nil)
        rows = calendar.events(matching: predicate)
            .sorted { $0.startDate < $1.startDate }
            .enumerated().map { index, event in
                EventRow(id: "\(index)-\(event.calendarItemIdentifier)", title: event.title ?? "Evento",
                         date: event.startDate, allDay: event.isAllDay)
            }
        status = .ready
    }
}
