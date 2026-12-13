import SwiftTk

extension WidgetStyle {
    static let danger = WidgetStyle()
        .foreground(.white)
        .background(.red)
        .background(Color(hex: 0xB3261E), when: .pressed)
        .background(Color(hex: 0xFF6B60), when: .hover)
        .font(.body.bold())
        .padding(horizontal: 14, vertical: 6)

    /// A button drawn from an image, so it looks the same in every theme.
    static let pill = WidgetStyle()
        .foreground(.white)
        .layout {
            StyleElement(image: pillImage(.indigo), states: [(.pressed, pillImage(.purple))], border: 13) {
                StyleElement("Button.label")
            }
        }

    private static func pillImage(_ color: Color) -> Image {
        Image(width: 28, height: 28) { x, y in
            let dx = Double(x) - 13.5, dy = Double(y) - 13.5
            return dx * dx + dy * dy <= 14 * 14 ? color : nil
        }
    }
}

extension Theme {
    static let midnight = Theme.define(
        "midnight", basedOn: .clam,
        styles: [
            (.all, WidgetStyle()
                .background(Color(hex: 0x1E1E2E)).foreground(Color(hex: 0xE4E4F0))
                .fieldBackground(Color(hex: 0x2A2A3C)).borderColor(Color(hex: 0x44445A))
                .option("-selectbackground", Color.indigo)
                .option("-troughcolor", Color(hex: 0x15151F)).option("-insertcolor", Color.white)
                .option("-lightcolor", Color(hex: 0x33334A)).option("-darkcolor", Color(hex: 0x33334A))),
            (.button, WidgetStyle()
                .background(Color(hex: 0x3A3A55)).background(Color(hex: 0x4C4C70), when: .hover)),
            (.table, WidgetStyle()
                .background(Color(hex: 0x2A2A3C)).rowHeight(26)
                .part(.heading, WidgetStyle().background(Color(hex: 0x3A3A55)))),
            (.progressBar, WidgetStyle().background(.teal)),
        ])
}

struct StyleDemo: Component {
    @State var theme = Theme.current
    @State var name = "Ada"
    @State var isOn = true
    @State var amount = 0.6

    var body: Widget {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Theme")
                Picker(selection: $theme, options: [.midnight] + Theme.available.filter { $0 != .midnight }) { $0.name }
                    .onChange(of: theme) { Theme.current = $0 }
            }
            HStack {
                Button("Plain") {}
                Button("Danger") {}.style(.danger)
                Button("Disabled") {}.style(.danger).disabled(true)
                Button("Pill") {}.style(.pill)
                Checkbox("Check", isOn: $isOn)
            }
            TextField($name)
            Slider($amount)
            ProgressBar(value: amount)
            Table(Planet.all, lines: 6) {
                Column("Planet") { $0.name }
                Column("Moons") { "\($0.moons)" }
            }
            .rowStyle { RowStyle(color: $0.moons == 0 ? .gray : nil, font: $0.moons > 50 ? .body.bold() : nil) }
        }
    }
}
