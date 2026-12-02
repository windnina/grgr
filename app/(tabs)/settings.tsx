import React, { useState, useEffect } from 'react';
import {
  View, Text, TextInput, TouchableOpacity, ScrollView,
  StyleSheet, Switch, Alert, Platform,
} from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { Ionicons } from '@expo/vector-icons';
import { useVocab } from '../../store/VocabContext';
import { Colors } from '../../constants/colors';
import {
  requestNotificationPermission,
  scheduleQuizNotifications,
  cancelAllQuizNotifications,
  sendTestNotification,
} from '../../services/notifications';

const QUIZ_MODES = [
  { key: 'jp2kr', label: '일본어 → 한국어' },
  { key: 'kr2jp', label: '한국어 → 일본어' },
  { key: 'both', label: '랜덤 (둘 다)' },
] as const;

export default function SettingsScreen() {
  const { state, updateSettings, loadData } = useVocab();
  const { settings, words } = state;
  const insets = useSafeAreaInsets();

  const [form, setForm] = useState({ ...settings });
  const [timeInput, setTimeInput] = useState('');
  const [isSaving, setIsSaving] = useState(false);

  useEffect(() => {
    setForm({ ...settings });
  }, [settings]);

  const save = async () => {
    setIsSaving(true);
    await updateSettings(form);
    setIsSaving(false);
    Alert.alert('저장', '설정이 저장되었습니다.');
  };

  const handleSync = async () => {
    await updateSettings(form);
    await loadData();
    Alert.alert('동기화', 'GitHub에서 데이터를 불러왔습니다.');
  };

  const handleNotificationToggle = async (val: boolean) => {
    if (val) {
      const granted = await requestNotificationPermission();
      if (!granted) {
        Alert.alert('알림 권한', '설정 앱에서 알림 권한을 허용해주세요.');
        return;
      }
      setForm(f => ({ ...f, notificationsEnabled: true }));
      if (words.length > 0) {
        await scheduleQuizNotifications(form.notificationTimes, words, form.quizMode);
        Alert.alert('알림 설정', `매일 ${form.notificationTimes.join(', ')}에 단어 테스트 알림이 옵니다.`);
      }
    } else {
      await cancelAllQuizNotifications();
      setForm(f => ({ ...f, notificationsEnabled: false }));
    }
    await updateSettings({ ...form, notificationsEnabled: val });
  };

  const addTime = () => {
    const t = timeInput.trim();
    if (!/^\d{1,2}:\d{2}$/.test(t)) {
      Alert.alert('형식 오류', 'HH:MM 형식으로 입력해주세요 (예: 09:00)');
      return;
    }
    const times = [...form.notificationTimes, t];
    setForm(f => ({ ...f, notificationTimes: times }));
    setTimeInput('');
  };

  const removeTime = (t: string) => {
    setForm(f => ({ ...f, notificationTimes: f.notificationTimes.filter(x => x !== t) }));
  };

  const handleTestNotification = async () => {
    if (!words.length) {
      Alert.alert('단어 없음', '먼저 단어를 추가해주세요.');
      return;
    }
    const granted = await requestNotificationPermission();
    if (!granted) {
      Alert.alert('알림 권한', '설정 앱에서 알림 권한을 허용해주세요.');
      return;
    }
    const random = words[Math.floor(Math.random() * words.length)];
    await sendTestNotification(random);
    Alert.alert('테스트 알림', '3초 후 테스트 알림이 발송됩니다.');
  };

  const handleApplyNotifications = async () => {
    if (!words.length) {
      Alert.alert('단어 없음', '먼저 단어를 추가해주세요.');
      return;
    }
    await scheduleQuizNotifications(form.notificationTimes, words, form.quizMode);
    Alert.alert('알림 적용', `${form.notificationTimes.length}개의 알림이 예약되었습니다.`);
  };

  const TAB_H = 49;

  return (
    <View style={{ flex: 1, backgroundColor: '#fff' }}>
      {/* Large title header */}
      <View style={[largeHeaderStyle.header, { paddingTop: insets.top }]}>
        <Text style={largeHeaderStyle.largeTitle}>설정</Text>
      </View>

    <ScrollView style={[styles.container, { paddingBottom: insets.bottom }]}
      contentContainerStyle={[styles.content, { paddingTop: 8 }]}>

      {/* GitHub 설정 */}
      <View style={styles.section}>
        <Text style={styles.sectionTitle}>GitHub 연동</Text>
        <Text style={styles.sectionDesc}>단어 데이터를 GitHub에 저장합니다</Text>

        <View style={styles.field}>
          <Text style={styles.label}>단어장 이름</Text>
          <TextInput
            style={styles.input}
            value={form.vocabName}
            onChangeText={v => setForm(f => ({ ...f, vocabName: v }))}
            placeholder="myvocab"
            placeholderTextColor={Colors.textLight}
            autoCapitalize="none"
          />
        </View>

        <View style={styles.field}>
          <Text style={styles.label}>GitHub 토큰 (Personal Access Token)</Text>
          <TextInput
            style={styles.input}
            value={form.githubToken}
            onChangeText={v => setForm(f => ({ ...f, githubToken: v }))}
            placeholder="ghp_xxxxxxxxxxxx"
            placeholderTextColor={Colors.textLight}
            autoCapitalize="none"
            secureTextEntry
          />
        </View>

        <View style={styles.row}>
          <View style={[styles.field, { flex: 1 }]}>
            <Text style={styles.label}>Owner (사용자명)</Text>
            <TextInput
              style={styles.input}
              value={form.githubOwner}
              onChangeText={v => setForm(f => ({ ...f, githubOwner: v }))}
              placeholder="username"
              placeholderTextColor={Colors.textLight}
              autoCapitalize="none"
            />
          </View>
          <View style={{ width: 10 }} />
          <View style={[styles.field, { flex: 1 }]}>
            <Text style={styles.label}>저장소 이름</Text>
            <TextInput
              style={styles.input}
              value={form.githubRepo}
              onChangeText={v => setForm(f => ({ ...f, githubRepo: v }))}
              placeholder="vocab-data"
              placeholderTextColor={Colors.textLight}
              autoCapitalize="none"
            />
          </View>
        </View>

        <View style={styles.field}>
          <Text style={styles.label}>브랜치</Text>
          <TextInput
            style={styles.input}
            value={form.githubBranch}
            onChangeText={v => setForm(f => ({ ...f, githubBranch: v }))}
            placeholder="main"
            placeholderTextColor={Colors.textLight}
            autoCapitalize="none"
          />
        </View>

        <TouchableOpacity style={styles.syncBtn} onPress={handleSync}>
          <Ionicons name="cloud-download-outline" size={18} color={Colors.primary} />
          <Text style={styles.syncBtnText}>GitHub에서 데이터 불러오기</Text>
        </TouchableOpacity>
      </View>

      {/* TTS 설정 */}
      <View style={styles.section}>
        <Text style={styles.sectionTitle}>음성 합성 (TTS)</Text>
        <Text style={styles.sectionDesc}>Google Cloud Text-to-Speech API</Text>

        <View style={styles.field}>
          <Text style={styles.label}>Google Cloud API 키</Text>
          <TextInput
            style={styles.input}
            value={form.ttsApiKey}
            onChangeText={v => setForm(f => ({ ...f, ttsApiKey: v }))}
            placeholder="AIzaSy..."
            placeholderTextColor={Colors.textLight}
            autoCapitalize="none"
            secureTextEntry
          />
        </View>
      </View>

      {/* 알림 설정 */}
      <View style={styles.section}>
        <Text style={styles.sectionTitle}>단어 테스트 알림</Text>
        <Text style={styles.sectionDesc}>매일 설정한 시간에 단어 퀴즈 알림이 옵니다</Text>

        <View style={styles.switchRow}>
          <Text style={styles.label}>알림 활성화</Text>
          <Switch
            value={form.notificationsEnabled}
            onValueChange={handleNotificationToggle}
            trackColor={{ false: Colors.border, true: Colors.primary }}
            thumbColor="#fff"
          />
        </View>

        {form.notificationsEnabled && (
          <>
            <View style={styles.field}>
              <Text style={styles.label}>알림 시간 추가 (HH:MM)</Text>
              <View style={styles.timeInputRow}>
                <TextInput
                  style={[styles.input, { flex: 1 }]}
                  value={timeInput}
                  onChangeText={setTimeInput}
                  placeholder="09:00"
                  placeholderTextColor={Colors.textLight}
                  keyboardType="numbers-and-punctuation"
                  maxLength={5}
                />
                <TouchableOpacity style={styles.addTimeBtn} onPress={addTime}>
                  <Ionicons name="add" size={20} color="#fff" />
                </TouchableOpacity>
              </View>
              <View style={styles.timeChips}>
                {form.notificationTimes.map(t => (
                  <View key={t} style={styles.timeChip}>
                    <Text style={styles.timeChipText}>{t}</Text>
                    <TouchableOpacity onPress={() => removeTime(t)}>
                      <Ionicons name="close" size={14} color={Colors.textSub} />
                    </TouchableOpacity>
                  </View>
                ))}
              </View>
            </View>

            <View style={styles.field}>
              <Text style={styles.label}>퀴즈 방향</Text>
              <View style={styles.quizModeRow}>
                {QUIZ_MODES.map(mode => (
                  <TouchableOpacity
                    key={mode.key}
                    style={[styles.modeBtn, form.quizMode === mode.key && styles.modeBtnOn]}
                    onPress={() => setForm(f => ({ ...f, quizMode: mode.key }))}
                  >
                    <Text style={[styles.modeBtnText, form.quizMode === mode.key && styles.modeBtnTextOn]}>
                      {mode.label}
                    </Text>
                  </TouchableOpacity>
                ))}
              </View>
            </View>

            <View style={styles.notifBtnRow}>
              <TouchableOpacity style={styles.outlineBtn} onPress={handleTestNotification}>
                <Ionicons name="notifications-outline" size={16} color={Colors.primary} />
                <Text style={styles.outlineBtnText}>테스트 알림 보내기</Text>
              </TouchableOpacity>
              <TouchableOpacity style={styles.outlineBtn} onPress={handleApplyNotifications}>
                <Ionicons name="checkmark-circle-outline" size={16} color={Colors.success} />
                <Text style={[styles.outlineBtnText, { color: Colors.success }]}>알림 일정 적용</Text>
              </TouchableOpacity>
            </View>
          </>
        )}
      </View>

      {/* 저장 버튼 */}
      <TouchableOpacity style={styles.saveBtn} onPress={save} disabled={isSaving}>
        <Text style={styles.saveBtnText}>{isSaving ? '저장 중...' : '설정 저장'}</Text>
      </TouchableOpacity>
    </ScrollView>
    </View>
  );
}

const largeHeaderStyle = StyleSheet.create({
  header: {
    flexDirection: 'row', alignItems: 'flex-end', justifyContent: 'space-between',
    paddingHorizontal: 16, paddingBottom: 10,
    borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: '#e5e5ea',
    backgroundColor: '#fff',
  },
  largeTitle: { fontSize: 34, fontWeight: '700', color: '#000', letterSpacing: 0.37, paddingTop: 8 },
});

const styles = StyleSheet.create({
  container: {
    flex: 1,
    backgroundColor: Colors.bg,
  },
  content: {
    padding: 16,
    paddingBottom: 50,
  },
  section: {
    backgroundColor: '#fff',
    borderRadius: 14,
    padding: 16,
    marginBottom: 14,
    shadowColor: '#000',
    shadowOffset: { width: 0, height: 1 },
    shadowOpacity: 0.05,
    shadowRadius: 3,
    elevation: 2,
  },
  sectionTitle: {
    fontSize: 16,
    fontWeight: '700',
    color: Colors.text,
    marginBottom: 2,
  },
  sectionDesc: {
    fontSize: 12,
    color: Colors.textMuted,
    marginBottom: 14,
  },
  field: {
    marginBottom: 12,
  },
  row: {
    flexDirection: 'row',
  },
  label: {
    fontSize: 13,
    fontWeight: '500',
    color: Colors.textSub,
    marginBottom: 6,
  },
  input: {
    borderWidth: 1,
    borderColor: Colors.border,
    borderRadius: 8,
    paddingHorizontal: 12,
    paddingVertical: 10,
    fontSize: 15,
    color: Colors.text,
    backgroundColor: '#fafafa',
  },
  switchRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    marginBottom: 16,
  },
  timeInputRow: {
    flexDirection: 'row',
    gap: 8,
  },
  addTimeBtn: {
    backgroundColor: Colors.primary,
    borderRadius: 8,
    paddingHorizontal: 14,
    justifyContent: 'center',
  },
  timeChips: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 6,
    marginTop: 8,
  },
  timeChip: {
    flexDirection: 'row',
    alignItems: 'center',
    backgroundColor: Colors.primaryLight,
    borderRadius: 14,
    paddingHorizontal: 10,
    paddingVertical: 4,
    gap: 4,
  },
  timeChipText: {
    fontSize: 13,
    color: Colors.primary,
    fontWeight: '600',
  },
  quizModeRow: {
    gap: 6,
  },
  modeBtn: {
    paddingHorizontal: 14,
    paddingVertical: 8,
    borderRadius: 8,
    borderWidth: 1,
    borderColor: Colors.borderDark,
    marginBottom: 4,
  },
  modeBtnOn: {
    backgroundColor: Colors.primary,
    borderColor: Colors.primary,
  },
  modeBtnText: {
    fontSize: 14,
    color: Colors.textSub,
  },
  modeBtnTextOn: {
    color: '#fff',
    fontWeight: '600',
  },
  notifBtnRow: {
    gap: 8,
    marginTop: 4,
  },
  outlineBtn: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 6,
    padding: 10,
    borderWidth: 1,
    borderColor: Colors.border,
    borderRadius: 8,
  },
  outlineBtnText: {
    fontSize: 14,
    color: Colors.primary,
  },
  syncBtn: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 8,
    paddingVertical: 10,
    paddingHorizontal: 14,
    borderWidth: 1,
    borderColor: Colors.primary,
    borderRadius: 8,
    justifyContent: 'center',
    marginTop: 4,
  },
  syncBtnText: {
    fontSize: 14,
    color: Colors.primary,
    fontWeight: '500',
  },
  saveBtn: {
    backgroundColor: Colors.primary,
    borderRadius: 12,
    paddingVertical: 15,
    alignItems: 'center',
    marginTop: 6,
  },
  saveBtnText: {
    fontSize: 16,
    fontWeight: '700',
    color: '#fff',
  },
});
