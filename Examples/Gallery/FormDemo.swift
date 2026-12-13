import SwiftTk

struct Person {
    var name = ""
    var email = ""
    var age = 30
    var password = ""
    var notes = ""

    var isValid: Bool { !name.isEmpty && email.contains("@") && password.count >= 8 }
}

struct FormDemo: Component {
    @State var person = Person()

    var body: Widget {
        VStack(alignment: .trailing) {
            Grid {
                GridRow {
                    Label("Name")
                    TextField($person.name)
                }
                GridRow {
                    Label("Email")
                    TextField($person.email)
                }
                GridRow {
                    Label("Age")
                    TextField(value: $person.age)
                }
                GridRow {
                    Label("Password")
                    TextField($person.password, isSecure: true)
                }
                GridRow {
                    Label("Notes").align(.top)
                    TextEditor($person.notes, columns: 30, lines: 6)
                }
            }
            if !person.password.isEmpty && person.password.count < 8 {
                Label("The password needs at least 8 characters.", color: .red)
            }
            HStack {
                Button("Clear") { person = Person() }
                Button("Sign Up") { Dialog.alert("Welcome, \(person.name)!") }
                    .defaultAction()
                    .enabled(person.isValid)
            }
        }
    }
}
