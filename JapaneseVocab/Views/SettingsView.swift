import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: VocabStore

    @State private var token = ""
    @State private var owner = ""
    @State private var repo = ""
    @State private var googleTtsKey = ""
    @State private var showToken = false
    @State private var showTtsKey = false
    @State private var isSyncing = false
    @State private var syncResult: SyncResult? = nil

    enum SyncResult {
        case success(String)
        case failure(String)
        var isSuccess: Bool { if case .success = self { return true }; return false }
        var message: String {
            switch self { case .success(let m), .failure(let m): return m }
        }
    }

    private var canSave: Bool {
        !token.trimmingCharacters(in: .whitespaces).isEmpty &&
        !owner.trimmingCharacters(in: .whitespaces).isEmpty &&
        !repo.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                // Status
                Section {
                    HStack {
                        Text("연동 상태")
                        Spacer()
                        if store.settings.isConfigured {
                            Label("연결됨", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                                .font(.subheadline)
                        } else {
                            Label("미설정", systemImage: "exclamationmark.circle.fill")
                                .foregroundStyle(.orange)
                                .font(.subheadline)
                        }
                    }
                } header: {
                    Text("GitHub")
                }

                // Credentials
                Section {
                    HStack {
                        Group {
                            if showToken {
                                TextField("Personal Access Token", text: $token)
                            } else {
                                SecureField("Personal Access Token", text: $token)
                            }
                        }
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)

                        Button {
                            showToken.toggle()
                        } label: {
                            Image(systemName: showToken ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    TextField("Owner (유저명 또는 조직명)", text: $owner)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)

                    TextField("Repository 이름", text: $repo)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                } header: {
                    Text("계정 정보")
                } footer: {
                    Text("github.com/[owner]/[repo] 형식으로 입력하세요")
                }

                // Google TTS
                Section {
                    HStack {
                        Group {
                            if showTtsKey {
                                TextField("API Key", text: $googleTtsKey)
                            } else {
                                SecureField("API Key", text: $googleTtsKey)
                            }
                        }
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)

                        Button {
                            showTtsKey.toggle()
                        } label: {
                            Image(systemName: showTtsKey ? "eye.slash" : "eye")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("Google TTS (선택)")
                } footer: {
                    Text("입력 시 자연스러운 Neural 음성으로 재생. 미입력 시 기기 기본 음성 사용.")
                }

                // Save & Sync
                Section {
                    Button(action: saveAndSync) {
                        HStack {
                            Spacer()
                            if isSyncing {
                                ProgressView().padding(.trailing, 6)
                                Text("동기화 중…")
                            } else {
                                Text("저장 및 동기화")
                                    .fontWeight(.semibold)
                            }
                            Spacer()
                        }
                    }
                    .disabled(!canSave || isSyncing)
                }

                // Sync result
                if let result = syncResult {
                    Section {
                        Label(result.message,
                              systemImage: result.isSuccess ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(result.isSuccess ? .green : .red)
                            .font(.subheadline)
                    }
                }

                // Data stats
                if store.settings.isConfigured {
                    Section("데이터 현황") {
                        stat("단어", icon: "book.fill",       count: store.words.count)
                        stat("한자", icon: "character",        count: store.kanjis.count)
                        stat("문장", icon: "text.bubble.fill", count: store.sentences.count)
                    }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("설정")
            .onAppear {
                token        = store.settings.githubToken
                owner        = store.settings.githubOwner
                repo         = store.settings.githubRepo
                googleTtsKey = store.settings.googleTtsKey
            }
        }
    }

    // MARK: - Helpers

    @ViewBuilder
    private func stat(_ label: String, icon: String, count: Int) -> some View {
        HStack {
            Label(label, systemImage: icon)
            Spacer()
            Text("\(count)개").foregroundStyle(.secondary)
        }
    }

    private func saveAndSync() {
        store.settings.githubToken  = token.trimmingCharacters(in: .whitespaces)
        store.settings.githubOwner  = owner.trimmingCharacters(in: .whitespaces)
        store.settings.githubRepo   = repo.trimmingCharacters(in: .whitespaces)
        store.settings.googleTtsKey = googleTtsKey.trimmingCharacters(in: .whitespaces)
        store.saveSettings()

        isSyncing = true
        syncResult = nil

        Task {
            await store.loadData()
            await MainActor.run {
                isSyncing = false
                if let err = store.errorMessage {
                    syncResult = .failure("오류: \(err)")
                    store.errorMessage = nil
                } else {
                    syncResult = .success("동기화 완료! 단어 \(store.words.count)개 · 한자 \(store.kanjis.count)개 · 문장 \(store.sentences.count)개")
                }
            }
        }
    }
}
