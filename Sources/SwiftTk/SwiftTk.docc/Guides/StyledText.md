# Using Styled Text

Mix styles and links in one text with `AttributedString`.

## Style part of a text

```swift
var text = AttributedString("Saved to iCloud")
text.foregroundColor = .green
if let range = text.range(of: "iCloud") { text[range].isBold = true }

Label(text)
```

These attributes work:

| Attribute | Value |
| --- | --- |
| `foregroundColor`, `backgroundColor` | A ``Color`` |
| `font` | A ``Font`` |
| `isBold`, `isItalic`, `isUnderlined`, `isStruckThrough` | `true` or `false` |
| `textStyle` | A ``TextStyle``, for alignment, indents, and spacing |
| `link` | A `URL` |

`isBold` and `isItalic` keep the font the text already has.

## Edit styled text

Bind a ``TextEditor`` to an `AttributedString`. The user's changes arrive there, styles included:

```swift
@State var notes = AttributedString("")

let editor = TextEditor($notes)

Button("Bold") {
    guard let selection = editor.selectedRange,
        let range = Range(selection, in: notes)
    else { return }
    notes[range].isBold = true
}
```

New text takes the style of the text before it.

## Add links

Web and email links open when clicked. To handle links yourself, use ``Label/onOpenLink(_:)`` or ``TextEditor/onOpenLink(_:)``:

```swift
Label(help).onOpenLink { url in showHelp(for: url) }
```

## Use Markdown

On macOS, Foundation can read Markdown:

```swift
let options = AttributedString.MarkdownParsingOptions(
    interpretedSyntax: .inlineOnlyPreservingWhitespace)

let text = try AttributedString(markdown: "Press **Save**.", options: options)

Label(text)
```

You see bold, italics, code, strikethrough, and links. Headings and lists look like normal text. Foundation doesn't have this on Linux.

## Color table cells

A ``Column`` can return an `AttributedString` too:

```swift
Column("Balance") { account in
    var text = AttributedString(account.balance.formatted())
    if account.balance < 0 { text.foregroundColor = .red }
    return text
}
```

Each cell has one style, taken from the start of its text. This needs Tk 9. Earlier versions show plain text.

## Where it doesn't work

Tk gives buttons, text fields, and tabs a single style, so they take only a `String`. Use a ``WidgetStyle`` to change how a button looks. Menus, dialogs, and window titles look the way the system wants.

A ``CanvasText`` has one style too. For more, put a label on the canvas:

```swift
canvas.add(CanvasWidget(Label(text), at: CGPoint(x: 100, y: 20)))
```
