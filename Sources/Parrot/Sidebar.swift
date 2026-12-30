import SwiftUI

/// Where you can go, on the left. Collapses with the button beside the window controls.
struct Sidebar: View {
    static let width: CGFloat = 224
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 9) {
                ParrotHead(open: 0.75).frame(width: 34, height: 31)
                Text("Parrot").sans(20, 600).tracking(-0.4)
            }
            .padding(.leading, 12).padding(.top, 62).padding(.bottom, 20)
            .accessibilityElement(children: .combine)

            NavItem(symbol: "house", title: "Home", pane: .home)
            NavItem(symbol: "chart.bar", title: "Insights", pane: .insights)
            NavItem(symbol: "character.book.closed", title: "Dictionary", pane: .words)
            NavItem(symbol: "globe", title: "Languages", pane: .languages)
            Spacer(minLength: 16)
            NavItem(symbol: "gearshape", title: "Settings", pane: .settings)
        }
        .padding(.horizontal, 12).padding(.bottom, 14)
        .frame(width: Self.width).frame(maxHeight: .infinity)
    }
}

private struct NavItem: View {
    let symbol: String, title: String, pane: Pane
    @EnvironmentObject var router: Router
    @State private var over = false

    var body: some View {
        let on = router.pane == pane
        Button { router.pane = pane } label: {
            HStack(spacing: 11) {
                Image(systemName: symbol).font(.system(size: 15, weight: .medium)).frame(width: 22)
                Text(title).font(Fonts.sans(14.5, on ? 600 : 500))
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.ink).padding(.horizontal, 12).frame(height: 40)
            .background(on ? Theme.panel : over ? Theme.panel.opacity(0.45) : .clear, in: .rect(cornerRadius: 12))
            .contentShape(.rect)
        }
        .buttonStyle(.plain).onHover { over = $0 }.animation(Theme.fast, value: over)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
