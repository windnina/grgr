import AVFoundation
import SwiftUI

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
    @State private var direction: QuizDirection = .krToJp
    private enum CountOption: String, CaseIterable {
        case all = "전체", ten = "10문제", twenty = "20문제", thirty = "30문제"
        var limit: Int? {
            switch self { case .all: nil; case .ten: 10; case .twenty: 20; case .thirty: 30 }
        }
    }
    @State private var countOption: CountOption = .all
    @State private var scope: QuizScope = .all

    private enum Screen { case setup, quiz, result }
    @State private var screen: Screen = .setup
    @State private var questions: [QuizQuestion] = []
    @State private var currentIndex = 0
    @State private var selectedOption: String? = nil
    @State private var showHint = false
    @State private var correctCount = 0
    @State private var wrongQuestions: [QuizQuestion] = []
    @State private var tooFewItems = false
    @State private var showQuitAlert = false
    @State private var showKanjiDetails = false
    @State private var synthesizer = AVSpeechSynthesizer()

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
            .background(Color(hex: "eff0f4").ignoresSafeArea())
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
                .background(Color(UIColor.systemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12))

                if tooFewItems {
                    Text("항목이 4개 이상 필요해요. \(category.rawValue) 탭에서 더 추가하세요.")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 4)
                }

                // Start button — blue liquid glass
                Button { startQuiz() } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 50)
                            .fill(Color.blue.opacity(0.55))
                        Text("시작하기")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .glassEffect(in: RoundedRectangle(cornerRadius: 50))
                }
                .buttonStyle(PressScaleStyle())
                .padding(.bottom, 28)
            }
            .padding(.horizontal, 20)
        }
    }

    @ViewBuilder
    private func settingRow<Content: View>(label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            content()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Quiz Screen

    private var quizScreen: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                ProgressView(value: Double(currentIndex), total: Double(questions.count))
                    .tint(Color(hex: "1a1a2e"))
                    .padding(.top, 20)
                HStack {
                    Text("\(currentIndex + 1) / \(questions.count)")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)

            ScrollView {
                if let q = currentQuestion {
                    VStack(spacing: 24) {
                        // Question area (minHeight 2x) + ★ star toggle overlay
                        ZStack(alignment: .topTrailing) {
                            VStack(spacing: 10) {
                                // 탭으로 TTS 재생
                                Text(q.prompt)
                                    .font(.system(size: 42, weight: .bold))
                                    .multilineTextAlignment(.center)
                                    .minimumScaleFactor(0.45)
                                    .padding(.horizontal, 48)
                                    .fixedSize(horizontal: false, vertical: true)

                                if !q.hint.isEmpty {
                                    Button {
                                        withAnimation(.easeInOut(duration: 0.2)) { showHint.toggle() }
                                    } label: {
                                        Text(showHint ? q.hint : "히라가나 보기")
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }

                                // 한자뜻 보기
                                if containsKanji(q.prompt) {
                                    Button {
                                        withAnimation(.easeInOut(duration: 0.2)) {
                                            showKanjiDetails.toggle()
                                        }
                                    } label: {
                                        HStack(spacing: 4) {
                                            Text(showKanjiDetails ? "한자뜻 접기" : "한자뜻 보기")
                                            Image(systemName: showKanjiDetails ? "chevron.up" : "chevron.down")
                                                .font(.system(size: 10))
                                        }
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(Color(hex: "ebebf0"))
                                        .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)

                                    if showKanjiDetails {
                                        VStack(alignment: .leading, spacing: 10) {
                                            ForEach(kanjiDetailsForPrompt(q.prompt), id: \.char) { item in
                                                HStack(alignment: .top, spacing: 12) {
                                                    Text(item.char)
                                                        .font(.system(size: 20, weight: .bold))
                                                        .frame(width: 28, alignment: .center)
                                                    VStack(alignment: .leading, spacing: 2) {
                                                        if !item.meaning.isEmpty {
                                                            Text(item.meaning)
                                                                .font(.system(size: 14, weight: .medium))
                                                                .foregroundStyle(.primary)
                                                        }
                                                        if !item.reading.isEmpty {
                                                            Text(item.reading)
                                                                .font(.system(size: 12))
                                                                .foregroundStyle(.secondary)
                                                        }
                                                        if item.meaning.isEmpty && item.reading.isEmpty {
                                                            Text("한자 정보 미등록")
                                                                .font(.system(size: 12))
                                                                .foregroundStyle(.tertiary)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 12)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(Color(hex: "f0f0f5"))
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                        .padding(.horizontal, 20)
                                        .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .top)))
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 200)
                            .contentShape(Rectangle())
                            .onTapGesture { speakJapanese(q.prompt) }

                            // ★ 중요 표시 토글
                            Button {
                                toggleMemorized(for: q)
                            } label: {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 26))
                                    .foregroundStyle(currentQuestionIsMemorized ? Color.blue : Color(hex: "dadae2"))
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(PressScaleStyle())
                            .padding(.top, 4)
                            .padding(.trailing, 20)
                        }

                        VStack(spacing: 12) {
                            if q.options.count >= 2 {
                                HStack(spacing: 12) {
                                    optionButton(q.options[0], question: q)
                                    optionButton(q.options[1], question: q)
                                }
                            }
                            if q.options.count >= 4 {
                                HStack(spacing: 12) {
                                    optionButton(q.options[2], question: q)
                                    optionButton(q.options[3], question: q)
                                }
                            }
                        }
                        .padding(.horizontal, 16)

                        // 이전문제 버튼
                        if currentIndex > 0 {
                            Button {
                                currentIndex -= 1; selectedOption = nil; showHint = false; showKanjiDetails = false
                            } label: {
                                Text("이전 문제")
                                    .font(.subheadline)
                                    .foregroundStyle(Color(UIColor.tertiaryLabel))
                            }
                        }

                        if let correct = answerIsCorrect, !correct {
                            Button { goToNext() } label: {
                                Text("다음 문제")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 16)
                                    .background(Color.blue)
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                            }
                            .buttonStyle(PressScaleStyle())
                            .padding(.horizontal, 16)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                            .animation(.spring(response: 0.3), value: answerIsCorrect)
                        }
                    }
                    .padding(.bottom, 24)
                }
            }

            HStack(spacing: 32) {
                Button { showQuitAlert = true } label: {
                    Text("종료하기").font(.subheadline).foregroundStyle(Color(UIColor.tertiaryLabel))
                }
                .alert("시험을 종료합니다", isPresented: $showQuitAlert) {
                    Button("취소", role: .cancel) { }
                    Button("종료", role: .destructive) { screen = .setup }
                } message: {
                    Text("진행 중인 시험을 종료하시겠어요?")
                }
            }
            .padding(.bottom, 20)
        }
    }

    @ViewBuilder
    private func optionButton(_ option: String, question: QuizQuestion) -> some View {
        let st = optionState(option, question: question)
        Button {
            guard selectedOption == nil else { return }
            withAnimation(.easeInOut(duration: 0.15)) { selectedOption = option }
            showHint = false
            if option == question.correctAnswer {
                correctCount += 1
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { goToNext() }
            } else {
                wrongQuestions.append(question)
            }
        } label: {
            Text(option)
                .font(.system(size: 20, weight: .medium))
                .multilineTextAlignment(.center)
                .lineLimit(nil)
                .padding(.vertical, 18)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 70, maxHeight: .infinity)
                .background(st.bg)
                .foregroundStyle(st.fg)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(st.border, lineWidth: 2))
        }
        .buttonStyle(PressScaleStyle())
        .disabled(selectedOption != nil)
    }

    private struct OptionStyle {
        var bg: Color; var fg: Color; var border: Color
    }
    private func optionState(_ opt: String, question: QuizQuestion) -> OptionStyle {
        guard let sel = selectedOption else {
            return OptionStyle(bg: .white, fg: .primary, border: .clear)
        }
        if opt == question.correctAnswer {
            return OptionStyle(bg: Color(hex: "e6f4ea"), fg: Color(hex: "1e7e34"), border: Color(hex: "4caf50"))
        }
        if opt == sel {
            return OptionStyle(bg: Color(hex: "fce8e6"), fg: Color(hex: "c62828"), border: Color(hex: "f44336"))
        }
        return OptionStyle(bg: .white, fg: Color.primary.opacity(0.35), border: .clear)
    }

    private func goToNext() {
        selectedOption = nil; showHint = false; showKanjiDetails = false
        if currentIndex + 1 >= questions.count { screen = .result }
        else { currentIndex += 1 }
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

                if !wrongQuestions.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 6) {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
                            Text("틀린 \(category.rawValue) 복습")
                                .font(.system(size: 15, weight: .bold))
                        }
                        .padding(.bottom, 14)

                        ForEach(Array(wrongQuestions.enumerated()), id: \.element.id) { i, q in
                            if i > 0 { Divider().padding(.vertical, 8) }
                            HStack(alignment: .center, spacing: 0) {
                                Text(q.reviewFront)
                                    .font(.system(size: 15, weight: .semibold))
                                    .frame(minWidth: 60, alignment: .leading)
                                if !q.reviewReading.isEmpty {
                                    Text(q.reviewReading)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .padding(.leading, 8)
                                }
                                Spacer()
                                Text("→ \(q.reviewBack)")
                                    .font(.system(size: 14))
                                    .foregroundStyle(Color(hex: "2980b9"))
                                    .multilineTextAlignment(.trailing)
                            }
                        }
                    }
                    .padding(20)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                }

                HStack(spacing: 12) {
                    Button { screen = .setup } label: {
                        Text("처음으로")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 50))
                            .overlay(RoundedRectangle(cornerRadius: 50).stroke(Color(hex: "d0d0d8"), lineWidth: 1.5))
                    }
                    .buttonStyle(PressScaleStyle())

                    Button { startQuiz() } label: {
                        Text("다시 시험보기  →")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Color(hex: "1a1a2e"))
                            .clipShape(RoundedRectangle(cornerRadius: 50))
                    }
                    .buttonStyle(PressScaleStyle())
                }
                .padding(.bottom, 28)
            }
            .padding(.horizontal, 16)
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

    private func speakJapanese(_ text: String) {
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "ja-JP")
        utterance.rate = 0.42
        synthesizer.speak(utterance)
    }

    private func containsKanji(_ text: String) -> Bool {
        text.unicodeScalars.contains {
            let v = $0.value
            return (v >= 0x4E00 && v <= 0x9FFF) || (v >= 0x3400 && v <= 0x4DBF)
        }
    }

    private func kanjiDetailsForPrompt(_ text: String) -> [(char: String, meaning: String, reading: String)] {
        var seen = Set<String>()
        var result: [(char: String, meaning: String, reading: String)] = []
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (v >= 0x4E00 && v <= 0x9FFF) || (v >= 0x3400 && v <= 0x4DBF) {
                let ch = String(scalar)
                if !seen.contains(ch) {
                    seen.insert(ch)
                    let k = store.kanjis.first(where: { $0.character == ch })
                    let reading = [k?.onyomi, k?.kunyomi]
                        .compactMap { $0 }.filter { !$0.isEmpty }
                        .joined(separator: " · ")
                    result.append((char: ch, meaning: k?.meaning ?? "", reading: reading))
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
            pool = src.map { PoolItem(front: $0.japanese, hint: $0.reading, back: $0.meaning, reading: $0.reading, wordId: $0.id, kanjiId: nil, sentenceId: nil) }
        case .kanji:
            let src = scope == .important ? store.kanjis.filter { $0.memorized } : store.kanjis
            pool = src.map { k in
                let r = [k.onyomi, k.kunyomi].filter { !$0.isEmpty }.joined(separator: " / ")
                return PoolItem(front: k.character, hint: r, back: k.meaning, reading: r, wordId: nil, kanjiId: k.id, sentenceId: nil)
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
        correctCount = 0; wrongQuestions = []
        screen = .quiz
    }
}
