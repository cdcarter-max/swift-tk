# Editing Text

Find, style, and link text in an editor.

## Find something

Keep the editor in a constant, and use positions in its ``TextEditor/text``:

```swift
let editor = TextEditor($text)

if let match = editor.text.range(of: query) {
    editor.selectedRange = match
    editor.scroll(to: match)
}
```

``TextEditor/insertionPoint`` is where the cursor is. Labels that use it or ``TextEditor/selectedRange`` update as the cursor moves.

## Style text

```swift
editor.apply(TextStyle(font: .title), to: headingRange)
editor.apply(TextStyle(indent: 24, paragraphSpacing: 8), to: quoteRange)
```

Styles move along as the user types. Setting the bound text from your code removes them, so apply them again afterwards.

If the styles are part of the document, bind the editor to an `AttributedString` instead. See <doc:StyledText>.

## Add links

```swift
editor.addLink(range) { showManual() }
```

For other events, such as the pointer entering a word, use ``TextEditor/on(_:in:cursor:perform:)``.

## Put widgets and images in the text

```swift
editor.embed(Button("Run") { run(example) }, at: editor.text.endIndex)
editor.embed(logo, at: editor.text.startIndex)
```

They move with the text but aren't part of the string.
