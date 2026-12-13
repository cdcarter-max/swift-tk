# Moving from Tcl or Tkinter

Find the SwiftTk version of the Tk commands you know.

## What you no longer need

There are no path names, parents, or geometry managers to deal with. A widget goes wherever you list it, and stacks and grids take care of the layout. Text editors, tables, and scroll views come with scroll bars.

SwiftTk uses the themed `ttk` widgets where they exist.

## What things are called

| Tk | SwiftTk |
| --- | --- |
| `toplevel`, `wm` | ``Window`` |
| `ttk::frame` with `pack` | ``VStack``, ``HStack`` |
| `ttk::frame` with `grid` | ``Grid`` |
| `ttk::labelframe` | ``GroupBox`` |
| `ttk::label` | ``Label`` |
| `ttk::button` | ``Button`` |
| `ttk::checkbutton`, `ttk::radiobutton` | ``Checkbox``, ``RadioGroup`` |
| `ttk::entry`, `text` | ``TextField``, ``TextEditor`` |
| `ttk::combobox` | ``ComboBox``, or ``Picker`` when read-only |
| `ttk::spinbox`, `ttk::scale` | ``Stepper``, ``Slider`` |
| `ttk::progressbar` | ``ProgressBar`` |
| `ttk::treeview`, `listbox` | ``Table`` |
| `ttk::notebook`, `ttk::panedwindow` | ``TabView``, ``SplitView`` |
| `ttk::separator` | ``Divider`` |
| `canvas` | ``Canvas`` |
| `menu`, `ttk::menubutton` | ``Menu``, ``MenuButton`` |
| `image create photo` | ``Image`` |
| `-textvariable`, `-variable` | ``Binding`` |
| `trace add variable` | ``Modifiable/onChange(of:perform:)`` |
| `bind` | ``Modifiable/on(_:preventDefault:perform:)`` |
| `after` | ``Modifiable/every(_:perform:)``, or a `Task` that sleeps |
| `tk_messageBox`, `tk_getOpenFile` | ``Dialog`` |
| `clipboard` | ``Clipboard`` |
| `ttk::style theme use` | ``Theme`` |
| `mainloop`, `vwait` | not needed |
