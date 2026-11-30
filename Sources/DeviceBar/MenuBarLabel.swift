import SwiftUI

/// The menu bar icon: idle glyph, or the running command's animation, then a tick or a cross.
struct MenuBarLabel: View {
    let store: DeviceStore

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(nsImage: MenuBarIcon.image(for: store.iconState, frame: store.iconFrame, reduceMotion: reduceMotion))
            .task { await store.startAutoRefresh() }
    }
}
