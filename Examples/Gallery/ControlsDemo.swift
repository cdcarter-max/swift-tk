import SwiftTk

struct ControlsDemo: Component {
    enum Flavor: String, CaseIterable { case vanilla, chocolate, strawberry }

    @State var isOn = true
    @State var flavor = Flavor.vanilla
    @State var amount = 0.4
    @State var scoops = 2
    @State var topping = "Sprinkles"

    var body: Widget {
        HStack(alignment: .top, spacing: 16) {
            GroupBox("Choices") {
                Checkbox("With ice cream", isOn: $isOn)
                RadioGroup(selection: $flavor, options: Flavor.allCases) { $0.rawValue.capitalized }
                    .enabled(isOn)
                Picker(selection: $flavor, options: Flavor.allCases) { $0.rawValue.capitalized }
                    .enabled(isOn)
                ComboBox($topping, suggestions: ["Sprinkles", "Nuts", "Caramel"])
                Stepper($scoops, in: 1...5)
            }
            .expand(.horizontal)

            GroupBox("Values") {
                Slider($amount)
                ProgressBar(value: amount)
                ProgressBar()
                Divider()
                Label(summary).set(\.wrapWidth, to: 260)
                MenuButton("Actions") {
                    MenuItem("Reset") { (flavor, amount, scoops) = (.vanilla, 0.4, 2) }
                    MenuItem("Surprise Me") { flavor = Flavor.allCases.randomElement()! }
                }
                Button("Show Message") { Dialog.alert("Enjoy!", detail: summary) }
            }
            .expand(.horizontal)
        }
    }

    var summary: String {
        guard isOn else { return "No ice cream today." }
        let noun = scoops == 1 ? "scoop" : "scoops"
        return "\(scoops) \(noun) of \(flavor.rawValue) with \(topping.lowercased()), \(Int(amount * 100))% melted."
    }
}
