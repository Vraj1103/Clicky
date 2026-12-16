import SwiftUI

private struct Glint: Shape {
    func path(in rect: CGRect) -> Path {
        var shape = Path()
        let x = rect.midX, y = rect.midY
        let w = rect.width, h = rect.height
        shape.move(to: CGPoint(x: x, y: rect.minY))
        shape.addCurve(to: CGPoint(x: rect.maxX, y: y),
                       control1: CGPoint(x: x + w*0.09, y: y - h*0.1),
                       control2: CGPoint(x: x + w*0.1, y: y - h*0.09))
        shape.addCurve(to: CGPoint(x: x, y: rect.maxY),
                       control1: CGPoint(x: x + w*0.1, y: y + h*0.09),
                       control2: CGPoint(x: x + w*0.09, y: y + h*0.1))
        shape.addCurve(to: CGPoint(x: rect.minX, y: y),
                       control1: CGPoint(x: x - w*0.09, y: y + h*0.1),
                       control2: CGPoint(x: x - w*0.1, y: y + h*0.09))
        shape.addCurve(to: CGPoint(x: x, y: rect.minY),
                       control1: CGPoint(x: x - w*0.1, y: y - h*0.09),
                       control2: CGPoint(x: x - w*0.09, y: y - h*0.1))
        shape.closeSubpath()
        return shape
    }
}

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
            Glint().fill(Color.ocean)
                .overlay(Glint().stroke(Color.ocean, style: StrokeStyle(lineWidth: 12, lineJoin: .round)))
                .frame(width: 116, height: 116)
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
