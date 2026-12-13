# ``SwiftTk``

Write desktop apps for macOS and Linux in Swift.

## Overview

SwiftTk lets you build windows out of buttons, text fields, tables, and other widgets. It uses the Tk toolkit underneath, but you write only Swift.

```swift
import SwiftTk

@main
struct Counter: App {
    @State var count = 0

    var body: Window {
        Window("Counter") {
            Label("\(count)", font: .largeTitle)
            HStack {
                Button("−") { count -= 1 }
                Button("Reset") { count = 0 }
                    .disabled(count == 0)
                Button("+") { count += 1 }
            }
        }
    }
}
```

![A small window that shows the number zero above three buttons.](counter)

Whenever `count` changes, the number in the window changes too.

To write your first app, see <doc:GettingStarted>.

## Topics

### Essentials

- <doc:GettingStarted>
- <doc:FollowingState>
- ``App``
- ``Window``
- ``State``
- ``Binding``
- ``Component``

### Arranging Widgets

- <doc:ArrangingWidgets>
- ``VStack``
- ``HStack``
- ``Grid``
- ``GridRow``
- ``Spacer``
- ``Divider``
- ``GroupBox``
- ``ScrollView``
- ``TabView``
- ``Tab``
- ``SplitView``
- ``Axis``
- ``HorizontalAlignment``
- ``VerticalAlignment``
- ``Edges``

### Showing Information

- ``Label``
- ``Image``
- ``ProgressBar``
- ``Table``
- ``Column``

### Controls

- ``Button``
- ``Checkbox``
- ``RadioGroup``
- ``RadioButton``
- ``Picker``
- ``Slider``
- ``Stepper``
- ``TextField``
- ``ComboBox``
- ``TextEditor``
- ``TextStyle``

### Drawing

- <doc:DrawingOnACanvas>
- ``Canvas``
- ``Line``
- ``Rectangle``
- ``Oval``
- ``Polygon``
- ``Arc``
- ``CanvasText``
- ``CanvasImage``

### Events

- <doc:EventsMenusAndDialogs>
- ``EventKind``
- ``MouseEvent``
- ``KeyEvent``
- ``ScrollEvent``
- ``Key``
- ``KeyModifiers``
- ``KeyShortcut``

### Menus and Dialogs

- ``Menu``
- ``MenuItem``
- ``MenuToggle``
- ``MenuPicker``
- ``MenuDivider``
- ``MenuButton``
- ``Dialog``
- ``FileType``
- ``EditCommand``
- ``Clipboard``

### Slow Work

- <doc:DoingSlowWork>

### Colors, Fonts, and Themes

- ``Color``
- ``Font``
- ``Theme``
- ``Cursor``

### If You Know SwiftUI or Tk

- <doc:ComingFromSwiftUI>
- <doc:ComingFromTk>

### Behind the Scenes

- <doc:HowItWorks>
- ``Widget``
- ``Modifiable``
- ``Container``
- ``Stack``
- ``EntryControl``
- ``ScrollingWidget``
- ``CanvasItem``
- ``Shape``
- ``FramedShape``
- ``MenuElement``
- ``ListBuilder``
- ``TkError``
