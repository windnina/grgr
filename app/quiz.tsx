import React, { useState, useEffect, useMemo } from 'react';
import {
  View, Text, TouchableOpacity, StyleSheet, ScrollView,
} from 'react-native';
import { useLocalSearchParams, useRouter } from 'expo-router';
import { Ionicons } from '@expo/vector-icons';
import { useVocab } from '../store/VocabContext';
import { Colors } from '../constants/colors';
import { Word } from '../types';
import { speakJapanese } from '../services/tts';

function shuffle<T>(arr: T[]): T[] {
  const a = [...arr];
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
}

export default function QuizScreen() {
  const params = useLocalSearchParams<{
    wordId: string;
    mode: string;
    word: string;
    reading: string;
    meaning: string;
  }>();
  const router = useRouter();
  const { state } = useVocab();
  const { words, settings } = state;

  const targetWord: Word | undefined = words.find(w => w.id === params.wordId) ?? {
    id: params.wordId ?? '',
    w: params.word ?? '',
    r: params.reading ?? '',
    m: params.meaning ?? '',
  };

  const mode = params.mode as 'jp2kr' | 'kr2jp' || 'jp2kr';

  // 선택지 생성 (정답 1개 + 오답 3개)
  const choices = useMemo(() => {
    const wrong = words
      .filter(w => w.id !== targetWord.id)
      .sort(() => Math.random() - 0.5)
      .slice(0, 3);

    const all = shuffle([targetWord, ...wrong]);
    return all.map(w => ({
      id: w.id,
      label: mode === 'jp2kr' ? w.m : w.w,
      isCorrect: w.id === targetWord.id,
    }));
  }, [targetWord, words, mode]);

  const question = mode === 'jp2kr'
    ? `${targetWord.w}${targetWord.r ? `\n(${targetWord.r})` : ''}`
    : targetWord.m;
  const questionLabel = mode === 'jp2kr' ? '이 단어의 뜻은?' : '이 뜻에 맞는 일본어는?';

  const [selected, setSelected] = useState<string | null>(null);
  const [revealed, setRevealed] = useState(false);

  const handleSelect = (id: string) => {
    if (revealed) return;
    setSelected(id);
    setRevealed(true);

    // 정답이면 TTS 재생
    if (id === targetWord.id && settings.ttsApiKey) {
      setTimeout(() => speakJapanese(targetWord.w, settings.ttsApiKey), 300);
    }
  };

  const handleNext = () => {
    // 랜덤 단어로 다시 퀴즈
    if (words.length > 1) {
      const pool = words.filter(w => w.id !== targetWord.id);
      const next = pool[Math.floor(Math.random() * pool.length)];
      router.replace({
        pathname: '/quiz',
        params: {
          wordId: next.id,
          mode,
          word: next.w,
          reading: next.r,
          meaning: next.m,
        },
      });
    } else {
      router.back();
    }
  };

  const isCorrect = selected === targetWord.id;

  return (
    <ScrollView style={styles.container} contentContainerStyle={styles.content}>
      {/* 문제 */}
      <View style={styles.questionCard}>
        <Text style={styles.questionLabel}>{questionLabel}</Text>
        <Text style={styles.questionText}>{question}</Text>
        {mode === 'jp2kr' && settings.ttsApiKey && (
          <TouchableOpacity
            style={styles.speakBtn}
            onPress={() => speakJapanese(targetWord.w, settings.ttsApiKey)}
          >
            <Ionicons name="volume-medium-outline" size={22} color={Colors.primary} />
          </TouchableOpacity>
        )}
      </View>

      {/* 선택지 */}
      <View style={styles.choices}>
        {choices.map(choice => {
          let chipStyle = styles.choiceBtn;
          let textStyle = styles.choiceText;
          if (revealed) {
            if (choice.isCorrect) {
              chipStyle = { ...chipStyle, ...styles.choiceCorrect };
              textStyle = { ...textStyle, color: '#fff' };
            } else if (choice.id === selected && !choice.isCorrect) {
              chipStyle = { ...chipStyle, ...styles.choiceWrong };
              textStyle = { ...textStyle, color: '#fff' };
            }
          } else if (selected === choice.id) {
            chipStyle = { ...chipStyle, ...styles.choiceSelected };
          }

          return (
            <TouchableOpacity
              key={choice.id}
              style={chipStyle}
              onPress={() => handleSelect(choice.id)}
              activeOpacity={0.75}
            >
              <Text style={textStyle}>{choice.label}</Text>
            </TouchableOpacity>
          );
        })}
      </View>

      {/* 결과 */}
      {revealed && (
        <View style={[styles.resultBox, isCorrect ? styles.resultCorrect : styles.resultWrong]}>
          <Ionicons
            name={isCorrect ? 'checkmark-circle' : 'close-circle'}
            size={28}
            color={isCorrect ? Colors.success : Colors.danger}
          />
          <View style={{ flex: 1 }}>
            <Text style={[styles.resultTitle, { color: isCorrect ? Colors.success : Colors.danger }]}>
              {isCorrect ? '정답입니다! 🎉' : '틀렸습니다'}
            </Text>
            {!isCorrect && (
              <Text style={styles.resultAnswer}>
                정답: {mode === 'jp2kr' ? targetWord.m : `${targetWord.w}${targetWord.r ? ` (${targetWord.r})` : ''}`}
              </Text>
            )}
          </View>
        </View>
      )}

      {/* 다음 버튼 */}
      {revealed && (
        <TouchableOpacity style={styles.nextBtn} onPress={handleNext}>
          <Text style={styles.nextBtnText}>다음 문제</Text>
          <Ionicons name="arrow-forward" size={18} color="#fff" />
        </TouchableOpacity>
      )}

      <TouchableOpacity style={styles.closeBtn} onPress={() => router.back()}>
        <Text style={styles.closeBtnText}>종료</Text>
      </TouchableOpacity>
    </ScrollView>
  );
}

const styles = StyleSheet.create({
  container: {
    flex: 1,
    backgroundColor: Colors.bg,
  },
  content: {
    padding: 20,
    paddingBottom: 60,
  },
  questionCard: {
    backgroundColor: '#fff',
    borderRadius: 16,
    padding: 24,
    alignItems: 'center',
    marginBottom: 24,
    shadowColor: '#000',
    shadowOffset: { width: 0, height: 2 },
    shadowOpacity: 0.08,
    shadowRadius: 8,
    elevation: 3,
  },
  questionLabel: {
    fontSize: 13,
    color: Colors.textMuted,
    marginBottom: 12,
    textAlign: 'center',
  },
  questionText: {
    fontSize: 32,
    fontWeight: '700',
    color: Colors.text,
    textAlign: 'center',
    lineHeight: 42,
  },
  speakBtn: {
    marginTop: 16,
    padding: 10,
    borderRadius: 20,
    backgroundColor: Colors.primaryLight,
  },
  choices: {
    gap: 10,
    marginBottom: 20,
  },
  choiceBtn: {
    backgroundColor: '#fff',
    borderRadius: 12,
    paddingVertical: 16,
    paddingHorizontal: 20,
    borderWidth: 2,
    borderColor: Colors.border,
  },
  choiceSelected: {
    borderColor: Colors.primary,
    backgroundColor: Colors.primaryLight,
  },
  choiceCorrect: {
    borderColor: Colors.success,
    backgroundColor: Colors.success,
  },
  choiceWrong: {
    borderColor: Colors.danger,
    backgroundColor: Colors.danger,
  },
  choiceText: {
    fontSize: 17,
    color: Colors.text,
    textAlign: 'center',
    fontWeight: '500',
  },
  resultBox: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 12,
    padding: 16,
    borderRadius: 12,
    marginBottom: 16,
  },
  resultCorrect: {
    backgroundColor: '#e8f8ef',
    borderWidth: 1,
    borderColor: '#a8e6bf',
  },
  resultWrong: {
    backgroundColor: '#fdecea',
    borderWidth: 1,
    borderColor: '#f5a09a',
  },
  resultTitle: {
    fontSize: 16,
    fontWeight: '700',
  },
  resultAnswer: {
    fontSize: 14,
    color: Colors.textSub,
    marginTop: 2,
  },
  nextBtn: {
    backgroundColor: Colors.primary,
    borderRadius: 12,
    paddingVertical: 15,
    flexDirection: 'row',
    justifyContent: 'center',
    alignItems: 'center',
    gap: 8,
    marginBottom: 10,
  },
  nextBtnText: {
    fontSize: 16,
    fontWeight: '700',
    color: '#fff',
  },
  closeBtn: {
    paddingVertical: 12,
    alignItems: 'center',
  },
  closeBtnText: {
    fontSize: 15,
    color: Colors.textMuted,
  },
});
