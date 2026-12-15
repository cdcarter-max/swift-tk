import Testing

@testable import SwiftTk

@MainActor
@Suite(.serialized)
struct FoundationTests {
    private static let english = Locale(identifier: "en_US")

    private func type(_ field: TextField, _ text: String) {
        _ = field.tkRun("delete", 0, "end")
        _ = field.tkRun("insert", 0, text)
        settle()
    }

    private func leave(_ field: TextField) { field.sendEvent("<FocusOut>") }

    // MARK: Format styles

    @Test func fieldsUseFormatStyles() {
        @State var price = Decimal(1234.5)
        let field = TextField(value: $price, format: .currency(code: "USD").locale(Self.english))
        withWindow({ field }) { _ in
            #expect(field.tkRun("get").string == "$1,234.50")
            type(field, "$2,000.25")
            #expect(price == Decimal(string: "2000.25"))
            #expect(field.isValid)
            type(field, "lots")
            #expect(!field.isValid)
            #expect(price == Decimal(string: "2000.25"))
            leave(field)
            #expect(field.isValid)
            #expect(field.tkRun("get").string == "$2,000.25")
        }
    }

    @Test func optionalFieldsCanBeEmpty() {
        @State var number: Double?
        let field = TextField(value: $number, format: .number.locale(Self.english))
        withWindow({ field }) { _ in
            #expect(field.tkRun("get").string == "")
            type(field, "1.5")
            #expect(number == 1.5)
            // This replaces the text, so the field is empty for a moment.
            type(field, "-")
            #expect(field.tkRun("get").string == "-")
            #expect(!field.isValid)
            type(field, "")
            #expect(number == nil)
            #expect(field.isValid)
            number = 1000
            settle()
            #expect(field.tkRun("get").string == "1,000")
        }
    }

    @Test func datesCanBeEdited() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        @State var date = calendar.date(from: DateComponents(year: 2026, month: 3, day: 4))!
        let format = Date.FormatStyle(
            date: .numeric, time: .omitted, locale: Self.english, calendar: calendar, timeZone: calendar.timeZone)
        let field = TextField(value: $date, format: format)
        withWindow({ field }) { _ in
            #expect(field.tkRun("get").string == "3/4/2026")
            type(field, "12/25/2026")
            #expect(calendar.dateComponents([.year, .month, .day], from: date) == DateComponents(year: 2026, month: 12, day: 25))
        }
    }

    // MARK: Storage

    private func withStore(_ body: (UserDefaults) -> Void) {
        let name = "swifttk-tests-\(UUID().uuidString)"
        let store = UserDefaults(suiteName: name)!
        defer { store.removePersistentDomain(forName: name) }
        body(store)
    }

    private struct Size: Codable, Equatable { var width = 1, height = 2 }
    private enum Mode: String, Codable { case light, dark }

    @Test func valuesAreStored() {
        func check<Value: Codable & Equatable>(_ initial: Value, _ new: Value, in store: UserDefaults) {
            let key = "\(Value.self)"
            let first = AppStorage(wrappedValue: initial, key, store: store)
            #expect(first.wrappedValue == initial)
            first.wrappedValue = new
            #expect(first.wrappedValue == new)
            #expect(AppStorage(wrappedValue: initial, key, store: store).wrappedValue == new)
        }
        withStore { store in
            check(false, true, in: store)
            check(1, 2, in: store)
            check(1.5, 2, in: store)
            check("a", "b", in: store)
            check(Data([1]), Data([2]), in: store)
            check(["a"], ["b", "c"], in: store)
            check(Size(), Size(width: 5, height: 6), in: store)
            check(Mode.light, .dark, in: store)
            check(Optional("a"), nil, in: store)
            check(String?.none, "a", in: store)
            check(URL(string: "https://a.com")!, URL(string: "https://b.com")!, in: store)
            #expect(store.string(forKey: "String") == "b", "other tools can read simple values")
            // A value of another type doesn't count.
            #expect(AppStorage(wrappedValue: 7, "String", store: store).wrappedValue == 7)
        }
    }

    @Test func storedValuesUpdateWidgets() {
        withStore { store in
            @AppStorage("name", store: store) var name = "Ada"
            @AppStorage("name", store: store) var sameName = "Ada"
            let label = Label(name)
            let field = TextField($sameName)
            withWindow({ label; field }) { _ in
                #expect(label.text == "Ada")
                type(field, "Grace")
                #expect(label.text == "Grace")
                #expect(name == "Grace")
            }
        }
    }

    // MARK: Errors and URLs

    @Test func errorsExplainThemselves() {
        struct Failure: LocalizedError {
            var errorDescription: String? { "It failed." }
            var recoverySuggestion: String? { "Try again." }
        }
        let texts = Dialog.texts(for: Failure())
        #expect(texts.message == "It failed.")
        #expect(texts.detail == "Try again.")
        #expect((TkError.invalidImage("no data") as any Error).localizedDescription.contains("no data"))
    }

    @Test func onlyWholeURLsOpen() {
        #expect(!Desktop.open(URL(string: "-a")!))
    }
}
