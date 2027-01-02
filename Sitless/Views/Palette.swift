import SwiftUI

/// Every color in the app: black, white and grays, adapting to dark mode. The three timeline states
/// differ in lightness alone, so they stay distinct for people who don't see color.
enum Palette {
    /// Numbers, controls and time on your feet.
    static let ink = Color.primary
    /// Sitting time in the timeline.
    static let mid = Color(uiColor: .systemGray)
    /// Asleep or unknown time, and inactive marks.
    static let faint = Color(uiColor: .systemGray4)
    /// Text on a control filled with `ink`.
    static let onInk = Color(uiColor: .systemBackground)
    /// A switch that is on. Its knob is always white, so it can't use `ink` in dark mode.
    static let switchOn = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? .systemGray : .black })
}
