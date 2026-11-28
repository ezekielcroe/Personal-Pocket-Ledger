//
//  StandardFormToolbar.swift
//  Pocket Ledger
//
//  Created by Zhi Zheng Yeo on 17/1/26.
//

import SwiftUI

// MARK: - 1. Thumb-Friendly Form Toolbar (Bottom Save, Top Cancel)

struct ThumbFriendlyFormToolbar: ViewModifier {
    let title: String
    let canSave: Bool
    let onSave: () -> Void
    let onCancel: () -> Void
    let onSaveAndNew: (() -> Void)? // Optional "Save and Add Another"
    /// What's missing, in plain words ("Choose a category"). Save stays
    /// tappable; tapping it while something is missing shows this instead
    /// of saving.
    let disabledReason: String?
    /// Allow swipe-to-dismiss. Forms pass true only while nothing has been
    /// entered, so a stray swipe can never throw away typed input.
    let allowsInteractiveDismiss: Bool

    /// Set once Save has been tapped with something missing, so the form
    /// doesn't complain before the person has tried to save.
    @State private var showsMissing = false

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
            }
            // Save sits at the bottom, within reach of a thumb.
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 12) {
                    if showsMissing && !canSave {
                        Label(disabledReason ?? "Fill in the required fields", systemImage: "exclamationmark.circle")
                            .font(.subheadline)
                            .foregroundStyle(Color.problem)
                            .frame(maxWidth: .infinity)
                    }

                    HStack(spacing: 12) {
                        if let onSaveAndNew {
                            Button { attempt(onSaveAndNew) } label: {
                                // The full label where it fits; a shorter
                                // one on narrow screens rather than "Save and add a…".
                                ViewThatFits(in: .horizontal) {
                                    Text("Save and Add Another")
                                    Text("Save and Add")
                                }
                                .lineLimit(1)
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                        }

                        Button { attempt(onSave) } label: {
                            Text("Save")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                    }
                    .controlSize(.large)
                    .fontWeight(.semibold)
                }
                .padding(16)
                .frame(maxWidth: .infinity)
                .background {
                    Color(.systemBackground)
                        .overlay(alignment: .top) { Divider() }
                        .ignoresSafeArea()
                }
            }
            .onChange(of: canSave) { _, nowValid in
                if nowValid { showsMissing = false }
            }
            .interactiveDismissDisabled(!allowsInteractiveDismiss)
    }

    /// Runs `action` when the form can save; otherwise says what's missing.
    private func attempt(_ action: () -> Void) {
        guard canSave else {
            showsMissing = true
            Haptics.notify(.warning)
            UIAccessibility.post(notification: .announcement,
                                 argument: disabledReason ?? "Fill in the required fields")
            return
        }
        action()
    }
}

// MARK: - Missing-field note

/// What's missing, shown in a form after Save was tapped too early. Used by
/// sheets whose Save sits in the navigation bar; Save itself stays tappable.
struct MissingFieldNote: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "exclamationmark.circle")
            .font(.subheadline)
            .foregroundStyle(Color.problem)
    }
}

// MARK: - Extensions for Easy Usage

extension View {
    /// Applies the Thumb-Friendly layout: Cancel at top, Big Save button at bottom.
    /// - Parameters:
    ///   - onSaveAndNew: Optional closure for "Save & Add Another" functionality
    func formToolbar(
        title: String,
        canSave: Bool = true,
        onSave: @escaping () -> Void,
        onCancel: @escaping () -> Void,
        onSaveAndNew: (() -> Void)? = nil,
        disabledReason: String? = nil,
        allowsInteractiveDismiss: Bool = false
    ) -> some View {
        modifier(ThumbFriendlyFormToolbar(
            title: title,
            canSave: canSave,
            onSave: onSave,
            onCancel: onCancel,
            onSaveAndNew: onSaveAndNew,
            disabledReason: disabledReason,
            allowsInteractiveDismiss: allowsInteractiveDismiss
        ))
    }
}

// MARK: - Reusable Input Components

// MARK: - Keyboard Helpers

extension View {
    /// Adds a toolbar with Math operators (+ - * /) and a Done button.
    /// - Parameter text: The binding to the specific text field string to append to.
    func mathPadToolbar(for text: Binding<String>) -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                // Math Operators Group
                HStack(spacing: 15) {
                    Button { text.wrappedValue.append("+") } label: {
                        Image(systemName: "plus")
                    }
                    Button { text.wrappedValue.append("-") } label: {
                        Image(systemName: "minus")
                    }
                    Button { text.wrappedValue.append("*") } label: {
                        Image(systemName: "multiply")
                    }
                    Button { text.wrappedValue.append("/") } label: {
                        Image(systemName: "divide")
                    }
                }
                .font(.body.weight(.semibold))
                
                Spacer()
                
                // Done Button
                Button("Done") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
                .fontWeight(.semibold)
            }
        }
    }
}
