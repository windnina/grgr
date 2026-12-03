import Combine
import SwiftUI

@MainActor
final class TabBarStateManager: ObservableObject {
    @Published var isQuizActive: Bool = false

    func enterQuiz() {
        withAnimation(.easeInOut(duration: 0.2)) { isQuizActive = true }
    }

    func exitQuiz() {
        withAnimation(.easeInOut(duration: 0.2)) { isQuizActive = false }
    }
}
