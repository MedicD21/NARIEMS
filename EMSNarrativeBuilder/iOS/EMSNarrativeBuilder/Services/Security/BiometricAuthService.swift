//
//  BiometricAuthService.swift
//  EMSNarrativeBuilder
//
//  FaceID/TouchID authentication
//

import Foundation
import LocalAuthentication

class BiometricAuthService: ObservableObject {
    // MARK: - Published Properties
    @Published var isAuthenticated: Bool = false
    @Published var biometricType: BiometricType = .none
    @Published var authError: String?

    // MARK: - Biometric Type
    enum BiometricType {
        case faceID
        case touchID
        case none
    }

    // MARK: - Check Availability
    func checkBiometricAvailability() -> BiometricType {
        let context = LAContext()
        var error: NSError?

        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return .none
        }

        switch context.biometryType {
        case .faceID:
            return .faceID
        case .touchID:
            return .touchID
        case .none:
            return .none
        @unknown default:
            return .none
        }
    }

    // MARK: - Authenticate
    func authenticate(reason: String = "Authenticate to access EMS Narrative Builder", completion: @escaping (Bool, Error?) -> Void) {
        let context = LAContext()
        var error: NSError?

        // Check if biometric authentication is available
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            // Fallback to passcode
            authenticateWithPasscode(context: context, reason: reason, completion: completion)
            return
        }

        // Update biometric type
        DispatchQueue.main.async {
            self.biometricType = self.checkBiometricAvailability()
        }

        // Perform authentication
        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) { success, authError in
            DispatchQueue.main.async {
                if success {
                    self.isAuthenticated = true
                    self.authError = nil
                    completion(true, nil)
                } else {
                    self.isAuthenticated = false
                    self.authError = authError?.localizedDescription
                    completion(false, authError)
                }
            }
        }
    }

    // MARK: - Authenticate with Passcode (Fallback)
    private func authenticateWithPasscode(context: LAContext, reason: String, completion: @escaping (Bool, Error?) -> Void) {
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, error in
            DispatchQueue.main.async {
                if success {
                    self.isAuthenticated = true
                    self.authError = nil
                    completion(true, nil)
                } else {
                    self.isAuthenticated = false
                    self.authError = error?.localizedDescription
                    completion(false, error)
                }
            }
        }
    }

    // MARK: - Logout
    func logout() {
        isAuthenticated = false
    }

    // MARK: - Get Biometric Icon Name
    func getBiometricIconName() -> String {
        switch biometricType {
        case .faceID:
            return "faceid"
        case .touchID:
            return "touchid"
        case .none:
            return "lock.fill"
        }
    }

    // MARK: - Get Biometric Display Name
    func getBiometricDisplayName() -> String {
        switch biometricType {
        case .faceID:
            return "Face ID"
        case .touchID:
            return "Touch ID"
        case .none:
            return "Passcode"
        }
    }
}
