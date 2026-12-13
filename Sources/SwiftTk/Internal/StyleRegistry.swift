/// Turns each `WidgetStyle` into ttk styles, and sets them up again in every
/// theme that's used.
///
/// A ttk style belongs to one theme, so it has to be repeated after a change.
@MainActor
final class StyleRegistry {
    private struct Use {
        let style: WidgetStyle
        let name: String
    }

    private struct WeakWidget { weak var widget: Widget? }

    private struct Definition {
        let parent: Theme
        let styles: [(kind: WidgetKind, style: WidgetStyle)]
        var isSetUp = false
    }

    private var definitions: [String: Definition] = [:]
    /// Styles for whole kinds of widgets, for all themes.
    private var restyles: [Use] = []
    /// Styles for single widgets.
    private var uses: [Use] = []
    private var styleNames: [String: String] = [:]
    /// How many of `restyles` and `uses` each theme has.
    private var progress: [String: (restyles: Int, uses: Int)] = [:]
    private var widgets: [ObjectIdentifier: WeakWidget] = [:]

    private var tk: Interpreter { Runtime.shared.interpreter }

    // MARK: Widgets on screen

    func add(_ widget: Widget) { widgets[ObjectIdentifier(widget)] = WeakWidget(widget: widget) }
    func remove(_ widget: Widget) { widgets[ObjectIdentifier(widget)] = nil }

    func themeDidChange() {
        catchUp()
        for entry in widgets.values { entry.widget?.themeDidChange() }
    }

    // MARK: Styles

    /// Returns the name of a ttk style that looks like `style`, and otherwise
    /// like `base`.
    func name(for style: WidgetStyle, basedOn base: String) -> String {
        let key = "\(base) \(style.key)"
        if let name = styleNames[key] {
            catchUp()
            return name
        }
        // ttk looks for anything that's missing under the name after the dot.
        let name = "SwiftTk\(styleNames.count + 1).\(base)"
        styleNames[key] = name
        uses.append(Use(style: style, name: name))
        catchUp()
        return name
    }

    func restyle(_ kind: WidgetKind, with style: WidgetStyle) {
        restyles += kind.styleNames.map { Use(style: style, name: $0) }
        catchUp()
    }

    func define(
        _ name: String, basedOn parent: Theme, styles: [(kind: WidgetKind, style: WidgetStyle)]
    ) {
        tk.run("ttk::style", "theme", "create", name, "-parent", parent.name)
        definitions[name] = Definition(parent: parent, styles: styles)
    }

    /// Gives the current theme everything it doesn't have yet.
    private func catchUp() {
        let theme = Theme.current.name
        setUpDefinition(of: theme)
        var done = progress[theme] ?? (0, 0)
        for use in restyles[done.restyles...] { apply(use.style, to: use.name) }
        for use in uses[done.uses...] { apply(use.style, to: use.name) }
        done = (restyles.count, uses.count)
        progress[theme] = done
    }

    private func setUpDefinition(of theme: String) {
        guard let definition = definitions[theme], !definition.isSetUp else { return }
        definitions[theme]?.isSetUp = true
        setUpDefinition(of: definition.parent.name)
        let parent = definition.parent.name
        let base = definition.styles.filter { $0.kind == .all }.flatMap(\.style.settings)
        copySettings(from: parent, to: theme, replacing: ColorReplacement(of: base, in: settings(of: ".", in: parent)))
        inTheme(theme) {
            for (kind, style) in definition.styles {
                for name in kind.styleNames { self.apply(style, to: name) }
            }
        }
    }

    /// Copies colors and other settings. A theme inherits only the structure
    /// of widgets from its parent.
    ///
    /// Themes repeat their main colors in many places, such as the background of
    /// disabled controls. Those follow the new main colors.
    private func copySettings(from parent: String, to theme: String, replacing colors: ColorReplacement) {
        var names = Set(WidgetKind.everyStyleName)
        if let all = try? tk.attempt("ttk::style", "theme", "styles", parent) { names.formUnion(all.list) }
        for name in names {
            var usual: [any TclRepresentable] = []
            for (option, value) in settings(of: name, in: parent) {
                usual += [option, colors.replacement(for: value, of: option)]
            }
            var map: [any TclRepresentable] = []
            for (option, values) in settings(of: name, in: parent, command: "map") {
                // States and values take turns.
                let words = tk.run("lrange", values, 0, "end").list.enumerated().map { index, word in
                    index.isMultiple(of: 2) ? .string(word) : colors.replacement(for: word, of: option)
                }
                map += [option, words]
            }
            inTheme(theme) { [usual, map] in
                if !usual.isEmpty { self.tk.run(words: ["ttk::style", "configure", name] + usual) }
                if !map.isEmpty { self.tk.run(words: ["ttk::style", "map", name] + map) }
            }
        }
    }

    /// Returns the options of a ttk style and their values.
    private func settings(
        of name: String, in theme: String, command: String = "configure"
    ) -> [(option: String, value: String)] {
        var words: [String] = []
        inTheme(theme) { words = self.tk.run("ttk::style", command, name).list }
        return stride(from: 0, to: words.count - 1, by: 2).map { (words[$0], words[$0 + 1]) }
    }

    /// The main colors of a theme, and the ones that take their place in a new
    /// theme.
    private struct ColorReplacement {
        private var colors: [(option: String, old: String, new: TclValue)] = []

        @MainActor
        init(of styles: [WidgetStyle.Setting], in old: [(option: String, value: String)]) {
            for setting in styles where setting.condition == nil && setting.value is Color {
                guard let value = old.first(where: { $0.option == setting.option })?.value else { continue }
                colors.append((setting.option, value, setting.value.tclValue))
            }
        }

        func replacement(for value: String, of option: String) -> TclValue {
            let matches = colors.filter { $0.old == value }
            return (matches.first { $0.option == option } ?? matches.first)?.new ?? .string(value)
        }
    }

    /// Whether the current theme draws this style with a native button, which
    /// can't change its background.
    private func isNativeButton(_ name: String) -> Bool {
        guard name.hasSuffix("TButton") || name.hasSuffix("TMenubutton") else { return false }
        return tk.run("ttk::style", "layout", name).string.contains("utton.button")
    }

    /// Runs `body` with ttk's style commands acting on another theme.
    private func inTheme(_ theme: String, _ body: @escaping @MainActor () -> Void) {
        let callbacks = CallbackBag()
        defer { callbacks.removeAll() }
        // The last argument is a script, so this list of words runs as a command.
        tk.run("ttk::style", "theme", "settings", theme, callbacks.command { _ in body() })
    }

    // MARK: Applying

    private func apply(_ style: WidgetStyle, to name: String) {
        if let elements = style.elements {
            for element in elements.flatMap(\.flattened) { createImage(element) }
            tk.run("ttk::style", "layout", name, TclValue.list(elements.flatMap(\.layoutWords)))
        }
        var style = style
        if isNativeButton(name), style.settings.contains(where: { $0.option == "-background" }) {
            // Without its background, the text could be unreadable.
            style = style.removing(["-foreground", "-background"])
        }
        var seen: Set<String> = []
        for option in style.settings.map(\.option) where seen.insert(option).inserted {
            apply(style.settings.filter { $0.option == option }, for: option, to: name)
        }
        for (part, partStyle) in style.parts { apply(partStyle, to: "\(name).\(part.rawValue)") }
    }

    private func apply(_ settings: [WidgetStyle.Setting], for option: String, to name: String) {
        var map: [any TclRepresentable] = []
        for setting in settings {
            if let condition = setting.condition { map += [condition.words, setting.value] }
        }
        if let usual = settings.first(where: { $0.condition == nil }) {
            let inherited = inheritedMap(of: option, for: name)
            tk.run("ttk::style", "configure", name, option, usual.value)
            // The theme's colors for hovering and pressing go with its usual color,
            // not this one. Keep the others, such as those for disabled controls.
            for (states, value) in inherited where !states.isEmpty {
                let words = states.split(whereSeparator: \.isWhitespace)
                if !words.contains("active"), !words.contains("pressed") { map += [states, value] }
            }
            if !map.isEmpty || !inherited.isEmpty { map += ["", usual.value] }
        }
        if !map.isEmpty { tk.run("ttk::style", "map", name, option, TclValueList(map)) }
    }

    /// Returns the values for certain states, from the style and everything
    /// it's based on.
    private func inheritedMap(of option: String, for name: String) -> [(states: String, value: String)] {
        var result: [(String, String)] = []
        var name: String? = name
        while let current = name {
            let words = tk.run("ttk::style", "map", current, option).list
            for index in stride(from: 0, to: words.count - 1, by: 2) {
                result.append((words[index], words[index + 1]))
            }
            if current == "." { break }
            name = current.firstIndex(of: ".").map { String(current[current.index(after: $0)...]) } ?? "."
        }
        return result
    }

    private func createImage(_ element: StyleElement) {
        guard let source = element.imageSource,
            !tk.run("ttk::style", "element", "names").list.contains(element.name)
        else { return }
        var images: [any TclRepresentable] = [source.image]
        for (state, image) in source.states { images += [state.words, image] }
        tk.run(
            "ttk::style", "element", "create", element.name, "image", TclValueList(images),
            "-border", source.border, "-padding", source.padding ?? source.border, "-sticky", "nsew")
    }
}

extension Interpreter {
    /// Returns the ttk style a widget uses, in a form that others can be based
    /// on.
    func themedStyle(of path: String) -> String {
        let style = run(path, "cget", "-style").string
        if !style.isEmpty { return style }
        let name = run("winfo", "class", path).string
        guard ["TScale", "TProgressbar", "TSeparator"].contains(name) else { return name }
        return run(path, "cget", "-orient").string.capitalized + "." + name
    }
}
