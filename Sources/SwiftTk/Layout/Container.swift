/// A widget that holds other widgets, such as ``VStack``, ``Grid``, or
/// ``TabView``.
///
/// If an `if`, `switch`, or `for` in the content uses a ``State``, the
/// content runs again when the state changes, and the result replaces the old
/// children. A widget that is in both stays as it is.
///
/// - Precondition: A widget can appear only once in a container.
@MainActor
public class Container: Widget {
    /// The widgets in the container.
    public private(set) var children: [Widget] = []

    /// The path of the Tk window that contains the children's windows.
    var childParentPath: String? { corePath }

    init(content: @escaping @MainActor () -> [Widget]) {
        super.init()
        follow { [weak self] in
            let children = content()
            Effect.untracked { self?.replaceChildren(with: children) }
        }
    }

    /// Positions the children. Called whenever the layout may have changed.
    func arrangeChildren() {}

    /// Removes a child from the layout without destroying its window.
    func hideChild(at path: String) { tk.run("grid", "forget", path) }

    private func replaceChildren(with newChildren: [Widget]) {
        let kept = Set(newChildren.map(ObjectIdentifier.init))
        precondition(kept.count == newChildren.count, "A widget can appear in a container only once")

        for child in children where !kept.contains(ObjectIdentifier(child)) { child.detach() }
        for child in newChildren where child.parent !== self {
            (child.parent as? Container)?.releaseChild(child)
            child.detach()
            child.parent = self
        }
        children = newChildren
        guard isRealized else { return }
        realizeChildren()
        childWasRecreated()
    }

    /// Puts new Tk windows in their places.
    func childWasRecreated() {
        // Tab moves through widgets in stacking order, so match it to the new order.
        for child in children { if let path = child.path { tk.run("raise", path) } }
        layoutDidChange()
    }

    private func releaseChild(_ child: Widget) { children.removeAll { $0 === child } }

    private func realizeChildren() {
        guard let childParentPath else { return }
        for child in children where !child.isRealized { child.realize(under: childParentPath) }
    }

    override func didRealize() {
        super.didRealize()
        realizeChildren()
        arrangeChildren()
    }

    override func tearDown() {
        for child in children { child.tearDown() }
        super.tearDown()
    }

    override func setEffectsPaused(_ isPaused: Bool) {
        super.setEffectsPaused(isPaused)
        for child in children { child.setEffectsPaused(isPaused) }
    }

    override func updateEnabled() {
        super.updateEnabled()
        for child in children { child.updateEnabled() }
    }

    /// Updates the layout here and in all outer containers, since they may
    /// expand with this one.
    func layoutDidChange() {
        guard isRealized else { return }
        arrangeChildren()
        (parent as? Container)?.layoutDidChange()
    }
}
