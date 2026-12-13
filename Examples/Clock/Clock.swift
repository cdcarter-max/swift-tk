import SwiftTk

/// Displays an analog clock that is redrawn when `now` changes.
@main
struct Clock: App {
    @State var now = Date()

    let center = CGPoint(x: 150, y: 150)

    var body: Window {
        Window("Clock") {
            Canvas(width: 300, height: 300) {
                Oval(center: center, radius: 140, fill: .textBackground, stroke: .secondaryText, lineWidth: 2)
                for hour in 1...12 {
                    CanvasText("\(hour)", center: point(at: Double(hour) / 12, radius: 118), font: .system(size: 16))
                }
                hand(at: (time.hour + time.minute / 60) / 12, length: 65, width: 6, color: .text)
                hand(at: (time.minute + time.second / 60) / 60, length: 95, width: 4, color: .text)
                hand(at: time.second / 60, length: 108, width: 2, color: .red)
                Oval(center: center, radius: 5, fill: .red)
            }
            Label(now.formatted(date: .complete, time: .standard))
        }
        .every(.seconds(1)) { now = Date() }
    }

    var time: (hour: Double, minute: Double, second: Double) {
        let parts = Calendar.current.dateComponents([.hour, .minute, .second], from: now)
        return (Double(parts.hour ?? 0), Double(parts.minute ?? 0), Double(parts.second ?? 0))
    }

    func hand(at turn: Double, length: Double, width: Double, color: Color) -> Line {
        Line(from: center, to: point(at: turn, radius: length), color: color, width: width)
    }

    /// Returns the point in the given direction, measured in turns clockwise from twelve o'clock.
    func point(at turn: Double, radius: Double) -> CGPoint {
        let angle = turn * 2 * .pi
        return CGPoint(x: center.x + radius * sin(angle), y: center.y - radius * cos(angle))
    }
}
