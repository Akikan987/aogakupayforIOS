import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

public enum QRCodeGenerator {
    /// Generates a QR code UIImage for the given string.
    /// - Parameters:
    ///   - string: The source string to encode into the QR code.
    ///   - isDarkMode: If true, generates a QR suitable for dark mode (light code on dark background). For now, this toggles foreground/background colors.
    /// - Returns: A UIImage representing the QR code. Returns an empty UIImage on failure.
    public static func generateQRCode(from string: String, isDarkMode: Bool = false) -> UIImage {
        let data = Data(string.utf8)
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.setValue(data, forKey: "inputMessage")
        filter.correctionLevel = "Q" // higher error correction similar to previous implementation

        guard let outputImage = filter.outputImage else { return UIImage() }

        // Scale up the CIImage for better clarity
        let scale: CGFloat = 10
        let transformed = outputImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))

        // Apply colors depending on mode (codeColor on backgroundColor)
        let codeColor = isDarkMode ? CIColor.white : CIColor.black
        let backgroundColor = isDarkMode ? CIColor.black : CIColor.white
        let colorFilter = CIFilter.falseColor()
        colorFilter.inputImage = transformed
        colorFilter.color0 = codeColor
        colorFilter.color1 = backgroundColor

        guard let coloredImage = colorFilter.outputImage,
              let cgImage = context.createCGImage(coloredImage, from: coloredImage.extent) else {
            return UIImage()
        }
        return UIImage(cgImage: cgImage)
    }
}
