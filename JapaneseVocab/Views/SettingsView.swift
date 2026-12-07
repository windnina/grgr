import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: VocabStore

    @State private var token = ""
    @State private var owner = ""
    @State private var repo = ""
    @State private var googleTtsKey = ""
    @State private var showTtsKey = false
    @State private var notificationsEnabled = false
    @State private var notificationIntervalMinutes = 60
    @State private var isSyncing = false
    @State private var syncResult: SyncResult? = nil
    @State private var toastMessage: String? = nil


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

    private var userInitials: String {
        store.settings.currentUser == "kony" ? "kony" : "YD"
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                // ── 스크롤 콘텐츠 ──────────────────────────────
                ScrollView {
                    // 타이틀 행 (다른 탭과 동일)
                    HStack(alignment: .center) {
                        Text("설정")
                            .font(.system(size: 34, weight: .bold))
                        Spacer()
                        userProfileMenu
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 8)

                    // Status
                    settingsSection(header: "GitHub") {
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
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }

                    // Credentials
                    settingsSection(header: "계정 정보", footer: "github.com/[owner]/[repo] 형식으로 입력하세요") {
                        Group {
                            // 토큰: 편집 중에만 보임, 저장 후 마스킹, 복사 불가
                            tokenField

                            Divider().padding(.leading, 16)

                            TextField("Owner (유저명 또는 조직명)", text: $owner)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)

                            Divider().padding(.leading, 16)

                            TextField("Repository 이름", text: $repo)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                        }
                    }

                    // Google TTS
                    settingsSection(header: "Google TTS (선택)",
                                    footer: "입력 시 자연스러운 Neural 음성으로 재생. 미입력 시 기기 기본 음성 사용.") {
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

                            Button { showTtsKey.toggle() } label: {
                                Image(systemName: showTtsKey ? "eye.slash" : "eye")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }

                    // Save & Sync
                    settingsSection(header: nil, footer: nil) {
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
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                    }

                    // Sync result
                    if let result = syncResult {
                        settingsSection(header: nil, footer: nil) {
                            Label(result.message,
                                  systemImage: result.isSuccess ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(result.isSuccess ? .green : .red)
                                .font(.subheadline)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                        }
                    }

                    // Data stats
                    if store.settings.isConfigured {
                        settingsSection(header: "데이터 현황", footer: nil) {
                            Group {
                                statRow("단어", icon: "book.fill",       count: store.words.count)
                                Divider().padding(.leading, 16)
                                statRow("한자", icon: "character",        count: store.kanjis.count)
                                Divider().padding(.leading, 16)
                                statRow("문장", icon: "text.bubble.fill", count: store.sentences.count)
                            }
                        }
                    }

                    // ── 알림 설정 ──────────────────────────────────
                    settingsSection(
                        header: "알림",
                        footer: notificationsEnabled
                            ? "중요표시 단어 \(store.words.filter { $0.memorized }.count)개에서 \(intervalLabel)마다 알림이 옵니다."
                            : nil
                    ) {
                        HStack {
                            Label("단어 알림", systemImage: "bell.fill")
                            Spacer()
                            Toggle("", isOn: $notificationsEnabled)
                                .labelsHidden()
                                .tint(.blue)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .onChange(of: notificationsEnabled) { _, enabled in
                            Task { await handleNotificationToggle(enabled) }
                        }

                        if notificationsEnabled {
                            Divider().padding(.leading, 16)
                            HStack {
                                Text("알림 간격")
                                Spacer()
                                Picker("간격", selection: $notificationIntervalMinutes) {
                                    Text("30분").tag(30)
                                    Text("1시간").tag(60)
                                    Text("2시간").tag(120)
                                    Text("3시간").tag(180)
                                }
                                .pickerStyle(.menu)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .onChange(of: notificationIntervalMinutes) { _, minutes in
                                store.settings.notificationIntervalMinutes = minutes
                                store.saveSettings()
                                NotificationManager.shared.schedule(
                                    words: store.words.filter { $0.memorized },
                                    intervalMinutes: minutes
                                )
                            }
                        }
                    }

                    Spacer(minLength: 32)
                }

                .scrollDismissesKeyboard(.immediately)

                // ── 유저 전환 토스트 ────────────────────────────
                if let msg = toastMessage {
                    Text(msg)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: Capsule())
                        .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                        .padding(.top, 16)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .zIndex(10)
                }
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .animation(.spring(response: 0.35, dampingFraction: 0.75), value: toastMessage)
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                token        = store.settings.githubToken
                owner        = store.settings.githubOwner
                repo         = store.settings.githubRepo
                googleTtsKey = store.settings.googleTtsKey
                notificationsEnabled        = store.settings.notificationsEnabled
                notificationIntervalMinutes = store.settings.notificationIntervalMinutes
                Task { await NotificationManager.shared.checkStatus() }
            }
        }
    }

    // MARK: - Token Field (항상 마스킹, 편집 가능)

    @ViewBuilder
    private var tokenField: some View {
        SecureField("Personal Access Token", text: $token)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .textSelection(.disabled)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
    }

    // MARK: - User Profile Menu

    private var userProfileMenu: some View {
        Menu {
            Section("사용자 선택") {
                Button {
                    switchToUser("yd", displayName: "YD")
                } label: {
                    Label("YD", systemImage: store.settings.currentUser == "yd" ? "checkmark" : "person")
                }

                Button {
                    switchToUser("kony", displayName: "kony")
                } label: {
                    Label("kony", systemImage: store.settings.currentUser == "kony" ? "checkmark" : "person")
                }
            }
        } label: {
            Text(userInitials)
                .font(.system(size: userInitials.count > 2 ? 11 : 14, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 36, height: 36)
                .glassEffect(in: Circle())
        }
    }

    // MARK: - Switch User + Toast

    private func switchToUser(_ user: String, displayName: String) {
        guard store.settings.currentUser != user else { return }
        withAnimation { toastMessage = "\(displayName)로 전환되었습니다" }
        Task {
            await store.switchUser(to: user)
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            withAnimation { toastMessage = nil }
        }
    }

    // MARK: - Section Builder

    @ViewBuilder
    private func settingsSection<Content: View>(
        header: String? = nil,
        footer: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let header {
                Text(header.uppercased())
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)
            }
            VStack(spacing: 0) { content() }
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            if let footer {
                Text(footer)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }

    // MARK: - Stat Row

    @ViewBuilder
    private func statRow(_ label: String, icon: String, count: Int) -> some View {
        HStack {
            Label(label, systemImage: icon)
            Spacer()
            Text("\(count)개").foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Notification Helpers

    private var intervalLabel: String {
        switch notificationIntervalMinutes {
        case 30:  return "30분"
        case 60:  return "1시간"
        case 120: return "2시간"
        case 180: return "3시간"
        default:  return "\(notificationIntervalMinutes)분"
        }
    }

    private func handleNotificationToggle(_ enabled: Bool) async {
        if enabled {
            await NotificationManager.shared.requestPermission()
            if NotificationManager.shared.isAuthorized {
                store.settings.notificationsEnabled = true
                store.saveSettings()
                NotificationManager.shared.schedule(
                    words: store.words.filter { $0.memorized },
                    intervalMinutes: notificationIntervalMinutes
                )
            } else {
                // 권한 거부 → 토글 되돌리기
                await MainActor.run { notificationsEnabled = false }
            }
        } else {
            store.settings.notificationsEnabled = false
            store.saveSettings()
            NotificationManager.shared.cancelAll()
        }
    }

    // MARK: - Save & Sync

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
