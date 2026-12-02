import React, { useState, useEffect, useRef } from 'react';
import {
  Modal, View, Text, TextInput, TouchableOpacity,
  ScrollView, StyleSheet, KeyboardAvoidingView, Platform, Pressable, Alert,
} from 'react-native';
import { Sentence, RubySegment } from '../types';
import { Colors } from '../constants/colors';
import HlSelector from './HlSelector';

interface Props {
  visible: boolean;
  sentence?: Sentence | null;
  onSave: (s: Omit<Sentence, 'id'>) => void;
  onClose: () => void;
}

function parseSentSegments(text: string): RubySegment[] {
  // 한자/비한자 구분으로 세그먼트 분리
  const segments: RubySegment[] = [];
  let cur = '';
  let isKanji = false;

  const isKanjiChar = (ch: string) => {
    const cp = ch.codePointAt(0) ?? 0;
    return (cp >= 0x4E00 && cp <= 0x9FFF) ||
           (cp >= 0x3400 && cp <= 0x4DBF) ||
           (cp >= 0xF900 && cp <= 0xFAFF);
  };

  for (const ch of text) {
    const k = isKanjiChar(ch);
    if (cur === '') {
      isKanji = k;
      cur = ch;
    } else if (k === isKanji) {
      cur += ch;
    } else {
      segments.push({ t: cur });
      isKanji = k;
      cur = ch;
    }
  }
  if (cur) segments.push({ t: cur });
  return segments;
}

export default function SentenceModal({ visible, sentence, onSave, onClose }: Props) {
  const [s, setS] = useState('');
  const [t, setT] = useState('');
  const [ruby, setRuby] = useState<RubySegment[]>([]);
  const [hl, setHl] = useState<number[]>([]);
  const prevText = useRef('');

  useEffect(() => {
    if (visible) {
      setS(sentence?.s ?? '');
      setT(sentence?.t ?? '');
      setRuby(sentence?.ruby ?? []);
      setHl(sentence?.hl ?? []);
      prevText.current = sentence?.s ?? '';
    }
  }, [visible, sentence]);

  // 문장 텍스트 변경 시 세그먼트 재생성
  useEffect(() => {
    if (!s.trim()) { setRuby([]); return; }
    if (s === prevText.current) return;
    // 텍스트가 바뀌면 새로 파싱 (후리가나는 초기화)
    if (prevText.current !== s) {
      const segs = parseSentSegments(s);
      setRuby(segs);
      setHl([]);
      prevText.current = s;
    }
  }, [s]);

  const updateFurigana = (segIdx: number, furigana: string) => {
    const next = [...ruby];
    next[segIdx] = { ...next[segIdx], f: furigana || undefined };
    setRuby(next);
  };

  const handleSave = () => {
    if (!s.trim()) return;
    onSave({ s: s.trim(), t: t.trim(), ruby, hl });
  };

  return (
    <Modal visible={visible} transparent animationType="slide" onRequestClose={onClose}>
      <Pressable style={styles.overlay} onPress={onClose}>
        <Pressable style={styles.sheet} onPress={() => {}}>
          <KeyboardAvoidingView behavior={Platform.OS === 'ios' ? 'padding' : undefined}>
            <View style={styles.handle} />
            <Text style={styles.title}>{sentence ? '문장 편집' : '문장 추가'}</Text>

            <ScrollView showsVerticalScrollIndicator={false} keyboardShouldPersistTaps="handled">
              {/* 문장 입력 */}
              <View style={styles.field}>
                <Text style={styles.label}>일본어 문장 *</Text>
                <TextInput
                  style={[styles.input, styles.textarea]}
                  value={s}
                  onChangeText={setS}
                  placeholder="日本語の文章を入力"
                  placeholderTextColor={Colors.textLight}
                  multiline
                  numberOfLines={3}
                  autoFocus={!sentence}
                />
              </View>

              {/* 한국어 번역 */}
              <View style={styles.field}>
                <Text style={styles.label}>한국어 번역</Text>
                <TextInput
                  style={[styles.input, styles.textarea]}
                  value={t}
                  onChangeText={setT}
                  placeholder="한국어 번역"
                  placeholderTextColor={Colors.textLight}
                  multiline
                  numberOfLines={2}
                />
              </View>

              {/* 후리가나 입력 */}
              {ruby.length > 0 && (
                <View style={styles.field}>
                  <Text style={styles.label}>후리가나</Text>
                  <View style={styles.rubyGrid}>
                    {ruby.map((seg, i) => (
                      <View key={i} style={styles.rubyItem}>
                        <Text style={styles.rubySegText}>{seg.t}</Text>
                        <TextInput
                          style={styles.rubyInput}
                          value={seg.f ?? ''}
                          onChangeText={v => updateFurigana(i, v)}
                          placeholder="ふりがな"
                          placeholderTextColor={Colors.textLight}
                        />
                      </View>
                    ))}
                  </View>
                </View>
              )}

              {/* 형광펜 강조 */}
              {s.trim().length > 0 && (
                <View style={styles.field}>
                  <HlSelector
                    text={s}
                    initialPositions={hl}
                    onChange={setHl}
                  />
                </View>
              )}
            </ScrollView>

            <View style={styles.btnRow}>
              <TouchableOpacity style={styles.cancelBtn} onPress={onClose}>
                <Text style={styles.cancelText}>취소</Text>
              </TouchableOpacity>
              <TouchableOpacity
                style={[styles.saveBtn, !s.trim() && styles.saveBtnDisabled]}
                onPress={handleSave}
                disabled={!s.trim()}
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
    maxHeight: '92%',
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
    minHeight: 72,
    textAlignVertical: 'top',
  },
  rubyGrid: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 8,
  },
  rubyItem: {
    alignItems: 'center',
    minWidth: 44,
  },
  rubySegText: {
    fontSize: 18,
    color: Colors.text,
    marginBottom: 4,
    textAlign: 'center',
  },
  rubyInput: {
    borderWidth: 1,
    borderColor: Colors.border,
    borderRadius: 6,
    paddingHorizontal: 6,
    paddingVertical: 4,
    fontSize: 12,
    color: Colors.text,
    width: 60,
    textAlign: 'center',
    backgroundColor: '#fafafa',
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
