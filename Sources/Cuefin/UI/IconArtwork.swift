import SwiftUI

struct IconArtwork: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 188, style: .continuous)
                .fill(LinearGradient(colors: [.white, Color(red: 0.89, green: 0.94, blue: 1)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 188, style: .continuous)
                    .strokeBorder(Color.white, lineWidth: 7))
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.2), radius: 20, y: 14)
            Fin().frame(width: 602, height: 602)
                .shadow(color: Color.ocean.opacity(0.25), radius: 25, y: 20)
                .rotationEffect(.degrees(6)).offset(x: 18, y: 25)
            Image(systemName: "sparkle")
                .font(.system(size: 132, weight: .medium))
                .foregroundStyle(Color.ocean)
                .offset(x: 220, y: -226)
        }.frame(width: 1024, height: 1024)
    }

    @MainActor static func write(to url: URL) throws {
        let renderer = ImageRenderer(content: IconArtwork())
        renderer.scale = 1
        guard let image = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { throw AppIssue("Icon render failed.") }
        try data.write(to: url)
    }
}
