import SwiftUI
import RecallDesignSystem

/// Единственная точка правды о соцсетях приложения. `verified` == аккаунт
/// реально создан и проверен вручную; невыверенные ссылки скрыты из UI,
/// чтобы «Follow us» не вёл на несуществующие профили.
/// Как включить: создайте аккаунт, проверьте URL в Brand.url и поставьте true.
enum SocialLinks {
    static let all: [(brand: SocialIcon.Brand, verified: Bool)] = [
        (.instagram, false),
        (.tiktok, false),
        (.youtube, false),
        (.facebook, false),
    ]

    static var verified: [SocialIcon.Brand] {
        all.filter(\.verified).map(\.brand)
    }
}

/// Соц-иконки в стиле app-icon (скруглённый квадрат с брендовым глифом).
/// Открывают профиль приложения в соответствующей соцсети.
struct SocialIcon: View {
    enum Brand: Hashable {
        case instagram, tiktok, youtube, facebook

        var url: URL? {
            switch self {
            case .instagram: return URL(string: "https://instagram.com/recall.app")
            case .tiktok:    return URL(string: "https://tiktok.com/@recall.app")
            case .youtube:   return URL(string: "https://youtube.com/@recall.app")
            case .facebook:  return URL(string: "https://facebook.com/recall.app")
            }
        }

        var accessibilityName: String {
            switch self {
            case .instagram: return "Instagram"
            case .tiktok:    return "TikTok"
            case .youtube:   return "YouTube"
            case .facebook:  return "Facebook"
            }
        }
    }
    let brand: Brand
    @Environment(\.openURL) private var openURL

    private let side: CGFloat = 56
    private let radius: CGFloat = 15

    var body: some View {
        Button {
            if let url = brand.url { openURL(url) }
        } label: {
            ZStack {
                background
                glyph
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Color.dsSeparator, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(brand.accessibilityName)
    }

    @ViewBuilder
    private var background: some View {
        switch brand {
        case .instagram:
            LinearGradient(
                colors: [Color(hex: 0xFEDA75), Color(hex: 0xFA7E1E), Color(hex: 0xD62976),
                         Color(hex: 0x962FBF), Color(hex: 0x4F5BD5)],
                startPoint: .bottomLeading, endPoint: .topTrailing
            )
        case .tiktok:
            Color.black
        case .youtube:
            Color(hex: 0xFF0000)
        case .facebook:
            Color(hex: 0x1877F2)
        }
    }

    @ViewBuilder
    private var glyph: some View {
        switch brand {
        case .instagram: instagramGlyph
        case .tiktok:    tiktokGlyph
        case .youtube:   PlayTriangle().fill(.white).frame(width: 18, height: 20)
        case .facebook:
            Text("f")
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .offset(y: 2)
        }
    }

    private var instagramGlyph: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(.white, lineWidth: 3)
                .frame(width: 30, height: 30)
            Circle().strokeBorder(.white, lineWidth: 3).frame(width: 13, height: 13)
            Circle().fill(.white).frame(width: 4, height: 4).offset(x: 8, y: -8)
        }
    }

    private var tiktokGlyph: some View {
        ZStack {
            Image(systemName: "music.note").font(.system(size: 24, weight: .black))
                .foregroundStyle(Color(hex: 0x25F4EE)).offset(x: -2, y: -1)
            Image(systemName: "music.note").font(.system(size: 24, weight: .black))
                .foregroundStyle(Color(hex: 0xFE2C55)).offset(x: 2, y: 1)
            Image(systemName: "music.note").font(.system(size: 24, weight: .black))
                .foregroundStyle(.white)
        }
    }
}

/// Треугольник «play» для иконки YouTube.
private struct PlayTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}
