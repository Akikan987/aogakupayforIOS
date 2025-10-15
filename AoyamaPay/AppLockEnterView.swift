//
//  AppLockEnterView.swift
//  VWallet
//
//  Created by 金殷基 on 2025/04/20.
//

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

struct AppLockEnterView: View {
    @Binding var isPresented: Bool

    @AppStorage("useFaceIDUnlock") private var useFaceIDUnlock: Bool = false

    // --- Restored state for PIN entry UI ---
    @State private var inputPIN = ""
    @State private var showError = false

    var body: some View {
        ZStack {
            BlurView(style: .systemThinMaterial)
                .ignoresSafeArea()
            if useFaceIDUnlock {
                ProgressView()
            } else {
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
            if useFaceIDUnlock {
                authenticateWithSystemPasscode()
            }
        }
    }

    private func authenticateWithSystemPasscode() {
        let context = LAContext()
        var error: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "アプリのロックを解除します") { success, authError in
                DispatchQueue.main.async {
                    if success {
                        isPresented = false
                    } else {
                        // Optionally, show an error or retry
                        authenticateWithSystemPasscode()
                    }
                }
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
