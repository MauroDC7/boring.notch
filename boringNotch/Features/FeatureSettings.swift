//
//  FeatureSettings.swift
//  boringNotch
//

import SwiftUI

struct FeatureSettings: View {
    var body: some View {
        Form {
            FocusSettings()
            TodoSettings()
            SlackSettings()
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Functies")
    }
}
