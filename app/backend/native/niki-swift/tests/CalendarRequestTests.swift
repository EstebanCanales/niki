import Foundation

@main
struct CalendarRequestTests {
    static func main() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 1_800_012_345)
        let day = calendar.startOfDay(for: now)
        precondition(CalendarRequest.date(for: "Muéstrame el calendario", now: now, calendar: calendar) == day)
        precondition(CalendarRequest.date(for: "Niki, mostrame mi agenda de mañana.", now: now, calendar: calendar) ==
                     calendar.date(byAdding: .day, value: 1, to: day))
        precondition(CalendarRequest.date(for: "¿Qué tengo ayer?", now: now, calendar: calendar) ==
                     calendar.date(byAdding: .day, value: -1, to: day))
        precondition(CalendarRequest.date(for: "Cómo agrego un evento al calendario") == nil)
        precondition(CalendarRequest.date(for: "Borrá lo de mañana de mi calendario") == nil)
        print("Calendar requests: Spanish phrases, dates and read-only routing passed")
    }
}
