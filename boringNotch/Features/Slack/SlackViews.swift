//
//  SlackViews.swift
//  boringNotch
//

import Defaults
import SwiftUI

struct MessagesTabView: View {
    var body: some View { Color.clear }
}

struct SlackSettings: View {
    var body: some View {
        Section("Slack") {
            Defaults.Toggle(key: .slackEnabled) { Text("Slack in de notch tonen") }
        }
    }
}
