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

    /// The four places money goes, in the order they sit in the bar. Each
    /// neighbour pair is distinct for colour-blind readers; labels and
    /// amounts always sit beside them.
    static let flowSpent = Color(light: 0xEB6834, dark: 0xD95926)
    static let flowSaved = Color(light: 0x2A78D6, dark: 0x3987E5)
    static let flowDebtPaid = Color(light: 0xE87BA4, dark: 0xD55181)
    static let flowLeftOver = Color(light: 0x2E7D4F, dark: 0x5BBF7E)
    /// Income as a chart mark: the same green as money in.
    static let flowIncome = Color.moneyIn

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
