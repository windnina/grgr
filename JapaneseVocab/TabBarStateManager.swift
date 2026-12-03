import Combine
import SwiftUI

@MainActor
final class TabBarStateManager: ObservableObject {
    @Published var isVisible: Bool = true
    @Published var isQuizActive: Bool = false

    func scrolledDown() {
        guard !isQuizActive else { return }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { isVisible = false }
    }

    func scrolledUp() {
        guard !isQuizActive else { return }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { isVisible = true }
    }

    func enterQuiz() {
        withAnimation(.easeInOut(duration: 0.2)) { isQuizActive = true }
    }

    func exitQuiz() {
        withAnimation(.easeInOut(duration: 0.2)) {
            isQuizActive = false
            isVisible = true
        }
    }
}
