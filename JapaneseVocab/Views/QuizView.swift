import SwiftUI
import UIKit
import AudioToolbox
import CoreHaptics

// MARK: - Quiz Data Models

private struct QuizQuestion: Identifiable {
    let id = UUID()
    let prompt: String
    let hint: String
    let correctAnswer: String
    let options: [String]
    let reviewFront: String
    let reviewReading: String
    let reviewBack: String
    // Source tracking for ★ toggle
    let sourceWordId: String?
    let sourceKanjiId: UUID?
    let sourceSentenceId: String?
}

private enum QuizCategory: String, CaseIterable {
    case words = "단어", kanji = "한자", sentences = "문장"
}
private enum QuizDirection: String, CaseIterable {
    case jpToKr = "일→한", krToJp = "한→일"
}
private enum QuizScope: String, CaseIterable {
    case all = "전체", important = "중요만"
}

// MARK: - QuizView

struct QuizView: View {
    @EnvironmentObject var store: VocabStore
    @State private var category: QuizCategory = .words
    @State private var direction: QuizDirection = .jpToKr
    private enum CountOption: String, CaseIterable {
        case all = "전체", ten = "10문제", twenty = "20문제", thirty = "30문제"
        var limit: Int? {
            switch self { case .all: nil; case .ten: 10; case .twenty: 20; case .thirty: 30 }
        }
    }
    @State private var countOption: CountOption = .twenty
    @State private var scope: QuizScope = .all

    private enum Screen { case setup, quiz, result }
    @State private var screen: Screen = .setup
    @State private var questions: [QuizQuestion] = []
    @State private var currentIndex = 0
    @State private var selectedOption: String? = nil
    @State private var showHint = false
    @State private var correctCount = 0
    @State private var wrongQuestions: [QuizQuestion] = []
    @State private var skippedQuestions: [QuizQuestion] = []
    @State private var tooFewItems = false
    @State private var showQuitAlert = false
    @State private var showKanjiDetails = false
    @State private var editingWord: Word? = nil

    private var currentQuestion: QuizQuestion? {
        guard currentIndex < questions.count else { return nil }
        return questions[currentIndex]
    }
    private var answerIsCorrect: Bool? {
        guard let sel = selectedOption, let q = currentQuestion else { return nil }
        return sel == q.correctAnswer
    }
    private var currentQuestionIsMemorized: Bool {
        guard let q = currentQuestion else { return false }
        if let id = q.sourceWordId {
            return store.words.first { $0.id == id }?.memorized ?? false
        } else if let id = q.sourceKanjiId {
            return store.kanjis.first { $0.id == id }?.memorized ?? false
        } else if let id = q.sourceSentenceId {
            return store.sentences.first { $0.id == id }?.memorized ?? false
        }
        return false
    }

    var body: some View {
        NavigationStack {
            Group {
                switch screen {
                case .setup:  setupScreen
                case .quiz:   quizScreen
                case .result: resultScreen
                }
            }
            .background(screen == .quiz ? Color.white.ignoresSafeArea() : Color(hex: "eff0f4").ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
        .toolbar(screen == .quiz ? .hidden : .visible, for: .tabBar)
    }

    // MARK: - Setup Screen

    private var setupScreen: some View {
        ScrollView {
            VStack(spacing: 20) {

                // Header
                VStack(spacing: 6) {
                    Text("\(category.rawValue) 시험")
                        .font(.system(size: 26, weight: .bold))
                    Text(direction == .jpToKr
                         ? "일본어를 보고 맞는 한국어를 고르세요."
                         : "한국어 뜻을 보고 맞는 일본어를 고르세요.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 24)

                // Settings card
                VStack(spacing: 0) {

                    // 유형
                    settingRow(label: "유형") {
                        Picker("유형", selection: $category) {
                            ForEach(QuizCategory.allCases, id: \.self) { cat in
                                Text(cat.rawValue).tag(cat)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    // 방향
                    settingRow(label: "방향") {
                        Picker("방향", selection: $direction) {
                            ForEach(QuizDirection.allCases, id: \.self) { dir in
                                Text(dir.rawValue).tag(dir)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    // 범위
                    settingRow(label: "범위") {
                        Picker("범위", selection: $scope) {
                            ForEach(QuizScope.allCases, id: \.self) { sc in
                                Text(sc.rawValue).tag(sc)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    // 문제 수
                    settingRow(label: "문제 수") {
                        Picker("문제 수", selection: $countOption) {
                            ForEach(CountOption.allCases, id: \.self) { opt in
                                Text(opt.rawValue).tag(opt)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                }

                if tooFewItems {
                    Text("항목이 4개 이상 필요해요. \(category.rawValue) 탭에서 더 추가하세요.")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 4)
                }

                // Start button — blue liquid glass, 50% width centered
                HStack {
                    Spacer(minLength: 0)
                    Button { startQuiz() } label: {
                        Text("시작하기")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .background {
                                RoundedRectangle(cornerRadius: 50).fill(Color.blue)
                            }
                            .glassEffect(in: RoundedRectangle(cornerRadius: 50))
                    }
                    .buttonStyle(PressScaleStyle())
                    .containerRelativeFrame(.horizontal) { w, _ in w * 0.5 }
                    Spacer(minLength: 0)
                }
                .padding(.bottom, 28)
            }
            .padding(.horizontal, 20)
        }
    }

    @ViewBuilder
    private func settingRow<Content: View>(label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.primary)
            content()
                .frame(height: 47)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    // MARK: - Quiz Screen

    private var quizScreen: some View {
        VStack(spacing: 0) {
            // Header: 이전문제 | Spacer | X버튼
            HStack {
                if currentIndex > 0 {
                    Button {
                        currentIndex -= 1; selectedOption = nil; showHint = false; showKanjiDetails = false
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 13, weight: .semibold))
                            Text("이전문제")
                                .font(.system(size: 15, weight: .medium))
                        }
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .glassEffect(in: RoundedRectangle(cornerRadius: 20))
                    }
                    .buttonStyle(PressScaleStyle())
                } else {
                    Color.clear.frame(width: 80, height: 36)
                }
                Spacer()
                Button { showQuitAlert = true } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 36, height: 36)
                        .glassEffect(in: Circle())
                }
                .buttonStyle(PressScaleStyle())
                .sheet(item: $editingWord) { w in
                    AddWordView(editingWord: w)
                        .environmentObject(store)
                }
                .alert("시험을 종료합니다", isPresented: $showQuitAlert) {
                    Button("취소", role: .cancel) { }
                    Button("종료", role: .destructive) { screen = .setup }
                } message: {
                    Text("진행 중인 시험을 종료하시겠어요?")
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            VStack(spacing: 6) {
                ProgressView(value: Double(currentIndex), total: Double(questions.count))
                    .tint(Color(hex: "1a1a2e"))
                    .padding(.top, 16)
                HStack {
                    Text("\(currentIndex + 1) / \(questions.count)")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)

            GeometryReader { proxy in
              ScrollView {
                if let q = currentQuestion {
                    VStack(spacing: 24) {
                        // Question area (minHeight 2x) + ★ star toggle overlay
                        ZStack(alignment: .topTrailing) {
                            VStack(spacing: 10) {
                                // ── 탭으로 TTS 재생 (텍스트+히라가나 영역만) ──
                                VStack(spacing: 10) {
                                    Text(q.prompt)
                                        .font(.system(size: 42, weight: .bold))
                                        .multilineTextAlignment(.center)
                                        .minimumScaleFactor(0.45)
                                        .padding(.horizontal, 48)
                                        .fixedSize(horizontal: false, vertical: true)

                                    // 힌트가 있고 prompt와 다를 때만 버튼 표시 (히라가나 단어는 숨김)
                                    if !q.hint.isEmpty && q.hint != q.prompt {
                                        if showHint {
                                            Text(q.hint)
                                                .font(.subheadline)
                                                .foregroundStyle(.secondary)
                                        } else {
                                            Button {
                                                withAnimation(.easeInOut(duration: 0.2)) { showHint = true }
                                            } label: {
                                                Text("히라가나")
                                                    .font(.subheadline)
                                                    .foregroundStyle(.secondary)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 20)
                                .contentShape(Rectangle())
                                .simultaneousGesture(TapGesture().onEnded { _ in speakJapanese(q.prompt, wordId: q.sourceWordId) })

                                // ── 한자보기 (TTS 없음) ──
                                let kanjiInfo = kanjiDetailsForPrompt(q.prompt, wordId: q.sourceWordId)
                                    .filter { !$0.meaning.isEmpty || !$0.reading.isEmpty }
                                if !kanjiInfo.isEmpty {
                                    HStack {
                                        Spacer()
                                        if showKanjiDetails {
                                            VStack(alignment: .leading, spacing: 6) {
                                                ForEach(kanjiInfo, id: \.char) { item in
                                                    HStack(alignment: .center, spacing: 10) {
                                                        Text(item.char)
                                                            .font(.system(size: 15, weight: .bold))
                                                            .frame(width: 20, alignment: .center)
                                                        VStack(alignment: .leading, spacing: 1) {
                                                            if !item.meaning.isEmpty {
                                                                Text(item.meaning)
                                                                    .font(.system(size: 15))
                                                                    .foregroundStyle(.primary)
                                                            }
                                                            if !item.reading.isEmpty {
                                                                Text(item.reading)
                                                                    .font(.system(size: 12))
                                                                    .foregroundStyle(.secondary)
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 10)
                                            .background(Color(hex: "f5f5f8"))
                                            .clipShape(RoundedRectangle(cornerRadius: 10))
                                        } else {
                                            Button {
                                                withAnimation(.easeInOut(duration: 0.2)) { showKanjiDetails = true }
                                            } label: {
                                                Text("한자표시")
                                                    .font(.system(size: 15))
                                                    .foregroundStyle(.secondary)
                                                    .padding(.horizontal, 14)
                                                    .padding(.vertical, 10)
                                                    .background(Color(hex: "f5f5f8"))
                                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                            }
                                            .buttonStyle(PressScaleStyle())
                                        }
                                        Spacer()
                                    }
                                    .padding(.horizontal, 20)
                                    .padding(.bottom, 20)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 230)

                            // 편집(⋯) + ★ 중요 표시 토글
                            HStack(spacing: 0) {
                                // 편집 버튼 — 단어 카드에만 표시
                                if q.sourceWordId != nil {
                                    Button {
                                        if let id = q.sourceWordId,
                                           let word = store.words.first(where: { $0.id == id }) {
                                            editingWord = word
                                        }
                                    } label: {
                                        Image(systemName: "ellipsis")
                                            .font(.system(size: 15))
                                            .foregroundStyle(Color(hex: "dadae2"))
                                            .frame(width: 36, height: 44)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(PressScaleStyle())
                                }
                                // ★ 중요 표시 토글
                                Button {
                                    toggleMemorized(for: q)
                                } label: {
                                    Image(systemName: "star.fill")
                                        .font(.system(size: 17))
                                        .foregroundStyle(currentQuestionIsMemorized ? Color.blue : Color(hex: "dadae2"))
                                        .frame(width: 36, height: 44)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(PressScaleStyle())
                            }
                            .padding(.top, 4)
                            .padding(.trailing, 10)
                        }

                    }
                    .padding(.bottom, 24)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .center)
                }
              }
            } // GeometryReader

            // 답안 버튼 — 화면 하단 고정
            if let q = currentQuestion {
                VStack(spacing: 12) {
                    if q.options.count >= 2 {
                        HStack(spacing: 12) {
                            optionButton(q.options[0], question: q)
                            optionButton(q.options[1], question: q)
                        }
                        .frame(height: 70)
                    }
                    if q.options.count >= 4 {
                        HStack(spacing: 12) {
                            optionButton(q.options[2], question: q)
                            optionButton(q.options[3], question: q)
                        }
                        .frame(height: 70)
                    }
                    if selectedOption == nil {
                        Button {
                            skippedQuestions.append(q)
                            goToNext()
                        } label: {
                            Text("모르겠어")
                                .font(.subheadline)
                                .foregroundStyle(Color.secondary.opacity(0.7))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 4)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 20)
            }

        }
    }

    @ViewBuilder
    private func optionButton(_ option: String, question: QuizQuestion) -> some View {
        let st = optionState(option, question: question)
        Button {
            guard selectedOption == nil else { return }
            withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) { selectedOption = option }
            showHint = false
            if option == question.correctAnswer {
                correctCount += 1
                // 정답 햅틱: 짧고 명확하게
                let gen = UIImpactFeedbackGenerator(style: .medium)
                gen.prepare()
                gen.impactOccurred(intensity: 0.8)
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { goToNext() }
            } else {
                wrongQuestions.append(question)
                // 오답 햅틱: 부드럽게 한 번 드--윽 (CoreHaptics 연속진동)
                wrongAnswerHaptic()
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { goToNext() }
            }
        } label: {
            ZStack {
                Text(option)
                    .font(.system(size: (category == .kanji && direction == .krToJp) ? 40 : 20, weight: .medium))
                    .multilineTextAlignment(.center)
                    .lineLimit(nil)
                    .foregroundStyle(st.fg)
                    .opacity(st.icon != nil ? 0.0 : 1.0)
                    .padding(.vertical, 18)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: 70, maxHeight: .infinity)

                if let icon = st.icon {
                    Image(systemName: icon)
                        .font(.system(size: 42, weight: .regular))
                        .foregroundStyle(.white.opacity(0.95))
                        .transition(
                            .asymmetric(
                                insertion: .scale(scale: 0.6).combined(with: .opacity).animation(.spring(response: 0.25, dampingFraction: 0.6)),
                                removal: .opacity.animation(.easeOut(duration: 0.15))
                            )
                        )
                }
            }
            .frame(maxWidth: .infinity, minHeight: 70, maxHeight: .infinity)
            .background(st.bg)
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(PressScaleStyle())
        .disabled(selectedOption != nil)
    }

    private struct OptionStyle {
        var bg: Color; var fg: Color; var border: Color; var icon: String?
    }
    private func optionState(_ opt: String, question: QuizQuestion) -> OptionStyle {
        guard let sel = selectedOption else {
            return OptionStyle(bg: Color(hex: "f2f2f7"), fg: .primary, border: .clear, icon: nil)
        }
        // 정답 선택
        if sel == question.correctAnswer && opt == sel {
            return OptionStyle(bg: Color.green, fg: .white, border: .clear, icon: "circle")
        }
        // 오답 선택 (정답 노출 안 함)
        if opt == sel {
            return OptionStyle(bg: Color.red, fg: .white, border: .clear, icon: "xmark")
        }
        return OptionStyle(bg: Color(hex: "f2f2f7"), fg: Color.primary.opacity(0.35), border: .clear, icon: nil)
    }

    private func goToNext() {
        selectedOption = nil; showHint = false; showKanjiDetails = false
        if currentIndex + 1 >= questions.count { screen = .result }
        else { currentIndex += 1 }
    }

    private func wrongAnswerHaptic() {
        // UIImpactFeedbackGenerator 연속 4회로 드--윽 느낌 구현 (CoreHaptics 불안정 대체)
        let gen = UIImpactFeedbackGenerator(style: .soft)
        gen.prepare()
        let delays = [0.0, 0.11, 0.22, 0.33]
        for delay in delays {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                gen.impactOccurred(intensity: 0.85)
            }
        }
    }

    private func toggleMemorized(for question: QuizQuestion) {
        Task {
            if let id = question.sourceWordId,
               let word = store.words.first(where: { $0.id == id }) {
                await store.toggleMemorized(word)
            } else if let id = question.sourceKanjiId,
                      let kanji = store.kanjis.first(where: { $0.id == id }) {
                await store.toggleMemorizedKanji(kanji)
            } else if let id = question.sourceSentenceId,
                      let sent = store.sentences.first(where: { $0.id == id }) {
                await store.toggleMemorizedSentence(sent)
            }
        }
    }

    // MARK: - Result Screen

    private var resultScreen: some View {
        ScrollView {
            VStack(spacing: 16) {

                VStack(spacing: 16) {
                    HStack(alignment: .lastTextBaseline, spacing: 4) {
                        Text("\(correctCount)")
                            .font(.system(size: 72, weight: .bold))
                        Text("/ \(questions.count)")
                            .font(.system(size: 24)).foregroundStyle(.secondary)
                    }

                    let pct = questions.count > 0 ? Double(correctCount) / Double(questions.count) : 0
                    VStack(spacing: 4) {
                        Text(resultEmoji(pct) + "  " + resultTitle(pct))
                            .font(.system(size: 20, weight: .bold))
                        Text(resultSub(pct))
                            .font(.subheadline).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    HStack(spacing: 12) {
                        resultBox("\(correctCount)", label: "정답", color: .blue)
                        resultBox("\(questions.count - correctCount)", label: "오답", color: .red)
                    }
                }
                .padding(28)
                .frame(maxWidth: .infinity)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .padding(.top, 20)

                let reviewList = wrongQuestions + skippedQuestions
                if !reviewList.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 6) {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
                            Text("틀린 \(category.rawValue) 복습")
                                .font(.system(size: 15, weight: .bold))
                        }
                        .padding(.bottom, 14)

                        ForEach(Array(reviewList.enumerated()), id: \.element.id) { i, q in
                            if i > 0 { Divider().padding(.vertical, 8) }
                            reviewRow(q, frontColor: .red, subColor: Color.red.opacity(0.6))
                        }
                    }
                    .padding(20)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                }

                HStack {
                    Spacer(minLength: 0)
                    Button { screen = .setup } label: {
                        Text("다시하기")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .background {
                                RoundedRectangle(cornerRadius: 50).fill(Color.blue)
                            }
                            .glassEffect(in: RoundedRectangle(cornerRadius: 50))
                    }
                    .buttonStyle(PressScaleStyle())
                    .containerRelativeFrame(.horizontal) { w, _ in w * 0.5 }
                    Spacer(minLength: 0)
                }
                .padding(.bottom, 28)
            }
            .padding(.horizontal, 16)
        }
    }

    private func isMemorized(_ q: QuizQuestion) -> Bool {
        if let id = q.sourceWordId {
            return store.words.first { $0.id == id }?.memorized ?? false
        } else if let id = q.sourceKanjiId {
            return store.kanjis.first { $0.id == id }?.memorized ?? false
        } else if let id = q.sourceSentenceId {
            return store.sentences.first { $0.id == id }?.memorized ?? false
        }
        return false
    }

    // MARK: - 복습 카드 행 (단어카드 스타일 통일)
    @ViewBuilder
    private func reviewRow(_ q: QuizQuestion, frontColor: Color, subColor: Color) -> some View {
        HStack(alignment: .center, spacing: 6) {
            // 텍스트 영역 — 탭하면 TTS 재생
            Button {
                speakJapanese(q.reviewFront, wordId: q.sourceWordId)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    // 한자 + 히라가나 인라인 (단어카드와 동일 구조)
                    let reading = (q.reviewReading == q.reviewFront || q.reviewReading.isEmpty)
                        ? "" : q.reviewReading
                    Group {
                        if reading.isEmpty {
                            Text(q.reviewFront)
                                .font(.system(size: 26, weight: .semibold))
                                .foregroundStyle(frontColor)
                        } else {
                            Text(q.reviewFront)
                                .font(.system(size: 26, weight: .semibold))
                                .foregroundStyle(frontColor)
                            + Text("  " + reading)
                                .font(.footnote)
                                .foregroundStyle(subColor)
                        }
                    }
                    Text(q.reviewBack)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)

            // 우측: ⋯ + ★ (단어카드와 동일 사이즈/간격)
            HStack(spacing: 0) {
                if q.sourceWordId != nil {
                    Button {
                        if let id = q.sourceWordId,
                           let word = store.words.first(where: { $0.id == id }) {
                            editingWord = word
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 15))
                            .foregroundStyle(Color(hex: "dadae2"))
                            .frame(width: 36, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressScaleStyle())
                }
                Button { toggleMemorized(for: q) } label: {
                    Image(systemName: isMemorized(q) ? "star.fill" : "star")
                        .font(.system(size: 17))
                        .foregroundStyle(isMemorized(q) ? Color.blue : Color(hex: "dadae2"))
                        .frame(width: 36, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleStyle())
            }
        }
    }

    @ViewBuilder
    private func resultBox(_ val: String, label: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(val).font(.system(size: 32, weight: .bold)).foregroundStyle(color)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Color(hex: "f5f5f7"))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func resultEmoji(_ p: Double) -> String {
        if p >= 0.9 { return "🎉" }; if p >= 0.7 { return "👏" }
        if p >= 0.5 { return "💪" }; return "📚"
    }
    private func resultTitle(_ p: Double) -> String {
        if p >= 0.9 { return "완벽해요!" }; if p >= 0.7 { return "잘했어요!" }
        if p >= 0.5 { return "다시 도전해봐요!" }; return "더 외워봐요!"
    }
    private func resultSub(_ p: Double) -> String {
        if p >= 0.9 { return "최고예요. 모든 항목을 외웠군요!" }
        if p >= 0.7 { return "조금만 더 하면 완벽해요." }
        if p >= 0.5 { return "항목을 더 외운 뒤 다시 시험을 봐요." }
        return "항목장을 다시 복습해보세요."
    }

    // MARK: - TTS & Kanji Helpers

    private func speakJapanese(_ text: String, wordId: String? = nil) {
        // pron 설정이 있는 단어는 word.ttsText 사용 (한자/히라가나 기준)
        let speakText: String
        if let wordId = wordId,
           let word = store.words.first(where: { $0.id == wordId }) {
            speakText = word.ttsText
        } else {
            speakText = text
        }
        TTSManager.shared.speak(speakText, googleApiKey: store.settings.googleTtsKey)
    }

    private func containsKanji(_ text: String) -> Bool {
        text.unicodeScalars.contains {
            let v = $0.value
            return (v >= 0x4E00 && v <= 0x9FFF) || (v >= 0x3400 && v <= 0x4DBF)
        }
    }

    private func kanjiDetailsForPrompt(_ text: String, wordId: String? = nil) -> [(char: String, meaning: String, reading: String)] {
        // Word의 km 필드에서 각 한자별 훈음 매핑 구축
        var kmMap: [String: String] = [:]
        if let wordId = wordId,
           let word = store.words.first(where: { $0.id == wordId }),
           !word.km.isEmpty {
            let isCJK: (Unicode.Scalar) -> Bool = { v in
                (v.value >= 0x4E00 && v.value <= 0x9FFF) || (v.value >= 0x3400 && v.value <= 0x4DBF)
            }
            let kanjiChars = word.japanese.unicodeScalars.filter(isCJK).map { String($0) }
            let kmEntries = word.km.split(separator: ",", omittingEmptySubsequences: false)
                .map { String($0).trimmingCharacters(in: .whitespaces) }
            for (i, ch) in kanjiChars.enumerated() {
                if i < kmEntries.count && !kmEntries[i].isEmpty {
                    if kmMap[ch] == nil { kmMap[ch] = kmEntries[i] }
                }
            }
        }

        var seen = Set<String>()
        var result: [(char: String, meaning: String, reading: String)] = []
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (v >= 0x4E00 && v <= 0x9FFF) || (v >= 0x3400 && v <= 0x4DBF) {
                let ch = String(scalar)
                if !seen.contains(ch) {
                    seen.insert(ch)
                    // km 맵 우선, 없으면 한자탭 데이터 조회
                    let meaning = kmMap[ch] ?? store.kanjis.first(where: { $0.character == ch })?.meaning ?? ""
                    let k = store.kanjis.first(where: { $0.character == ch })
                    let reading = [k?.onyomi, k?.kunyomi]
                        .compactMap { $0 }.filter { !$0.isEmpty }
                        .joined(separator: " · ")
                    result.append((char: ch, meaning: meaning, reading: reading))
                }
            }
        }
        return result
    }

    // MARK: - Quiz Build

    private func startQuiz() {
        tooFewItems = false

        struct PoolItem {
            let front: String
            let hint: String
            let back: String
            let reading: String
            let wordId: String?
            let kanjiId: UUID?
            let sentenceId: String?
        }

        var pool: [PoolItem]

        switch category {
        case .words:
            let src = scope == .important ? store.words.filter { $0.memorized } : store.words
            pool = src.map {
                // 한자 없는 히라가나/가타카나 단어: japanese가 비어있으면 reading을 메인으로
                let front = $0.japanese.isEmpty ? $0.reading : $0.japanese
                let hint  = $0.japanese.isEmpty ? "" : $0.reading
                return PoolItem(front: front, hint: hint, back: $0.meaning, reading: $0.reading, wordId: $0.id, kanjiId: nil, sentenceId: nil)
            }
        case .kanji:
            // KanjiView와 동일한 파생 로직: store.kanjis + 단어 km 필드에서 추출
            struct DerivedKanjiItem {
                let character: String; let meaning: String; let reading: String
                let isImportant: Bool; let kanjiId: UUID?
            }
            var kanjiMap: [String: DerivedKanjiItem] = [:]

            // 1) store.kanjis 별도 등록 (우선순위 높음)
            for k in store.kanjis {
                let ch = k.character.trimmingCharacters(in: .whitespaces)
                guard !ch.isEmpty else { continue }
                let r = [k.onyomi, k.kunyomi].filter { !$0.isEmpty }.joined(separator: " / ")
                kanjiMap[ch] = DerivedKanjiItem(character: ch, meaning: k.meaning, reading: r, isImportant: k.memorized, kanjiId: k.id)
            }

            // 2) 단어 japanese + km 필드에서 파생
            let isCJK: (Unicode.Scalar) -> Bool = { v in
                (v.value >= 0x4E00 && v.value <= 0x9FFF) || (v.value >= 0x3400 && v.value <= 0x4DBF)
            }
            for word in store.words {
                var chars = word.japanese.unicodeScalars.filter(isCJK).map { String($0) }
                let kimpChars = word.kimp.split(separator: ",")
                    .map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                for ch in kimpChars where !chars.contains(ch) { chars.append(ch) }
                guard !chars.isEmpty, !word.km.isEmpty else { continue }
                let meanings = word.km.split(separator: ",", omittingEmptySubsequences: false)
                    .map { String($0).trimmingCharacters(in: .whitespaces) }
                let impSet = Set(kimpChars)
                for (i, ch) in chars.enumerated() {
                    let meaning = i < meanings.count ? meanings[i] : ""
                    guard !meaning.isEmpty, kanjiMap[ch] == nil else { continue }
                    kanjiMap[ch] = DerivedKanjiItem(character: ch, meaning: meaning, reading: "",
                                                    isImportant: impSet.contains(ch), kanjiId: nil)
                }
            }

            var derived = kanjiMap.values.filter { !$0.meaning.isEmpty }
            if scope == .important { derived = derived.filter { $0.isImportant } }
            pool = derived.map { k in
                PoolItem(front: k.character, hint: k.reading, back: k.meaning, reading: k.reading,
                         wordId: nil, kanjiId: k.kanjiId, sentenceId: nil)
            }
        case .sentences:
            let src = scope == .important ? store.sentences.filter { $0.memorized } : store.sentences
            pool = src.map { PoolItem(front: $0.japanese, hint: $0.reading, back: $0.meaning, reading: $0.reading, wordId: nil, kanjiId: nil, sentenceId: $0.id) }
        }

        guard pool.count >= 4 else { tooFewItems = true; return }

        var shuffled = pool.shuffled()
        if let lim = countOption.limit, lim < shuffled.count { shuffled = Array(shuffled.prefix(lim)) }

        questions = shuffled.map { item -> QuizQuestion in
            let prompt: String
            let hintText: String
            let correct: String
            let wrongPool: [String]

            if direction == .jpToKr {
                prompt = item.front; hintText = item.hint; correct = item.back
                wrongPool = pool.filter { $0.back != item.back }.map { $0.back }
            } else {
                prompt = item.back; hintText = item.hint; correct = item.front
                wrongPool = pool.filter { $0.front != item.front }.map { $0.front }
            }

            let opts = ([correct] + Array(wrongPool.shuffled().prefix(3))).shuffled()
            return QuizQuestion(
                prompt: prompt, hint: hintText, correctAnswer: correct, options: opts,
                reviewFront: item.front, reviewReading: item.reading, reviewBack: item.back,
                sourceWordId: item.wordId, sourceKanjiId: item.kanjiId, sourceSentenceId: item.sentenceId
            )
        }

        currentIndex = 0; selectedOption = nil; showHint = false; showKanjiDetails = false
        correctCount = 0; wrongQuestions = []; skippedQuestions = []
        screen = .quiz
    }
}
