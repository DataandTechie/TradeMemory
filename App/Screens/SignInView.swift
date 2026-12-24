import AuthenticationServices
import CryptoKit
import SwiftUI
import TradeMemoryCore
import TradeMemoryFeatures

struct SignInView: View {
    @State private var model: SignInModel
    @State private var nonce: String
    @Environment(\.colorScheme) private var colorScheme

    init(app: AppModel) {
        self.model = SignInModel(auth: app.dependencies.auth) { await app.signedIn($0) }
        self.nonce = Self.makeNonce()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("TradeMemory").font(.system(.largeTitle, weight: .heavy).width(.condensed))
                Text("See what fixed it, who confirmed it, and what wasted their time.").font(.title3)
                switch model.step {
                case .chooseMethod: methods
                case .enterCode: codeEntry
                }
                if let error = model.error {
                    Label(message(for: error), systemImage: "exclamationmark.circle").foregroundStyle(Theme.disputed)
                }
                Disclaimer()
            }
            .padding(24)
        }
        .background { Theme.canvas.ignoresSafeArea() }
        .disabled(model.isWorking)
    }

    @ViewBuilder private var methods: some View {
        SignInWithAppleButton(.signIn) { request in
            nonce = Self.makeNonce()
            // The name is asked for in onboarding, where the user chooses what others see.
            request.requestedScopes = [.email]
            request.nonce = Self.hash(nonce)
        } onCompletion: { result in
            finishAppleSignIn(result)
        }
        .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
        .frame(height: 50)

        VStack(alignment: .leading, spacing: 12) {
            Text("Or use your email").font(.plateHeading)
            TextField("Email address", text: $model.email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("email")
            Button("Send me a code") { Task { await model.requestCode() } }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(model.email.isEmpty)
        }
    }

    private var codeEntry: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Enter the code we sent you").font(.plateHeading)
            TextField("Code", text: $model.code)
                .textContentType(.oneTimeCode)
                .keyboardType(.numberPad)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("code")
            #if DEBUG
            Text("Development build: no email is sent. The code is 000000.").font(.footnote).foregroundStyle(.secondary)
            #endif
            Button("Continue") { Task { await model.submitCode() } }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(model.code.isEmpty)
            Button("Use a different email") { model.changeEmail() }
        }
    }

    private func finishAppleSignIn(_ result: Result<ASAuthorization, any Error>) {
        switch result {
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let token = credential.identityToken else { return model.appleSignInFailed(cancelled: false) }
            Task { await model.signInWithApple(identityToken: token, nonce: nonce) }
        case .failure(let error):
            model.appleSignInFailed(cancelled: (error as? ASAuthorizationError)?.code == .canceled)
        }
    }

    private func message(for error: AuthError) -> LocalizedStringResource {
        switch error {
        case .invalidCode: "That code is not right. Check it and try again."
        case .invalidEmail: "Enter a full email address."
        case .cancelled, .unavailable: "Sign-in did not finish. Check your connection and try again."
        }
    }

    /// Ties Apple's reply to this request, so a stolen token cannot be replayed.
    private static func makeNonce() -> String {
        SymmetricKey(size: .bits256).withUnsafeBytes { Data($0).base64EncodedString() }
    }

    private static func hash(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
