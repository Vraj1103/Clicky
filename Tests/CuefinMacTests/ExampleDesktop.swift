import AppKit
import CuefinCore
import SwiftUI
@testable import CuefinKit

/// A test illustration for the README. The example document is fictional. The panel, pointing
/// layer and companion use the same views that ship with the app. No window capture is involved.
struct ExampleDesktop: View {
    @ObservedObject var model: Companion
    let drawing: Drawing

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(red: 0.74, green: 0.85, blue: 1),
                                    Color(red: 0.90, green: 0.92, blue: 1),
                                    Color(red: 0.89, green: 0.83, blue: 1)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Dots(spacing: 20).opacity(0.63)
            exampleDocument.frame(width: 665, height: 585).background(.white)
                .clipShape(RoundedRectangle(cornerRadius: 19))
                .shadow(color: Color.indigo.opacity(0.15), radius: 30, y: 16)
                .offset(x: 500, y: 78)
            MarkLayer(drawing: drawing, display: drawing.areas[0].display, color: .ocean, animate: false)
            CursorView(face: CursorFace()).position(x: 1158, y: 136)
            Panel(model: model).frame(width: 434, height: 658)
                .shadow(color: Color.indigo.opacity(0.19), radius: 24, y: 16)
                .offset(x: 39, y: 36)
        }
        .frame(width: 1210, height: 730)
        .environment(\.colorScheme, .light)
    }

    // A window deliberately offset from the top right. This input has no arrows or chat panel.
    // The toolbar center for Share is (48 + 631, 62 + 30) within the 960 by 704 desktop.
    var visionFixture: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(red: 0.74, green: 0.85, blue: 1),
                                    Color(red: 0.89, green: 0.83, blue: 1)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            exampleDocument.frame(width: 665, height: 585).background(.white)
                .clipShape(RoundedRectangle(cornerRadius: 19))
                .shadow(color: Color.indigo.opacity(0.15), radius: 22, y: 12)
                .offset(x: 48, y: 62)
        }.frame(width: 960, height: 704)
    }

    private var exampleDocument: some View {
        VStack(spacing: 0) {
            HStack(spacing: 9) {
                ForEach([Color.red, .orange, .green], id: \.self) { color in
                    Circle().fill(color.opacity(0.83)).frame(width: 12, height: 12)
                }
                Divider().frame(height: 16).padding(.horizontal, 10)
                Image(systemName: "sidebar.left").foregroundStyle(.secondary)
                Spacer()
                Image(systemName: "doc.text").foregroundStyle(.secondary)
                Text("Coast route").font(.rounded(14, .semibold))
                Spacer()
                Image(systemName: "person.2").padding(.trailing, 14)
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 18, weight: .medium))
                    .frame(width: 24)
            }
            .padding(.horizontal, 22).frame(height: 60)
            Divider()
            VStack(alignment: .leading, spacing: 16) {
                Coastline().frame(height: 178)
                    .clipShape(RoundedRectangle(cornerRadius: 13))
                    .padding(.bottom, 5)
                Text("A weekend by the sea")
                    .font(.rounded(33, .bold)).tracking(-0.8)
                HStack(spacing: 6) {
                    Image(systemName: "calendar")
                    Text("Saturday – Sunday")
                    Text("  ·  ")
                    Image(systemName: "map")
                    Text("Big Sur, California")
                }.font(.rounded(14, .medium)).foregroundStyle(.secondary)
                Divider().padding(.vertical, 5)
                ForEach(["Meet at the trailhead", "Pack lunch and water", "Find a sunset spot"], id: \.self) { title in
                    HStack(spacing: 13) {
                        Image(systemName: title.first == "M" ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(title.first == "M" ? Color.ocean : .gray.opacity(0.65))
                            .font(.system(size: 18))
                        Text(title).font(.rounded(16, .medium))
                    }
                }
                Spacer(minLength: 0)
            }.padding(.horizontal, 42).padding(.top, 28)
        }.foregroundStyle(Color(white: 0.16))
    }
}
