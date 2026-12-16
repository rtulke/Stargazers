import StargazersCore
import SwiftUI

/// Lets the user pick how the app signs in to GitHub.
struct ConnectView: View {
    @Environment(AppModel.self) private var model
    @State private var token = ""
    @State private var message: LocalizedStringKey?
    @State private var isConnecting = false

    var body: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 0)
            Image(systemName: "star.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(.yellow.gradient)
            VStack(spacing: 6) {
                Text("Connect to GitHub")
                    .font(.title2.weight(.semibold))
                Text("See how the stars of your projects develop.")
                    .foregroundStyle(.secondary)
            }

            if GitHubCLI.executable != nil {
                Button {
                    isConnecting = true
                    Task {
                        if await !model.connectWithCLI() {
                            message = "The GitHub CLI is not logged in. Run “gh auth login” first."
                        }
                        isConnecting = false
                    }
                } label: {
                    Label("Use GitHub CLI Login", systemImage: "terminal")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(isConnecting)

                Text("or")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                SecureField("Personal access token", text: $token)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(connectWithToken)
                Button("Connect", action: connectWithToken)
                    .disabled(token.isEmpty)
            }
            Link("Create a token on GitHub …", destination: AppInfo.createTokenURL)
                .font(.caption)
            Text("No scopes are needed for public repositories. The token is stored in your keychain.")
                .font(.caption)
                .foregroundStyle(.secondary)

            VStack(spacing: 4) {
                LaunchAtLoginToggle()
            }
            .toggleStyle(.checkbox)

            if let message {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
                    .font(.caption)
            }
            Spacer(minLength: 0)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: false)
        .padding(24)
    }

    private func connectWithToken() {
        guard !token.isEmpty else { return }
        if model.connect(token: token) {
            token = ""
        } else {
            message = "The token could not be saved in the keychain."
        }
    }
}
