import SwiftUI

/// ピンコード用の共通キーパッドView（iOS26新UI対応・バイブ等も考慮）
struct UnifiedPinPadView: View {
    @Binding var pin: String
    var maxDigits: Int = 4
    var errorMessage: String?
    var instructionText: String
    var onComplete: (() -> Void)?

    @State private var isError: Bool = false
    @State private var currentlyPressed: String? = nil
    @Namespace private var dotAnim

    let buttonRows: [[String]] = [
        ["1","2","3"], ["4","5","6"], ["7","8","9"], ["","0","⌫"]
    ]

    var body: some View {
        VStack(spacing: 32) {
            Spacer().frame(height: 40)

            Group {
                if let errorMessage, isError {
                    Text(errorMessage)
                        .font(.title2.weight(.semibold))
                        .foregroundColor(.red)
                        .padding(.bottom, 12)
                } else {
                    Text(instructionText)
                        .font(.title2.weight(.semibold))
                        .foregroundColor(.primary)
                        .padding(.bottom, 12)
                }
            }

            // 入力ドット
            HStack(spacing: 18) {
                ForEach(0..<maxDigits, id: \.self) { idx in
                    Circle()
                        .fill(isError ? Color.red : (idx < pin.count ? Color.primary : Color.secondary.opacity(0.25)))
                        .frame(width: 16, height: 16)
                        .matchedGeometryEffect(id: idx, in: dotAnim)
                        .animation(.easeInOut(duration: 0.15), value: pin)
                }
            }
            .padding(.bottom, 12)

            Spacer().frame(height: 16)

            // キーパッド
            VStack(spacing: 16) {
                ForEach(buttonRows, id: \.self) { row in
                    HStack(spacing: 32) {
                        ForEach(row, id: \.self) { key in
                            if key == "" {
                                Color.clear.frame(width: 84, height: 84)
                            } else {
                                Button(action: {
                                    handleInput(key)
                                }) {
                                    ZStack {
                                        Circle()
                                            .fill(currentlyPressed == key ? Color(.systemGray4) : Color(.systemGray6))
                                            .frame(width: 84, height: 84)
                                            .shadow(color: Color(.black).opacity(0.08), radius: 3, x: 0, y: 1)
                                        if key == "⌫" {
                                            Image(systemName: "delete.left")
                                                .font(.system(size: 30, weight: .semibold))
                                                .foregroundColor(.primary)
                                        } else {
                                            Text(key)
                                                .font(.system(size: 32, weight: .semibold))
                                                .foregroundColor(.primary)
                                        }
                                    }
                                    .scaleEffect(currentlyPressed == key ? 0.92 : 1.0)
                                    .animation(.easeOut(duration: 0.14), value: currentlyPressed == key)
                                }
                                .buttonStyle(.plain)
                                .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in
                                    currentlyPressed = key
                                }.onEnded { _ in
                                    currentlyPressed = nil
                                })
                            }
                        }
                    }
                }
            }
            .padding(.bottom, 8)

            Spacer()
        }
        .padding(.horizontal, 22)
        .onChange(of: pin) {
            if pin.count == maxDigits {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    isError = errorMessage != nil && !errorMessage!.isEmpty
                    if !isError {
                        onComplete?()
                    }
                }
            } else {
                isError = false
            }
        }
    }

    private func handleInput(_ input: String) {
        switch input {
        case "⌫":
            if !pin.isEmpty { pin.removeLast() }
        case "0"..."9":
            if pin.count < maxDigits { pin.append(input) }
        default:
            break
        }
    }
}

