import SwiftUI

struct RoutineView: View {
    @EnvironmentObject private var store: KoalaStore
    @EnvironmentObject private var progression: ProgressionStore
    @EnvironmentObject private var wakeAlarms: WakeAlarmStore
    @State private var showingWakeAlarms = false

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
                                let isCompleting = !habit.isDone()
                                store.toggleHabit(habit)
                                if isCompleting {
                                    progression.award(
                                        .quest,
                                        sourceEventID: .daily(
                                            "routine-habit",
                                            entityID: habit.id.uuidString
                                        )
                                    )
                                }
                            }
                        }
                    }

                    guidedPlanPanel
                }
                .padding(20)
                .padding(.bottom, 24)
            }
            .background(KoalaTheme.background.ignoresSafeArea())
            .navigationTitle("Routine")
            .navigationBarTitleDisplayMode(.inline)
        }
        .sheet(isPresented: $showingWakeAlarms) {
            WakeAlarmManagementHost()
        }
    }

    private var alarmPanel: some View {
        WakeAlarmHomeCard(alarms: wakeAlarms.alarms) {
            showingWakeAlarms = true
        }
    }

    private var guidedPlanPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle("Guided plan")
            HStack(spacing: 14) {
                Image(systemName: "sparkles")
                    .font(KoalaTypography.style(.headline))
                    .foregroundStyle(KoalaTheme.amber)
                    .frame(width: 42, height: 42)
                    .background(KoalaTheme.amber.opacity(0.14))
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 4) {
                    Text("7-night wind-down reset")
                        .font(KoalaTypography.style(.headline))
                        .foregroundStyle(KoalaTheme.primaryText)
                    Text("A gentle plan that adjusts one evening habit at a time.")
                        .font(KoalaTypography.style(.subheadline))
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
                    .font(KoalaTypography.style(.headline))
                    .foregroundStyle(habit.tint)
                    .frame(width: 42, height: 42)
                    .background(habit.tint.opacity(0.14))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 4) {
                    Text(habit.title)
                        .font(KoalaTypography.style(.headline))
                        .foregroundStyle(KoalaTheme.primaryText)
                    Text(habit.detail)
                        .font(KoalaTypography.style(.subheadline))
                        .foregroundStyle(KoalaTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                VStack(spacing: 5) {
                    Image(systemName: habit.isDone() ? "checkmark.circle.fill" : "circle")
                        .font(KoalaTypography.style(.title3, weight: .semibold))
                        .foregroundStyle(habit.isDone() ? KoalaTheme.moss : KoalaTheme.mutedText)
                    Text("\(habit.streak)d")
                        .font(KoalaTypography.style(.caption, weight: .semibold))
                        .foregroundStyle(KoalaTheme.mutedText)
                }
            }
            .padding(16)
            .koalaPanel(radius: 18)
        }
        .buttonStyle(.plain)
    }
}
