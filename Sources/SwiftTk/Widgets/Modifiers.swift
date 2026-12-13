/// Methods for adjusting any widget.
///
/// Each method returns the widget, so you can chain them:
///
/// ```swift
/// let field = TextField($name)
///     .padding(8)
///     .expand(.horizontal)
/// ```
@MainActor
public protocol Modifiable: AnyObject {}

extension Widget: Modifiable {}

extension Modifiable where Self: Widget {
    // MARK: Layout

    /// Adds space around the widget, in pixels. Calling it again adds more.
    @discardableResult
    public func padding(_ edges: Edges = .all, _ amount: Int = 8) -> Self {
        layout.padding.add(amount, to: edges)
        return self
    }

    /// Adds the same space on all sides, in pixels. Calling it again adds
    /// more.
    @discardableResult
    public func padding(_ amount: Int) -> Self { padding(.all, amount) }

    /// Makes the widget fill the space available in the given directions, and
    /// only those.
    ///
    /// This replaces the widget's usual behavior. A text field normally fills
    /// the width, but after `expand(.vertical)` it fills only the height.
    @discardableResult
    public func expand(_ axes: Axis.Set = .both) -> Self {
        layout.expansion = axes
        return self
    }

    /// Keeps the widget at its natural size, even if it would normally
    /// expand.
    @discardableResult
    public func fixedSize() -> Self { expand([]) }

    /// Aligns the widget left, center, or right, whatever its container's
    /// alignment.
    @discardableResult
    public func align(_ horizontal: HorizontalAlignment) -> Self {
        layout.horizontalAlignment = horizontal
        return self
    }

    /// Aligns the widget top, center, or bottom, whatever its container's
    /// alignment.
    @discardableResult
    public func align(_ vertical: VerticalAlignment) -> Self {
        layout.verticalAlignment = vertical
        return self
    }

    /// Reserves at least this much space for the widget, in pixels.
    @discardableResult
    public func minSize(width: Int = 0, height: Int = 0) -> Self {
        layout.minWidth = width
        layout.minHeight = height
        return self
    }

    /// Makes the widget cover several columns of a ``Grid``.
    @discardableResult
    public func columnSpan(_ count: Int) -> Self {
        precondition(count > 0, "A widget covers at least one column")
        layout.columnSpan = count
        return self
    }

    // MARK: Properties that depend on state

    /// Enables the widget only while `condition` is true. Updates when its
    /// state changes.
    @discardableResult
    public func enabled(_ condition: @autoclosure @escaping @MainActor () -> Bool) -> Self {
        follow { [weak self] in self?.isEnabled = condition() }
        return self
    }

    /// Disables the widget while `condition` is true. Updates when its state
    /// changes.
    @discardableResult
    public func disabled(_ condition: @autoclosure @escaping @MainActor () -> Bool) -> Self {
        enabled(!condition())
    }

    /// Shows the widget only while `condition` is true. Updates when its
    /// state changes.
    @discardableResult
    public func visible(_ condition: @autoclosure @escaping @MainActor () -> Bool) -> Self {
        follow { [weak self] in self?.isVisible = condition() }
        return self
    }

    /// Sets any property, and keeps it up to date when its state changes.
    ///
    /// ```swift
    /// Label("Balance: \(balance)")
    ///     .set(\.textColor, to: balance < 0 ? .red : .text)
    /// ```
    @discardableResult
    public func set<Value>(
        _ property: ReferenceWritableKeyPath<Self, Value>,
        to value: @autoclosure @escaping @MainActor () -> Value
    ) -> Self {
        follow { [weak self] in self?[keyPath: property] = value() }
        return self
    }

    /// Runs an action each time a value changes, but not for the initial
    /// value.
    ///
    /// ```swift
    /// TextEditor($text)
    ///     .onChange(of: text) { newText in saveDraft(newText) }
    /// ```
    @discardableResult
    public func onChange<Value: Equatable>(
        of value: @autoclosure @escaping @MainActor () -> Value,
        perform action: @escaping @MainActor (Value) -> Void
    ) -> Self {
        var previous: Value?
        follow {
            let current = value()
            let isChange = previous != nil && previous != current
            previous = current
            if isChange { Effect.untracked { action(current) } }
        }
        return self
    }

    // MARK: Other

    /// Sets the look of the widget. See ``WidgetStyle``.
    @discardableResult
    public func style(_ style: WidgetStyle?) -> Self {
        self.style = style
        return self
    }

    /// Sets the pointer to show over the widget. Use `nil` for the usual one.
    @discardableResult
    public func cursor(_ cursor: Cursor?) -> Self {
        self.cursor = cursor
        return self
    }

    /// Runs an action when something happens in the widget.
    ///
    /// ```swift
    /// canvas.on(.drag) { mouse in draw(to: mouse.location) }
    /// field.on(.key(.escape)) { _ in cancel() }
    /// ```
    ///
    /// - Parameters:
    ///   - event: What to wait for.
    ///   - preventDefault: Whether to stop the widget from responding in its
    ///     usual way.
    ///   - action: What to do, given the details of the event.
    @discardableResult
    public func on<Payload>(
        _ event: EventKind<Payload>, preventDefault: Bool = false,
        perform action: @escaping @MainActor (Payload) -> Void
    ) -> Self {
        let handler = event.handler(preventDefault: preventDefault, action) { [weak self] in self?.corePath }
        addEventHandler(event.sequences(), handler)
        return self
    }

    /// Runs an action repeatedly while the widget is on screen.
    ///
    /// ```swift
    /// canvas.every(.milliseconds(16)) { ball.move(dx: 1, dy: 0) }
    /// ```
    @discardableResult
    public func every(_ interval: Duration, perform action: @escaping @MainActor () -> Void) -> Self {
        addRepeatingAction(every: interval, action)
        return self
    }
}

/// The shape of the mouse pointer.
public enum Cursor: Sendable {
    /// An arrow.
    case arrow
    /// A pointing hand, for links.
    case pointingHand
    /// Crossed lines, for drawing.
    case crosshair
    /// An I-beam, for text.
    case text
    /// A busy symbol.
    case wait
    /// Left and right arrows.
    case resizeHorizontal
    /// Up and down arrows.
    case resizeVertical
    /// Arrows in all four directions.
    case move

    var tkName: String {
        switch self {
        case .arrow: "arrow"
        case .pointingHand: "hand2"
        case .crosshair: "crosshair"
        case .text: "xterm"
        case .wait: "watch"
        case .resizeHorizontal: "sb_h_double_arrow"
        case .resizeVertical: "sb_v_double_arrow"
        case .move: "fleur"
        }
    }
}
