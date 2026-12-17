//
//  EditTemplateView.swift
//  Pocket Ledger
//
//  Created by Zhi Zheng Yeo on 17/1/26.
//


import SwiftUI

/// Name, account and reminder of a template. A template always has an
/// account its type allows; it's what places it in the Add tab.
struct EditTemplateView: View {
    @EnvironmentObject var transactionStore: TransactionStore
    @EnvironmentObject var accountStore: AccountStore
    @Environment(\.dismiss) var dismiss
    
    @State var template: TransactionTemplate
    
    // Schedule State
    @State private var enableReminder: Bool = false
    @State private var frequency: ReminderSchedule.Frequency = .daily
    @State private var reminderTime: Date = Date()
    @State private var dayOfWeek: Int = 2 // Monday
    @State private var dayOfMonth: Int = 1
    
    init(template: TransactionTemplate) {
        _template = State(initialValue: template)
        
        // Initialize state from existing schedule if present
        if let schedule = template.reminderSchedule {
            _enableReminder = State(initialValue: true)
            _frequency = State(initialValue: schedule.frequency)
            _dayOfWeek = State(initialValue: schedule.dayOfWeek ?? 2)
            _dayOfMonth = State(initialValue: schedule.dayOfMonth ?? 1)
            
            let calendar = Calendar.current
            var components = DateComponents()
            components.hour = schedule.hour
            components.minute = schedule.minute
            let date = calendar.date(from: components) ?? Date()
            _reminderTime = State(initialValue: date)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Name") {
                        TextField("e.g. Salary", text: $template.name)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Type", value: template.type.rawValue.capitalized)
                    Picker(template.type == .inflow ? "Into" : "From", selection: $template.accountID) {
                        if !hasUsableAccount {
                            Text("Choose").tag(UUID?.none)
                        }
                        ForEach(sourceAccounts) { account in
                            Text(account.name).tag(Optional(account.id))
                        }
                    }
                    if template.type == .transfer {
                        Picker("To", selection: $template.transferTargetAccountID) {
                            Text("Ask Each Time").tag(UUID?.none)
                            ForEach(transferTargets) { account in
                                Text(account.name).tag(Optional(account.id))
                            }
                        }
                    }
                } header: {
                    Text("Template Details")
                } footer: {
                    Text("The template appears under this account in the Add tab. To change the type, save a new template from the form.")
                }

                Section(header: Text("Reminder")) {
                    Toggle("Remind Me", isOn: $enableReminder)
                    
                    if enableReminder {
                        Picker("Frequency", selection: $frequency) {
                            ForEach(ReminderSchedule.Frequency.allCases) { freq in
                                Text(freq.rawValue).tag(freq)
                            }
                        }
                        
                        if frequency == .weekly {
                            Picker("Day", selection: $dayOfWeek) {
                                Text("Sunday").tag(1)
                                Text("Monday").tag(2)
                                Text("Tuesday").tag(3)
                                Text("Wednesday").tag(4)
                                Text("Thursday").tag(5)
                                Text("Friday").tag(6)
                                Text("Saturday").tag(7)
                            }
                        }
                        
                        if frequency == .monthly {
                            Picker("Day of Month", selection: $dayOfMonth) {
                                ForEach(1...31, id: \.self) { day in
                                    Text("\(day)").tag(day)
                                }
                            }
                        }
                        
                        DatePicker("Time", selection: $reminderTime, displayedComponents: .hourAndMinute)
                    }
                }
                
                if enableReminder {
                    Section {
                        Text(reminderNote)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .formToolbar(title: "Edit Template",
                         canSave: saveBlockedReason == nil,
                         onSave: { save() },
                         onCancel: { dismiss() },
                         disabledReason: saveBlockedReason)
            // An archived or no-longer-allowed account shows as "Choose".
            .onAppear {
                if !hasUsableAccount { template.accountID = nil }
                if let target = template.transferTargetAccountID,
                   !transferTargets.contains(where: { $0.id == target }) {
                    template.transferTargetAccountID = nil
                }
            }
            .onChange(of: template.accountID) { _, newID in
                if template.transferTargetAccountID == newID { template.transferTargetAccountID = nil }
            }
        }
    }
    
    private var sourceAccounts: [Account] {
        EntryChoices.sourceAccounts(for: template.type, in: accountStore.accounts)
    }

    private var transferTargets: [Account] {
        accountStore.accounts.filter { !$0.isArchived && $0.id != template.accountID }
    }

    private var hasUsableAccount: Bool {
        EntryChoices.hasUsableAccount(template, accounts: accountStore.accounts)
    }

    private var saveBlockedReason: String? {
        if template.name.trimmedName.isEmpty { return "Enter a template name" }
        if !hasUsableAccount { return "Choose an account" }
        return nil
    }

    private var reminderNote: String {
        var note = "Pocket Ledger will send a notification: 'Time to record: \(template.name)'"
        if frequency == .monthly && dayOfMonth > 28 {
            note += ". In months without a \(dayOfMonth)th, it comes on the last day of the month."
        }
        return note
    }
    
    private func save() {
        if enableReminder {
            let components = Calendar.current.dateComponents([.hour, .minute], from: reminderTime)
            let schedule = ReminderSchedule(
                frequency: frequency,
                hour: components.hour ?? 9,
                minute: components.minute ?? 0,
                dayOfWeek: frequency == .weekly ? dayOfWeek : nil,
                dayOfMonth: frequency == .monthly ? dayOfMonth : nil
            )
            template.reminderSchedule = schedule
        } else {
            template.reminderSchedule = nil
        }
        
        transactionStore.updateTemplate(template)
        dismiss()
    }
}
