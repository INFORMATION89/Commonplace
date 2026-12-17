import SwiftUI

/// Every size and spacing the app chooses. Fonts and colours are the system's.
enum DesignTokens {
    static let spacingSmall: CGFloat = 4
    static let spacing: CGFloat = 8
    static let spacingLarge: CGFloat = 16

    static let listMinWidth: CGFloat = 200
    static let listIdealWidth: CGFloat = 260
    static let listMaxWidth: CGFloat = 400

    static let windowMinWidth: CGFloat = 640
    static let windowMinHeight: CGFloat = 400
    static let windowWidth: CGFloat = 900
    static let windowHeight: CGFloat = 600

    static let noticeAnimation = Animation.default
}
