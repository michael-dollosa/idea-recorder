import SwiftUI

/// Changes apply right away, so there's only a button to close the page.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppTheme.key) private var theme = AppTheme.automatic
    @AppStorage(AppColor.key) private var color = AppColor.monochrome

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Theme", selection: $theme) {
                        ForEach(AppTheme.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                } header: {
                    Text("Theme")
                } footer: {
                    Text("Automatic matches your iPhone’s light or dark setting.")
                }

                Picker("Main Color", selection: $color) {
                    ForEach(AppColor.allCases) { option in
                        Label {
                            Text(option.title)
                        } icon: {
                            Image(systemName: "circle.fill").foregroundStyle(option.color)
                        }
                        .tag(option)
                    }
                }
                .pickerStyle(.inline)
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                        .accessibilityIdentifier("closeSettings")
                }
            }
        }
        .tint(color.color)
    }
}
