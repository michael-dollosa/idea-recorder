import SwiftUI

/// What the app knows about the person using it.
enum Profile {
    static let nameKey = "name"
    /// Temporary, until onboarding asks for the name and saves it under `nameKey`.
    static let defaultName = "Dolee"
}

/// Changes are saved and applied right away.
struct SettingsView: View {
    @AppStorage(Profile.nameKey) private var name = Profile.defaultName
    @AppStorage(AppTheme.key) private var theme = AppTheme.automatic
    @AppStorage(AppColor.key) private var color = AppColor.standard
    @FocusState private var isEditingName: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Your name", text: $name)
                        .textContentType(.name)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .focused($isEditingName)
                        .onSubmit { isEditingName = false }
                        .accessibilityLabel("Name")
                        .accessibilityIdentifier("name")
                }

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
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Settings")
        }
    }
}
