//
//  TodoViews.swift
//  boringNotch
//

import Defaults
import SwiftUI

struct TodoTabView: View {
    var body: some View { Color.clear }
}

struct TodoSettings: View {
    var body: some View {
        Section("Taken") {
            Defaults.Toggle(key: .todoEnabled) { Text("Takenlijst in de notch tonen") }
        }
    }
}
