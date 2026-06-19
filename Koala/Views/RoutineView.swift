import SwiftUI

struct RoutineView: View {
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var subscriptions: SubscriptionStore
    @StateObject private var reminders = ReminderService()
    @State private var paywallFeature: PremiumFeature?

    private var wakeBinding: Binding<Date> {
        Binding(
            get: { store.alarmSettings.wakeDate },
            set: { store.setWakeTime($0) }
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    KoalaHeader(
                        eyebrow: "Routine",
                        title: "Small habits",
                        subtitle: "Choose the behaviors that make sleep easier, then check them off without turning rest into homework.",
                        symbol: "checklist.checked"
                    )

                    alarmPanel

                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle("Today")
                        ForEach(store.habits) { habit in
                            HabitRow(habit: habit) {
                                store.toggleHabit(habit)
                            }
                        }
                    }

                    if subscriptions.hasPremium {
                        guidedPlanPanel
                    } else {
                        PremiumLockedPanel(feature: .guidedPlans) {
                            paywallFeature = .guidedPlans
                        }
                    }
                }
                .padding(20)
                .padding(.bottom, 24)
            }
            .background(KoalaTheme.background.ignoresSafeArea())
            .navigationTitle("Routine")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $paywallFeature) { feature in
                PaywallView(feature: feature)
            }
        }
    }

    private var alarmPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Smart wake")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(KoalaTheme.primaryText)
                    Text("Wake gently within a light-sleep window.")
                        .font(.callout)
                        .foregroundStyle(KoalaTheme.secondaryText)
                }
                Spacer()
                Toggle("", isOn: $store.alarmSettings.isEnabled)
                    .labelsHidden()
                    .tint(KoalaTheme.teal)
            }

            DatePicker("Wake time", selection: wakeBinding, displayedComponents: .hourAndMinute)
                .datePickerStyle(.compact)
                .tint(KoalaTheme.teal)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Wake window")
                    Spacer()
                    Text("\(store.alarmSettings.smartWindowMinutes)m")
                        .foregroundStyle(KoalaTheme.teal)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(KoalaTheme.primaryText)
                Slider(value: Binding(
                    get: { Double(store.alarmSettings.smartWindowMinutes) },
                    set: { store.alarmSettings.smartWindowMinutes = Int($0.rounded()) }
                ), in: 10...45, step: 5)
                .tint(KoalaTheme.teal)
            }

            Button {
                Task {
                    // Schedule the evening wind-down nudge AND the morning gentle
                    // wake alarm for the current wake settings.
                    await reminders.scheduleBedtimeReminder(for: store.alarmSettings)
                    await reminders.scheduleWakeAlarm(store.alarmSettings)
                }
            } label: {
                Label(reminderButtonTitle, systemImage: "bell.badge.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .tint(KoalaTheme.amber)

            Text("Gentle wake sends notifications across your wake window. iOS can't guarantee a loud alarm in the background, so keep a backup alarm for must-wake mornings.")
                .font(.caption)
                .foregroundStyle(KoalaTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .koalaPanel()
    }

    private var reminderButtonTitle: String {
        switch reminders.state {
        case .scheduled: "Reminders & gentle wake set"
        case .denied: "Notifications blocked"
        case .failed: "Try reminders again"
        case .idle: "Schedule reminders & gentle wake"
        }
    }

    private var guidedPlanPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle("Guided plan", action: "Premium")
            HStack(spacing: 14) {
                Image(systemName: "sparkles")
                    .font(.headline)
                    .foregroundStyle(KoalaTheme.amber)
                    .frame(width: 42, height: 42)
                    .background(KoalaTheme.amber.opacity(0.14))
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text("7-night wind-down reset")
                        .font(.headline)
                        .foregroundStyle(KoalaTheme.primaryText)
                    Text("A gentle plan that adjusts one evening habit at a time.")
                        .font(.subheadline)
                        .foregroundStyle(KoalaTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
        }
        .padding(18)
        .koalaPanel()
    }
}

private struct HabitRow: View {
    let habit: RoutineHabit
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: habit.symbol)
                    .font(.headline)
                    .foregroundStyle(habit.tint)
                    .frame(width: 42, height: 42)
                    .background(habit.tint.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 4) {
                    Text(habit.title)
                        .font(.headline)
                        .foregroundStyle(KoalaTheme.primaryText)
                    Text(habit.detail)
                        .font(.subheadline)
                        .foregroundStyle(KoalaTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                VStack(spacing: 5) {
                    Image(systemName: habit.isDone() ? "checkmark.circle.fill" : "circle")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(habit.isDone() ? KoalaTheme.moss : KoalaTheme.mutedText)
                    Text("\(habit.streak)d")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(KoalaTheme.mutedText)
                }
            }
            .padding(16)
            .koalaPanel(radius: 18)
        }
        .buttonStyle(.plain)
    }
}
