import SwiftUI

/// Keeps symbols at their intrinsic size inside the header's left column.
/// Spacing contracts first; additional tabs scroll within that column instead
/// of overflowing into the physical camera notch or collapsing their images.
struct AdaptiveTabRow: View {
    static let buttonWidth: CGFloat = 26
    let itemCount: Int
    let selectedID: String?
    private let content: (CGFloat) -> AnyView

    init<Content: View>(itemCount: Int, selectedID: String?, @ViewBuilder content: @escaping (CGFloat) -> Content) {
        self.itemCount = itemCount
        self.selectedID = selectedID
        self.content = { AnyView(content($0)) }
    }

    var body: some View {
        GeometryReader { geometry in
            let gaps = CGFloat(max(1, itemCount - 1))
            let availableSpacing = (geometry.size.width - CGFloat(itemCount) * Self.buttonWidth) / gaps
            let spacing = min(24, max(2, availableSpacing))
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    content(spacing)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .scrollIndicators(.hidden)
                .onAppear {
                    if let selectedID { proxy.scrollTo(selectedID, anchor: .center) }
                }
                .onChange(of: geometry.size.width) { _, _ in
                    if let selectedID { proxy.scrollTo(selectedID, anchor: .center) }
                }
                .onChange(of: itemCount) { _, _ in
                    if let selectedID { proxy.scrollTo(selectedID, anchor: .center) }
                }
                .onChange(of: selectedID) { _, id in
                    if let id {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            proxy.scrollTo(id, anchor: .center)
                        }
                    }
                }
            }
        }
        .frame(height: Self.buttonWidth)
    }
}
