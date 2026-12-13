import SwiftTk

/// Displays two fields and a slider that edit the same temperature.
@main
struct TemperatureConverter: App {
    @State var celsius = 20.0

    /// The temperature in degrees Fahrenheit, which is computed from `celsius`.
    var fahrenheit: Binding<Double> {
        Binding(get: { celsius * 9 / 5 + 32 }, set: { celsius = ($0 - 32) * 5 / 9 })
    }

    var body: Window {
        Window("Temperature Converter") {
            Grid {
                GridRow {
                    Label("Celsius")
                    TextField(value: $celsius, format: oneDecimal)
                }
                GridRow {
                    Label("Fahrenheit")
                    TextField(value: fahrenheit, format: oneDecimal)
                }
            }
            Slider($celsius, in: -50...150, length: 260)
            Label(description, color: .secondaryText)
        }
    }

    var description: String {
        switch celsius {
        case ..<0: "Freezing"
        case ..<15: "Chilly"
        case ..<25: "Pleasant"
        case ..<40: "Hot"
        default: "Dangerous"
        }
    }

    func oneDecimal(_ value: Double) -> String { String(format: "%.1f", value) }
}
