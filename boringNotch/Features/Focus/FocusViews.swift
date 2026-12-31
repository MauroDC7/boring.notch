//
//  FocusViews.swift
//  boringNotch
//

import Defaults
import SwiftUI

struct FocusTabView: View {
    var body: some View { Color.clear }
}

struct FocusSettings: View {
    var body: some View {
        Section("Focustimer") {
            Defaults.Toggle(key: .focusEnabled) { Text("Focustimer in de notch tonen") }
        }
    }
}
