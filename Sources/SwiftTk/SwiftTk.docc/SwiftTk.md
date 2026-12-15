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
- ``AppStorage``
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
- ``RowStyle``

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

### Editing Text

- <doc:EditingText>
- <doc:StyledText>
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
- ``CanvasWidget``
- ``Anchor``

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

### Working with the System

- <doc:WorkingWithTheSystem>
- ``Desktop``
- ``TrayIcon``
- ``SystemNotification``

### Slow Work

- <doc:DoingSlowWork>

### Colors, Fonts, and Themes

- <doc:StylingWidgets>
- ``Color``
- ``Font``
- ``Cursor``
- ``Theme``
- ``WidgetStyle``
- ``WidgetKind``
- ``ControlState``
- ``StyleElement``

### If You Know SwiftUI or Tk

- <doc:ComingFromSwiftUI>
- <doc:ComingFromTk>

### Using Tk Directly

- <doc:UsingTkDirectly>
- ``Tcl``
- ``TkWidget``
- ``TclRepresentable``
- ``TclValue``
- ``TclResult``

### Behind the Scenes

- <doc:HowItWorks>
- ``Widget``
- ``Modifiable``
- ``Container``
- ``Stack``
- ``EntryControl``
- ``ScrollingWidget``
- ``CanvasItem``
- ``AnchoredItem``
- ``Shape``
- ``FramedShape``
- ``MenuElement``
- ``ListBuilder``
- ``TkError``
