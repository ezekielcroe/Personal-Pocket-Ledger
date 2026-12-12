//
//  NarrowWindowLayout.swift
//  Pocket Ledger
//
//  Lays out list-and-detail screens as a single stack when the window is
//  too narrow for both columns.
//

import SwiftUI

/// The narrowest window, in points, that shows a list and its detail side
/// by side. Below it a regular-width NavigationSplitView puts the list
/// behind a sidebar button and opens on the empty detail pane. An unfolded
/// iPhone Duo gives a tab about 669 points wide held upright, which stacks,
/// and about 867 points on its side, which keeps both columns.
private let minimumSideBySideWidth: CGFloat = 800

private struct StacksWhenNarrow: ViewModifier {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    /// The window width, once it has been measured.
    @State private var width: CGFloat?

    private var isTooNarrowForColumns: Bool {
        guard let width else { return false }
        return width < minimumSideBySideWidth
    }

    func body(content: Content) -> some View {
        content
            // A compact size class collapses the split view into a push
            // navigation stack, the same layout as the cover screen.
            .environment(\.horizontalSizeClass,
                         isTooNarrowForColumns ? .compact : horizontalSizeClass)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { newWidth in
                width = newWidth
            }
    }
}

extension View {
    /// Shows a list-and-detail screen as one stack, as on the cover screen,
    /// whenever the window is too narrow to fit both columns.
    func stacksWhenNarrow() -> some View {
        modifier(StacksWhenNarrow())
    }
}
