import React, { useState } from 'react';
import {
  Modal, View, Text, TextInput, TouchableOpacity,
  StyleSheet, KeyboardAvoidingView, Platform, ScrollView,
} from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { Sentence } from '../types';

interface Props {
  visible: boolean;
  onClose: () => void;
  onSave: (sentence: Sentence) => Promise<void>;
  editSentence?: Sentence | null;
}

function generateId() {
  return Date.now().toString(36) + Math.random().toString(36).slice(2);
}

export default function AddSentenceModal({ visible, onClose, onSave, editSentence }: Props) {
  const insets = useSafeAreaInsets();
  const [s, setS] = useState(editSentence?.s ?? '');
  const [t, setT] = useState(editSentence?.t ?? '');
  const [saving, setSaving] = useState(false);

  React.useEffect(() => {
    if (visible) {
      setS(editSentence?.s ?? '');
      setT(editSentence?.t ?? '');
    }
  }, [visible, editSentence]);

  const handleSave = async () => {
    if (!s.trim() || !t.trim()) return;
    setSaving(true);
    const sentence: Sentence = {
      id: editSentence?.id ?? generateId(),
      s: s.trim(),
      t: t.trim(),
      mem: editSentence?.mem ?? false,
      ruby: editSentence?.ruby,
      hl: editSentence?.hl,
    };
    await onSave(sentence);
    setSaving(false);
    onClose();
  };

  return (
    <Modal visible={visible} animationType="slide" presentationStyle="pageSheet">
      <KeyboardAvoidingView
        style={{ flex: 1 }}
        behavior={Platform.OS === 'ios' ? 'padding' : 'height'}
      >
        <View style={[styles.container, { paddingTop: insets.top + 16 }]}>
          <View style={styles.header}>
            <TouchableOpacity onPress={onClose} hitSlop={12}>
              <Text style={styles.cancel}>취소</Text>
            </TouchableOpacity>
            <Text style={styles.title}>{editSentence ? '문장 수정' : '문장 추가'}</Text>
            <TouchableOpacity onPress={handleSave} disabled={saving || !s.trim() || !t.trim()} hitSlop={12}>
              <Text style={[styles.save, (!s.trim() || !t.trim()) && styles.saveDisabled]}>
                {saving ? '저장 중...' : '저장'}
              </Text>
            </TouchableOpacity>
          </View>

          <ScrollView style={styles.form} keyboardShouldPersistTaps="handled">
            <View style={styles.fieldGroup}>
              <Text style={styles.label}>일본어 문장 *</Text>
              <TextInput
                style={[styles.input, styles.multiline]}
                value={s}
                onChangeText={setS}
                placeholder="예: 私は毎日日本語を勉強します。"
                placeholderTextColor="#bbb"
                multiline
                numberOfLines={3}
                textAlignVertical="top"
                autoFocus
              />
            </View>
            <View style={styles.fieldGroup}>
              <Text style={styles.label}>한국어 번역 *</Text>
              <TextInput
                style={[styles.input, styles.multiline]}
                value={t}
                onChangeText={setT}
                placeholder="예: 나는 매일 일본어를 공부합니다."
                placeholderTextColor="#bbb"
                multiline
                numberOfLines={3}
                textAlignVertical="top"
              />
            </View>
          </ScrollView>
        </View>
      </KeyboardAvoidingView>
    </Modal>
  );
}

const styles = StyleSheet.create({
  container: { flex: 1, backgroundColor: '#fff' },
  header: {
    flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between',
    paddingHorizontal: 20, paddingBottom: 16,
    borderBottomWidth: 1, borderBottomColor: '#f0f0f0',
  },
  cancel: { fontSize: 17, color: '#007AFF' },
  title: { fontSize: 17, fontWeight: '600', color: '#111' },
  save: { fontSize: 17, fontWeight: '600', color: '#007AFF' },
  saveDisabled: { color: '#bbb' },
  form: { flex: 1, padding: 20 },
  fieldGroup: { marginBottom: 20 },
  label: { fontSize: 13, color: '#8e8e93', fontWeight: '600', marginBottom: 8, textTransform: 'uppercase', letterSpacing: 0.3 },
  input: {
    borderWidth: 1, borderColor: '#e5e5ea', borderRadius: 10,
    paddingHorizontal: 14, paddingVertical: 12,
    fontSize: 17, color: '#111', backgroundColor: '#fafafa',
  },
  multiline: { minHeight: 90, lineHeight: 24 },
});
