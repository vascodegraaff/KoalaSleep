import SwiftUI

@main
struct KoalaApp: App {
    @StateObject private var store = KoalaStore()
    @StateObject private var subscriptions = SubscriptionStore()
    @StateObject private var audioRecorder = SleepAudioRecorder()
    @StateObject private var reminders = ReminderService()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(subscriptions)
                .environmentObject(audioRecorder)
                .environmentObject(reminders)
                .preferredColorScheme(.dark)
        }
    }
}
