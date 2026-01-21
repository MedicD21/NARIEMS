//
//  AuthenticationView.swift
//  EMSNarrativeBuilder
//
//  Biometric authentication screen
//

import SwiftUI

struct AuthenticationView: View {
    @EnvironmentObject var biometricAuth: BiometricAuthService
    @State private var showError = false
    @State private var errorMessage = ""

    var body: some View {
        VStack(spacing: 30) {
            Spacer()

            // App Icon/Logo
            Image(systemName: "cross.case.fill")
                .font(.system(size: 80))
                .foregroundColor(.blue)

            Text("EMS Narrative Builder")
                .font(.title)
                .fontWeight(.bold)

            Text("Secure ePCR Documentation")
                .font(.subheadline)
                .foregroundColor(.secondary)

            Spacer()

            // Auth Button
            Button(action: authenticate) {
                HStack {
                    Image(systemName: biometricAuth.getBiometricIconName())
                        .font(.title2)

                    Text("Unlock with \(biometricAuth.getBiometricDisplayName())")
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.blue)
                .foregroundColor(.white)
                .cornerRadius(12)
            }
            .padding(.horizontal)

            if showError {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundColor(.red)
                    .padding()
            }

            Spacer()
        }
        .padding()
        .onAppear {
            // Auto-trigger authentication on appear
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                authenticate()
            }
        }
    }

    private func authenticate() {
        biometricAuth.authenticate { success, error in
            if !success {
                showError = true
                errorMessage = error?.localizedDescription ?? "Authentication failed"
            }
        }
    }
}

struct AuthenticationView_Previews: PreviewProvider {
    static var previews: some View {
        AuthenticationView()
            .environmentObject(BiometricAuthService())
    }
}
