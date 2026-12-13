import Testing

@testable import SwiftTk

@MainActor
@Suite(.serialized)
struct StateTests {
    @Test func effectsFollowTheStatesTheyRead() {
        @State var a = 1
        @State var b = 10
        @State var usesB = false
        var results: [Int] = []
        let effect = Effect { results.append(usesB ? b : a) }

        b = 20
        Scheduler.flush()
        #expect(results == [1], "b was not read, so changing it has no effect")

        usesB = true
        Scheduler.flush()
        a = 5
        Scheduler.flush()
        #expect(results == [1, 20], "a is no longer read")
        withExtendedLifetime(effect) {}
    }

    @Test func changesAreCombinedAndEqualValuesIgnored() {
        @State var value = 0
        var runs = 0
        let effect = Effect { _ = value; runs += 1 }
        value = 1
        value = 2
        Scheduler.flush()
        #expect(runs == 2)
        value = 2
        Scheduler.flush()
        #expect(runs == 2)
        withExtendedLifetime(effect) {}
    }

    @Test func endlessChangesAreStopped() {
        var problems: [String] = []
        let previous = Diagnostics.handler
        Diagnostics.handler = { problems.append($0) }
        defer { Diagnostics.handler = previous }

        @State var value = 0
        let effect = Effect { value += 1 }
        Scheduler.flush()
        #expect(problems.count == 1)
        effect.pause()
        Scheduler.flush()
    }

    @Test func bindingsReachIntoValues() {
        struct Person { var name = "Ada"; var tags = ["math"] }
        @State var person = Person()
        $person.name.wrappedValue = "Grace"
        $person.tags[0].wrappedValue = "navy"
        #expect(person.name == "Grace")
        #expect(person.tags == ["navy"])
    }
}
