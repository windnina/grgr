import React, { useState } from 'react';
import {
  Modal, View, Text, TextInput, TouchableOpacity,
  StyleSheet, KeyboardAvoidingView, Platform, ScrollView,
} from 'react-native';
import { Ionicons } from '@expo/vector-icons';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { Word } from '../types';

interface Props {
  visible: boolean;
  onClose: () => void;
  onSave: (word: Word) => Promise<void>;
  editWord?: Word | null;
}

function generateId() {
  return Date.now().toString(36) + Math.random().toString(36).slice(2);
}

export default function AddWordModal({ visible, onClose, onSave, editWord }: Props) {
  const insets = useSafeAreaInsets();
  const [w, setW] = useState(editWord?.w ?? '');
  const [r, setR] = useState(editWord?.r ?? '');
  const [m, setM] = useState(editWord?.m ?? '');
  const [km, setKm] = useState(editWord?.km ?? '');
  const [saving, setSaving] = useState(false);

  React.useEffect(() => {
    if (visible) {
      setW(editWord?.w ?? '');
      setR(editWord?.r ?? '');
      setM(editWord?.m ?? '');
      setKm(editWord?.km ?? '');
    }
  }, [visible, editWord]);

  const handleSave = async () => {
    if (!w.trim() || !m.trim()) return;
    setSaving(true);
    const word: Word = {
      id: editWord?.id ?? generateId(),
      w: w.trim(),
      r: r.trim(),
      m: m.trim(),
      km: km.trim() || undefined,
      mem: editWord?.mem ?? false,
      pos: editWord?.pos,
      notes: editWord?.notes,
    };
    await onSave(word);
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
          {/* 헤더 */}
          <View style={styles.header}>
            <TouchableOpacity onPress={onClose} hitSlop={12}>
              <Text style={styles.cancel}>취소</Text>
            </TouchableOpacity>
            <Text style={styles.title}>{editWord ? '단어 수정' : '단어 추가'}</Text>
            <TouchableOpacity onPress={handleSave} disabled={saving || !w.trim() || !m.trim()} hitSlop={12}>
              <Text style={[styles.save, (!w.trim() || !m.trim()) && styles.saveDisabled]}>
                {saving ? '저장 중...' : '저장'}
              </Text>
            </TouchableOpacity>
          </View>

          <ScrollView style={styles.form} keyboardShouldPersistTaps="handled">
            <View style={styles.fieldGroup}>
              <Text style={styles.label}>일본어 단어 *</Text>
              <TextInput
                style={styles.input}
                value={w}
                onChangeText={setW}
                placeholder="예: 防御"
                placeholderTextColor="#bbb"
                autoFocus
              />
            </View>
            <View style={styles.fieldGroup}>
              <Text style={styles.label}>히라가나 읽기</Text>
              <TextInput
                style={styles.input}
                value={r}
                onChangeText={setR}
                placeholder="예: ぼうぎょ"
                placeholderTextColor="#bbb"
              />
            </View>
            <View style={styles.fieldGroup}>
              <Text style={styles.label}>한국어 뜻 *</Text>
              <TextInput
                style={styles.input}
                value={m}
                onChangeText={setM}
                placeholder="예: 방어, 수비"
                placeholderTextColor="#bbb"
              />
            </View>
            <View style={styles.fieldGroup}>
              <Text style={styles.label}>한자 훈독 <Text style={styles.optional}>(선택)</Text></Text>
              <TextInput
                style={styles.input}
                value={km}
                onChangeText={setKm}
                placeholder="예: 막을방, 거느릴어"
                placeholderTextColor="#bbb"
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
  optional: { fontWeight: '400', color: '#bbb' },
  input: {
    borderWidth: 1, borderColor: '#e5e5ea', borderRadius: 10,
    paddingHorizontal: 14, paddingVertical: 12,
    fontSize: 17, color: '#111',
    backgroundColor: '#fafafa',
  },
});
