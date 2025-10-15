//
//  AppLockEnterView.swift
//  VWallet
//
//  Created by 金殷基 on 2025/04/20.
//

import Foundation
import SwiftUI
import UIKit
import LocalAuthentication

struct BlurView: UIViewRepresentable {
    let style: UIBlurEffect.Style
    func makeUIView(context: Context) -> UIVisualEffectView {
        UIVisualEffectView(effect: UIBlurEffect(style: style))
    }
    func updateUIView(_ uiView: UIVisualEffectView, context: Context) {}
}

struct AppLockView: View {
    @Binding var isPresented: Bool

    @AppStorage("useFaceIDUnlock") private var useFaceIDUnlock: Bool = false

    // --- Restored state for PIN entry UI ---
    @State private var inputPIN = ""
    @State private var showError = false
    @State private var isAuthenticating = false
    @State private var triedBiometric = false // Added to prevent multiple biometric attempts per appearance

    var body: some View {
        let appLockPassword = UserDefaults.standard.string(forKey: "appLockPassword")
        if appLockPassword == nil || appLockPassword!.isEmpty {
            Color.clear.ignoresSafeArea()
        } else {
            ZStack {
                BlurView(style: .systemThinMaterial)
                    .ignoresSafeArea()

                if useFaceIDUnlock && !triedBiometric {
                    // Show a loading view while biometric auth is in progress on appear
                    VStack {
                        if isAuthenticating {
                            ProgressView("Face IDで認証中...")
                                .font(.title2)
                        } else {
                            Color.clear // placeholder while triggering biometric auth
                        }
                    }
                } else {
                    // Show PIN entry if Face ID is disabled or biometric auth has been tried (and possibly failed)
                    VStack {
                        Spacer()
                        UnifiedPinPadView(
                            pin: $inputPIN,
                            maxDigits: 4,
                            errorMessage: showError ? "パスコードが間違っています" : nil,
                            instructionText: "パスコードを入力",
                            onComplete: { validatePIN() }
                        )
                        Spacer()
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onAppear {
                // Trigger biometric authentication once on appear if enabled
                if useFaceIDUnlock && !triedBiometric {
                    authenticateWithBiometricsOnly()
                }
            }
        }
    }

    private func authenticateWithBiometricsOnly() {
        if isAuthenticating {
            return
        }
        isAuthenticating = true

        let context = LAContext()
        var error: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
            context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "アプリのロックを解除します") { success, authError in
                DispatchQueue.main.async {
                    triedBiometric = true // Mark biometric as tried to prevent retry
                    if success {
                        isPresented = false
                    } else {
                        useFaceIDUnlock = false
                        showError = true
                    }
                    isAuthenticating = false
                }
            }
        } else {
            DispatchQueue.main.async {
                triedBiometric = true // Mark biometric as tried to prevent retry
                useFaceIDUnlock = false
                showError = true
                isAuthenticating = false
            }
        }
    }

    // --- PIN validation logic ---
    private func validatePIN() {
        let savedPIN = UserDefaults.standard.string(forKey: "appLockPassword") ?? ""
        if inputPIN == savedPIN {
            isPresented = false
        } else if inputPIN.count == 4 {
            showError = true
            inputPIN = ""
        }
    }
}
