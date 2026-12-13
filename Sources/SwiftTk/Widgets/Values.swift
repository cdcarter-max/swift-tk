/// A slider for choosing a number.
///
/// ```swift
/// @State var volume = 0.5
///
/// Slider($volume)
/// Slider($zoom, in: 50...200, step: 10)
/// ```
@MainActor
public final class Slider: Widget {
    override class var command: String { "ttk::scale" }

    private let axis: Axis

    /// Creates a slider.
    ///
    /// - Parameters:
    ///   - value: The number to change.
    ///   - range: The lowest and highest numbers.
    ///   - step: The size of each step. By default, the slider moves freely.
    ///   - axis: The direction to drag in.
    ///   - length: The preferred length, in pixels.
    public init(
        _ value: Binding<Double>, in range: ClosedRange<Double> = 0...1, step: Double? = nil,
        axis: Axis = .horizontal, length: Int = 150
    ) {
        self.axis = axis
        super.init()
        setOption("-from", axis == .horizontal ? range.lowerBound : range.upperBound)
        setOption("-to", axis == .horizontal ? range.upperBound : range.lowerBound)
        setOption("-orient", axis.tkName)
        setOption("-length", length)
        linkValue(
            "-variable",
            read: { "\(value.wrappedValue)" },
            write: { text in
                guard var number = Double(text) else { return }
                if let step, step > 0 {
                    number = range.lowerBound + ((number - range.lowerBound) / step).rounded() * step
                }
                value.wrappedValue = min(max(number, range.lowerBound), range.upperBound)
            }
        )
    }

    override func naturalExpansion(along parentAxis: Axis?) -> Axis.Set { Axis.Set(axis) }
}

/// Shows how much of a task is done.
///
/// ```swift
/// ProgressBar(value: progress)                  // 0 to 1
/// ProgressBar(value: Double(done), total: 20)
/// ProgressBar()                                 // no known end
/// ```
@MainActor
public final class ProgressBar: Widget {
    override class var command: String { "ttk::progressbar" }

    private let isIndeterminate: Bool

    /// How much is done, up to the total.
    public var value: Double {
        get { option("-value", default: 0) }
        set { setOption("-value", newValue) }
    }

    /// Creates a progress bar.
    ///
    /// - Parameters:
    ///   - value: How much is done. Updates when its state changes.
    ///   - total: The value of a full bar.
    ///   - length: The preferred length, in pixels.
    public init(
        value: @autoclosure @escaping @MainActor () -> Double, total: Double = 1, length: Int = 200
    ) {
        isIndeterminate = false
        super.init()
        setOption("-maximum", total)
        setOption("-length", length)
        follow { [weak self] in self?.value = min(max(value(), 0), total) }
    }

    /// Creates a bar that keeps moving, for when you don't know how long a
    /// task will take.
    public init(length: Int = 200) {
        isIndeterminate = true
        super.init()
        setOption("-mode", "indeterminate")
        setOption("-length", length)
    }

    override func didRealize() {
        super.didRealize()
        if isIndeterminate, let corePath { tk.run(corePath, "start") }
    }

    override func naturalExpansion(along parentAxis: Axis?) -> Axis.Set { .horizontal }
}
