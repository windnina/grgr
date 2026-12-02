import React, { useState, useEffect } from 'react';
import {
  Modal, View, Text, TextInput, TouchableOpacity,
  ScrollView, StyleSheet, KeyboardAvoidingView, Platform, Pressable,
} from 'react-native';
import { Ionicons } from '@expo/vector-icons';
import { Word } from '../types';
import { Colors } from '../constants/colors';

const POS_OPTIONS = ['명사', '동사', '형용사', 'な형용사', '부사', '조사', '접속사', '감동사'];

interface Props {
  visible: boolean;
  word?: Word | null;
  onSave: (word: Omit<Word, 'id'>) => void;
  onClose: () => void;
}

export default function WordModal({ visible, word, onSave, onClose }: Props) {
  const [w, setW] = useState('');
  const [r, setR] = useState('');
  const [m, setM] = useState('');
  const [pos, setPos] = useState('');
  const [notes, setNotes] = useState('');

  useEffect(() => {
    if (visible) {
      setW(word?.w ?? '');
      setR(word?.r ?? '');
      setM(word?.m ?? '');
      setPos(word?.pos ?? '');
      setNotes(word?.notes ?? '');
    }
  }, [visible, word]);

  const handleSave = () => {
    if (!w.trim() || !m.trim()) return;
    onSave({ w: w.trim(), r: r.trim(), m: m.trim(), pos: pos.trim(), notes: notes.trim(), mem: word?.mem });
  };

  return (
    <Modal visible={visible} transparent animationType="slide" onRequestClose={onClose}>
      <Pressable style={styles.overlay} onPress={onClose}>
        <Pressable style={styles.sheet} onPress={() => {}}>
          <KeyboardAvoidingView behavior={Platform.OS === 'ios' ? 'padding' : undefined}>
            <View style={styles.handle} />
            <Text style={styles.title}>{word ? '단어 편집' : '단어 추가'}</Text>

            <ScrollView showsVerticalScrollIndicator={false}>
              <View style={styles.field}>
                <Text style={styles.label}>일본어 단어 *</Text>
                <TextInput
                  style={styles.input}
                  value={w}
                  onChangeText={setW}
                  placeholder="日本語の単語"
                  placeholderTextColor={Colors.textLight}
                  autoFocus={!word}
                />
              </View>

              <View style={styles.field}>
                <Text style={styles.label}>읽기 (후리가나)</Text>
                <TextInput
                  style={styles.input}
                  value={r}
                  onChangeText={setR}
                  placeholder="よみかた"
                  placeholderTextColor={Colors.textLight}
                />
              </View>

              <View style={styles.field}>
                <Text style={styles.label}>뜻 (한국어) *</Text>
                <TextInput
                  style={styles.input}
                  value={m}
                  onChangeText={setM}
                  placeholder="한국어 뜻"
                  placeholderTextColor={Colors.textLight}
                />
              </View>

              <View style={styles.field}>
                <Text style={styles.label}>품사</Text>
                <ScrollView horizontal showsHorizontalScrollIndicator={false}>
                  <View style={styles.posRow}>
                    {POS_OPTIONS.map(p => (
                      <TouchableOpacity
                        key={p}
                        style={[styles.posChip, pos === p && styles.posChipOn]}
                        onPress={() => setPos(pos === p ? '' : p)}
                      >
                        <Text style={[styles.posChipText, pos === p && styles.posChipTextOn]}>{p}</Text>
                      </TouchableOpacity>
                    ))}
                  </View>
                </ScrollView>
              </View>

              <View style={styles.field}>
                <Text style={styles.label}>메모</Text>
                <TextInput
                  style={[styles.input, styles.textarea]}
                  value={notes}
                  onChangeText={setNotes}
                  placeholder="예문, 참고사항 등"
                  placeholderTextColor={Colors.textLight}
                  multiline
                  numberOfLines={3}
                />
              </View>
            </ScrollView>

            <View style={styles.btnRow}>
              <TouchableOpacity style={styles.cancelBtn} onPress={onClose}>
                <Text style={styles.cancelText}>취소</Text>
              </TouchableOpacity>
              <TouchableOpacity
                style={[styles.saveBtn, (!w.trim() || !m.trim()) && styles.saveBtnDisabled]}
                onPress={handleSave}
                disabled={!w.trim() || !m.trim()}
              >
                <Text style={styles.saveText}>저장</Text>
              </TouchableOpacity>
            </View>
          </KeyboardAvoidingView>
        </Pressable>
      </Pressable>
    </Modal>
  );
}

const styles = StyleSheet.create({
  overlay: {
    flex: 1,
    backgroundColor: 'rgba(0,0,0,0.5)',
    justifyContent: 'flex-end',
  },
  sheet: {
    backgroundColor: '#fff',
    borderTopLeftRadius: 20,
    borderTopRightRadius: 20,
    padding: 20,
    paddingBottom: 36,
    maxHeight: '90%',
  },
  handle: {
    width: 40,
    height: 4,
    backgroundColor: Colors.border,
    borderRadius: 2,
    alignSelf: 'center',
    marginBottom: 16,
  },
  title: {
    fontSize: 18,
    fontWeight: '700',
    color: Colors.text,
    marginBottom: 20,
    textAlign: 'center',
  },
  field: {
    marginBottom: 16,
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
    fontSize: 16,
    color: Colors.text,
    backgroundColor: '#fafafa',
  },
  textarea: {
    height: 80,
    textAlignVertical: 'top',
  },
  posRow: {
    flexDirection: 'row',
    gap: 6,
    paddingVertical: 2,
  },
  posChip: {
    paddingHorizontal: 12,
    paddingVertical: 6,
    borderRadius: 14,
    borderWidth: 1,
    borderColor: Colors.borderDark,
    backgroundColor: '#fafafa',
  },
  posChipOn: {
    backgroundColor: Colors.primary,
    borderColor: Colors.primary,
  },
  posChipText: {
    fontSize: 13,
    color: Colors.textSub,
  },
  posChipTextOn: {
    color: '#fff',
    fontWeight: '600',
  },
  btnRow: {
    flexDirection: 'row',
    gap: 10,
    marginTop: 20,
  },
  cancelBtn: {
    flex: 1,
    paddingVertical: 14,
    borderRadius: 10,
    borderWidth: 1,
    borderColor: Colors.borderDark,
    alignItems: 'center',
  },
  cancelText: {
    fontSize: 16,
    color: Colors.textSub,
  },
  saveBtn: {
    flex: 2,
    paddingVertical: 14,
    borderRadius: 10,
    backgroundColor: Colors.primary,
    alignItems: 'center',
  },
  saveBtnDisabled: {
    backgroundColor: Colors.borderDark,
  },
  saveText: {
    fontSize: 16,
    fontWeight: '700',
    color: '#fff',
  },
});
