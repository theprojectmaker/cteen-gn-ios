import SwiftUI

/// A section heading with a small "See all" on the right that jumps to a tab.
struct SectionHeader: View {
    let title: String
    let color: Color
    var link: String = "See all"
    let go: () -> Void
    var body: some View {
        ZStack(alignment: .trailing) {
            SectionTitle(title, color: color)
            Button(action: go) {
                HStack(spacing: 4) {
                    Text(link.uppercased()).font(blockFont(15))
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .black))
                }
                .foregroundStyle(color)
                .frame(height: 44).padding(.leading, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .padding(.trailing, 20)
        }
    }
}
