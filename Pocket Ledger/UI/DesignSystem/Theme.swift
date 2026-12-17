//
//  Theme.swift
//  Pocket Ledger
//
//  The app's colour and type roles. See .ux-profile.md at the project root:
//  one accent (Pocket Green, the asset catalogue's AccentColor) for things
//  you can tap, green for money in and orange for money out, a fixed set of
//  hues for the Insights flows, and red only when something is wrong.
//  The money and flow colours were checked for colour-blind separation and
//  contrast against the light and dark surfaces.
//

import SwiftUI
import UIKit

extension Color {
    /// Something is wrong and needs fixing: an overdrawn Debit account, a
    /// Limit over its limit, a balance long overdue for checking.
    static let problem = Color.red

    /// Worth a look soon, but nothing is wrong yet: a balance that hasn't
    /// been checked against the bank lately. Yellow, so it never reads as
    /// money out; always shown with an icon and words.
    static let caution = Color(light: 0xD39200, dark: 0xFAB219)

    /// Confirmed and fine: checked against the bank, a goal met, a debt
    /// paid off.
    static let confirmed = Color.accentColor

    // MARK: Money direction (text; meets 4.5:1 on both surfaces)

    /// Money coming in: income, and the inflow side of a figure.
    static let moneyIn = Color(light: 0x2E7D4F, dark: 0x5BBF7E)
    /// Money going out: spending.
    static let moneyOut = Color(light: 0xC2410C, dark: 0xF0814A)

    // MARK: Insights flows (marks: bars, dots, chart columns)

    /// The waterfall's marks, in column order: Income, Spent, Saved, Debt
    /// Paid, Left Over. Adjacent pairs sit at ΔE 6–8 for colour-blind
    /// readers, which is allowed only with a second cue: every column has
    /// its name on the axis and its amount as a label, with gaps between.
    /// Run the dataviz palette validator before changing any of these.
    static let flowSpent = Color(light: 0xEB6834, dark: 0xD95926)
    static let flowSaved = Color(light: 0x2A78D6, dark: 0x3987E5)
    /// 2.69:1 against white, so it always carries a visible label.
    static let flowDebtPaid = Color(light: 0xE87BA4, dark: 0xD55181)
    /// Income as a chart mark. Lighter than Pocket Green (ΔE about 11
    /// light, 9 dark), so a chart never looks tappable; text about money in
    /// keeps `moneyIn`.
    static let flowIncome = Color(light: 0x40A060, dark: 0x55B26F)
    /// Left Over shares the Income green: it's money you kept.
    static let flowLeftOver = flowIncome

    /// The spending heatmap, light to dark in light mode and dark to bright
    /// in dark mode. Lightness changes evenly at each step (OKLab L 0.94 →
    /// 0.54 light, 0.29 → 0.75 dark). Days with no spending use
    /// `chartEmptyCell` instead of the first step.
    static let heatmapRamp: [Color] = [
        Color(light: 0xFCE4D8, dark: 0x3D251B),
        Color(light: 0xF7BFA3, dark: 0x6E3622),
        Color(light: 0xF1956C, dark: 0xA2471F),
        Color(light: 0xE46A36, dark: 0xD95926),
        Color(light: 0xB5481B, dark: 0xF59062),
    ]

    // MARK: Chart furniture

    /// Gridlines: a solid hairline one step off the card surface.
    static let chartGrid = Color(.separator)
    /// Reference lines (Typical, median) and past values on strip charts.
    static let chartReference = Color.secondary
    static let chartEmptyCell = Color(.tertiarySystemFill)

    /// A colour with its own light and dark values.
    init(light: UInt32, dark: UInt32) {
        func ui(_ hex: UInt32) -> UIColor {
            UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                    green: CGFloat((hex >> 8) & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255,
                    alpha: 1)
        }
        self.init(UIColor { $0.userInterfaceStyle == .dark ? ui(dark) : ui(light) })
    }
}

extension Font {
    /// The one large figure on a screen: an account's balance, the amount
    /// being entered, a transaction's amount.
    static let heroAmount = Font.largeTitle.weight(.semibold).monospacedDigit()

    /// Amounts in list rows, aligned by fixed-width digits.
    static let rowAmount = Font.body.monospacedDigit()
}

/// The fixed motion durations from the UX profile (100, 150, 200, 300ms).
enum Motion {
    static let quick: Double = 0.15
    static let standard: Double = 0.2
    static let large: Double = 0.3

    /// Something appearing or changing: ease-out.
    static let enter = Animation.easeOut(duration: standard)
    /// Something leaving: ease-in, a little quicker.
    static let exit = Animation.easeIn(duration: quick)

    /// `animation`, or nil (an instant change) when Reduce Motion is on.
    static func respectingReduceMotion(_ animation: Animation?) -> Animation? {
        UIAccessibility.isReduceMotionEnabled ? nil : animation
    }
}

/// `withAnimation`, but instant when Reduce Motion is on. Every animated
/// change in the app goes through this.
@discardableResult
func withMotion<Result>(_ animation: Animation? = Motion.enter,
                        _ body: () throws -> Result) rethrows -> Result {
    try withAnimation(Motion.respectingReduceMotion(animation), body)
}
