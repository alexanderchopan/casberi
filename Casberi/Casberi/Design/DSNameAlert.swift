import SwiftUI

extension View {
    /// The system alert that asks for a name: one field, Save and Cancel.
    func dsNameAlert(_ title: LocalizedStringKey, isPresented: Binding<Bool>, text: Binding<String>,
                     prompt: LocalizedStringKey = "Name", message: Text? = nil,
                     save: @escaping () -> Void, cancel: @escaping () -> Void = {}) -> some View {
        alert(title, isPresented: isPresented) {
            TextField(prompt, text: text)
            Button("Save", action: save)
            Button("Cancel", role: .cancel, action: cancel)
        } message: {
            if let message { message }
        }
    }
}

extension Binding where Value == Bool {
    /// True while the optional holds something; closing clears it.
    init<T: Sendable>(holding item: Binding<T?>) {
        self.init(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
    }
}
