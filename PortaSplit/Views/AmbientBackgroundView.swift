import SwiftUI

enum ModeTheme {
    static func accent(powerOn: Bool, mode: OperationalMode) -> Color {
        guard powerOn else { return Color(red: 0.48, green: 0.56, blue: 0.68) }
        switch mode {
        case .cool:
            return Color(red: 0.14, green: 0.72, blue: 0.98)
        case .heat:
            return Color(red: 1.00, green: 0.46, blue: 0.18)
        case .dry, .smartDry:
            return Color(red: 0.24, green: 0.78, blue: 0.72)
        case .fanOnly:
            return Color(red: 0.34, green: 0.80, blue: 0.64)
        case .auto:
            return Color(red: 0.46, green: 0.52, blue: 0.98)
        }
    }

    static func gradientColors(powerOn: Bool, mode: OperationalMode) -> [Color] {
        guard powerOn else {
            return [Color(red: 0.42, green: 0.50, blue: 0.62), Color(red: 0.56, green: 0.64, blue: 0.76)]
        }
        switch mode {
        case .cool:
            return [Color(red: 0.10, green: 0.52, blue: 0.98), Color(red: 0.24, green: 0.88, blue: 0.98)]
        case .heat:
            return [Color(red: 0.96, green: 0.30, blue: 0.14), Color(red: 1.00, green: 0.68, blue: 0.24)]
        case .dry, .smartDry:
            return [Color(red: 0.12, green: 0.58, blue: 0.74), Color(red: 0.36, green: 0.86, blue: 0.74)]
        case .fanOnly:
            return [Color(red: 0.16, green: 0.66, blue: 0.56), Color(red: 0.46, green: 0.90, blue: 0.72)]
        case .auto:
            return [Color(red: 0.34, green: 0.42, blue: 0.96), Color(red: 0.22, green: 0.78, blue: 0.94)]
        }
    }
}

struct AmbientBackgroundView: View {
    @Environment(\.colorScheme) private var colorScheme
    let powerOn: Bool
    let mode: OperationalMode

    var body: some View {
        MeshGradient(
            width: 3,
            height: 3,
            points: [
                SIMD2(0.0, 0.0), SIMD2(0.5, 0.0), SIMD2(1.0, 0.0),
                SIMD2(0.0, 0.5), SIMD2(0.55, 0.42), SIMD2(1.0, 0.5),
                SIMD2(0.0, 1.0), SIMD2(0.5, 1.0), SIMD2(1.0, 1.0),
            ],
            colors: meshColors
        )
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.75), value: powerOn)
        .animation(.easeInOut(duration: 0.75), value: mode)
    }

    private var meshColors: [Color] {
        let isDark = colorScheme == .dark
        if !powerOn {
            if isDark {
                return [
                    Color(red: 0.05, green: 0.07, blue: 0.12),
                    Color(red: 0.08, green: 0.11, blue: 0.17),
                    Color(red: 0.06, green: 0.08, blue: 0.13),
                    Color(red: 0.06, green: 0.09, blue: 0.15),
                    Color(red: 0.11, green: 0.15, blue: 0.23),
                    Color(red: 0.07, green: 0.10, blue: 0.16),
                    Color(red: 0.04, green: 0.05, blue: 0.09),
                    Color(red: 0.06, green: 0.08, blue: 0.12),
                    Color(red: 0.04, green: 0.06, blue: 0.10),
                ]
            } else {
                return [
                    Color(red: 0.88, green: 0.91, blue: 0.95),
                    Color(red: 0.93, green: 0.95, blue: 0.98),
                    Color(red: 0.86, green: 0.90, blue: 0.95),
                    Color(red: 0.91, green: 0.94, blue: 0.97),
                    Color(red: 0.83, green: 0.88, blue: 0.94),
                    Color(red: 0.89, green: 0.92, blue: 0.96),
                    Color(red: 0.84, green: 0.87, blue: 0.92),
                    Color(red: 0.89, green: 0.92, blue: 0.96),
                    Color(red: 0.85, green: 0.89, blue: 0.94),
                ]
            }
        }

        switch mode {
        case .cool:
            return isDark
                ? [
                    Color(red: 0.03, green: 0.09, blue: 0.20),
                    Color(red: 0.04, green: 0.18, blue: 0.34),
                    Color(red: 0.03, green: 0.12, blue: 0.24),
                    Color(red: 0.04, green: 0.16, blue: 0.32),
                    Color(red: 0.08, green: 0.34, blue: 0.52),
                    Color(red: 0.05, green: 0.20, blue: 0.36),
                    Color(red: 0.02, green: 0.06, blue: 0.14),
                    Color(red: 0.04, green: 0.12, blue: 0.24),
                    Color(red: 0.03, green: 0.08, blue: 0.16),
                ]
                : [
                    Color(red: 0.78, green: 0.90, blue: 0.99),
                    Color(red: 0.84, green: 0.95, blue: 1.00),
                    Color(red: 0.74, green: 0.88, blue: 0.98),
                    Color(red: 0.82, green: 0.93, blue: 0.99),
                    Color(red: 0.66, green: 0.87, blue: 0.98),
                    Color(red: 0.79, green: 0.92, blue: 0.99),
                    Color(red: 0.86, green: 0.94, blue: 0.99),
                    Color(red: 0.78, green: 0.91, blue: 0.98),
                    Color(red: 0.84, green: 0.93, blue: 0.99),
                ]

        case .heat:
            return isDark
                ? [
                    Color(red: 0.16, green: 0.07, blue: 0.05),
                    Color(red: 0.28, green: 0.11, blue: 0.06),
                    Color(red: 0.18, green: 0.08, blue: 0.05),
                    Color(red: 0.24, green: 0.10, blue: 0.05),
                    Color(red: 0.44, green: 0.18, blue: 0.08),
                    Color(red: 0.26, green: 0.12, blue: 0.06),
                    Color(red: 0.10, green: 0.04, blue: 0.04),
                    Color(red: 0.16, green: 0.07, blue: 0.05),
                    Color(red: 0.11, green: 0.05, blue: 0.04),
                ]
                : [
                    Color(red: 0.99, green: 0.88, blue: 0.80),
                    Color(red: 1.00, green: 0.92, blue: 0.84),
                    Color(red: 0.98, green: 0.84, blue: 0.75),
                    Color(red: 0.99, green: 0.90, blue: 0.82),
                    Color(red: 0.98, green: 0.79, blue: 0.66),
                    Color(red: 0.99, green: 0.87, blue: 0.78),
                    Color(red: 0.98, green: 0.91, blue: 0.86),
                    Color(red: 0.97, green: 0.86, blue: 0.78),
                    Color(red: 0.99, green: 0.90, blue: 0.84),
                ]

        case .dry, .smartDry:
            return isDark
                ? [
                    Color(red: 0.04, green: 0.12, blue: 0.16),
                    Color(red: 0.06, green: 0.22, blue: 0.26),
                    Color(red: 0.04, green: 0.14, blue: 0.18),
                    Color(red: 0.05, green: 0.18, blue: 0.22),
                    Color(red: 0.10, green: 0.34, blue: 0.36),
                    Color(red: 0.06, green: 0.20, blue: 0.24),
                    Color(red: 0.03, green: 0.08, blue: 0.11),
                    Color(red: 0.05, green: 0.14, blue: 0.17),
                    Color(red: 0.03, green: 0.09, blue: 0.12),
                ]
                : [
                    Color(red: 0.82, green: 0.95, blue: 0.94),
                    Color(red: 0.88, green: 0.97, blue: 0.96),
                    Color(red: 0.78, green: 0.93, blue: 0.92),
                    Color(red: 0.84, green: 0.96, blue: 0.94),
                    Color(red: 0.70, green: 0.91, blue: 0.88),
                    Color(red: 0.82, green: 0.95, blue: 0.93),
                    Color(red: 0.88, green: 0.96, blue: 0.95),
                    Color(red: 0.82, green: 0.94, blue: 0.92),
                    Color(red: 0.86, green: 0.96, blue: 0.94),
                ]

        case .fanOnly:
            return isDark
                ? [
                    Color(red: 0.04, green: 0.12, blue: 0.11),
                    Color(red: 0.06, green: 0.22, blue: 0.19),
                    Color(red: 0.05, green: 0.14, blue: 0.13),
                    Color(red: 0.06, green: 0.19, blue: 0.16),
                    Color(red: 0.11, green: 0.36, blue: 0.29),
                    Color(red: 0.06, green: 0.20, blue: 0.17),
                    Color(red: 0.03, green: 0.08, blue: 0.07),
                    Color(red: 0.05, green: 0.14, blue: 0.12),
                    Color(red: 0.03, green: 0.09, blue: 0.08),
                ]
                : [
                    Color(red: 0.84, green: 0.96, blue: 0.91),
                    Color(red: 0.89, green: 0.98, blue: 0.94),
                    Color(red: 0.80, green: 0.94, blue: 0.88),
                    Color(red: 0.86, green: 0.96, blue: 0.92),
                    Color(red: 0.72, green: 0.92, blue: 0.84),
                    Color(red: 0.84, green: 0.95, blue: 0.90),
                    Color(red: 0.89, green: 0.97, blue: 0.93),
                    Color(red: 0.84, green: 0.95, blue: 0.90),
                    Color(red: 0.88, green: 0.96, blue: 0.92),
                ]

        case .auto:
            return isDark
                ? [
                    Color(red: 0.07, green: 0.08, blue: 0.22),
                    Color(red: 0.11, green: 0.15, blue: 0.36),
                    Color(red: 0.06, green: 0.12, blue: 0.26),
                    Color(red: 0.09, green: 0.13, blue: 0.30),
                    Color(red: 0.18, green: 0.24, blue: 0.50),
                    Color(red: 0.09, green: 0.19, blue: 0.36),
                    Color(red: 0.04, green: 0.06, blue: 0.14),
                    Color(red: 0.07, green: 0.10, blue: 0.22),
                    Color(red: 0.04, green: 0.07, blue: 0.15),
                ]
                : [
                    Color(red: 0.84, green: 0.87, blue: 0.99),
                    Color(red: 0.88, green: 0.92, blue: 1.00),
                    Color(red: 0.80, green: 0.90, blue: 0.98),
                    Color(red: 0.86, green: 0.89, blue: 0.99),
                    Color(red: 0.74, green: 0.82, blue: 0.98),
                    Color(red: 0.82, green: 0.91, blue: 0.99),
                    Color(red: 0.88, green: 0.91, blue: 0.99),
                    Color(red: 0.84, green: 0.89, blue: 0.98),
                    Color(red: 0.87, green: 0.92, blue: 0.99),
                ]
        }
    }
}
