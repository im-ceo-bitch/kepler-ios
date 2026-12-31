import AuthenticationServices
import SwiftUI

/// Apple owns the visible label, logo, accessibility and language of this control.
struct IumrahLocalizedAppleAuthButton: View {
    @Environment(\.colorScheme) private var scheme
    var isLogin = false
    var isDisabled = false
    let onRequest: (ASAuthorizationAppleIDRequest) -> Void
    let onCompletion: (Result<ASAuthorization, Error>) -> Void

    var body: some View {
        SignInWithAppleButton(isLogin ? .signIn : .continue, onRequest: onRequest, onCompletion: onCompletion)
            .signInWithAppleButtonStyle(scheme == .dark ? .white : .black)
            .frame(maxWidth: .infinity)
            .frame(height: IumrahDesign.controlHeight)
            .clipShape(Capsule())
            .disabled(isDisabled)
    }
}
