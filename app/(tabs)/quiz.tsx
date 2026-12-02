import React, { useState, useRef, useCallback } from 'react';
import {
  View, Text, TouchableOpacity, StyleSheet, ScrollView,
  Animated, Alert,
} from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { Ionicons } from '@expo/vector-icons';
import { useVocab } from '../../store/VocabContext';
import { Word, Sentence } from '../../types';

const DARK = '#111';
const TEAL = '#14b8a6';
const HEADER_H = 90;
const TAB_H = 49;

type QuizMode = 'word_jp2kr' | 'word_kr2jp' | 'sentence';
type QuizSource = 'all' | 'mem';

interface QuizQuestion {
  question: string;
  answer: string;
  hint?: string;
  choices: string[];
}

function shuffle<T>(arr: T[]): T[] {
  const a = [...arr];
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
}

function buildWordQuestions(words: Word[], mode: QuizMode, count: number): QuizQuestion[] {
  if (words.length < 4) return [];
  const pool = shuffle(words).slice(0, count);
  return pool.map(w => {
    const distractors = shuffle(words.filter(x => x.id !== w.id)).slice(0, 3);
    if (mode === 'word_jp2kr') {
      return { question: w.w, answer: w.m, hint: w.r, choices: shuffle([w.m, ...distractors.map(d => d.m)]) };
    }
    return { question: w.m, answer: w.w, hint: undefined, choices: shuffle([w.w, ...distractors.map(d => d.w)]) };
  });
}

function buildSentenceQuestions(sentences: Sentence[], count: number): QuizQuestion[] {
  if (sentences.length < 1) return [];
  const pool = shuffle(sentences).slice(0, count);
  return pool.map(s => {
    const dist = shuffle(sentences.filter(x => x.id !== s.id)).slice(0, 3);
    return { question: s.t, answer: s.s, hint: undefined, choices: shuffle([s.s, ...dist.map(d => d.s)]) };
  });
}

// --- Setup ---
function SetupScreen({ onStart }: { onStart: (mode: QuizMode, source: QuizSource, count: number) => void }) {
  const [mode, setMode] = useState<QuizMode>('word_jp2kr');
  const [source, setSource] = useState<QuizSource>('all');
  const [count, setCount] = useState(10);
  const { state } = useVocab();
  const words = Array.isArray(state.words) ? state.words : [];
  const sentences = Array.isArray(state.sentences) ? state.sentences : [];
  const insets = useSafeAreaInsets();

  const src = source === 'mem' ? (mode === 'sentence' ? sentences.filter(s => s.mem) : words.filter(w => w.mem)) : (mode === 'sentence' ? sentences : words);
  const canStart = mode === 'sentence' ? src.length >= 1 : src.length >= 4;

  return (
    <ScrollView contentContainerStyle={[setup.container, { paddingTop: HEADER_H + insets.top + 16, paddingBottom: TAB_H + insets.bottom + 20 }]}>
      <View style={setup.section}>
        <Text style={setup.sectionLabel}>시험 종류</Text>
        {([
          ['word_jp2kr', '단어 → 뜻', '일본어를 보고 한국어 뜻 선택'],
          ['word_kr2jp', '뜻 → 단어', '한국어 뜻을 보고 일본어 선택'],
          ['sentence', '문장 → 일본어', '한국어 문장을 보고 일본어 선택'],
        ] as [QuizMode, string, string][]).map(([m, label, desc]) => (
          <TouchableOpacity key={m} style={[setup.modeBtn, mode === m && setup.modeBtnActive]} onPress={() => setMode(m)}>
            <View style={{ flex: 1 }}>
              <Text style={[setup.modeLabel, mode === m && setup.modeLabelActive]}>{label}</Text>
              <Text style={[setup.modeDesc, mode === m && setup.modeDescActive]}>{desc}</Text>
            </View>
            {mode === m && <Ionicons name="checkmark-circle" size={20} color={DARK} />}
          </TouchableOpacity>
        ))}
      </View>

      <View style={setup.section}>
        <Text style={setup.sectionLabel}>출제 범위</Text>
        <View style={{ flexDirection: 'row', gap: 10 }}>
          {([['all', '전체'], ['mem', '★ 중요만']] as [QuizSource, string][]).map(([s, label]) => (
            <TouchableOpacity key={s} style={[setup.sourceBtn, source === s && setup.sourceBtnActive]} onPress={() => setSource(s)}>
              <Text style={[setup.sourceBtnText, source === s && setup.sourceBtnTextActive]}>{label}</Text>
            </TouchableOpacity>
          ))}
        </View>
        <Text style={setup.availableText}>사용 가능: {src.length}개{src.length < 4 && mode !== 'sentence' ? ' (최소 4개 필요)' : ''}</Text>
      </View>

      <View style={setup.section}>
        <Text style={setup.sectionLabel}>문제 수</Text>
        <View style={{ flexDirection: 'row', gap: 10, flexWrap: 'wrap' }}>
          {[5, 10, 20, 30].map(c => (
            <TouchableOpacity key={c} style={[setup.countBtn, count === c && setup.countBtnActive]} onPress={() => setCount(c)}>
              <Text style={[setup.countBtnText, count === c && setup.countBtnTextActive]}>{c}문제</Text>
            </TouchableOpacity>
          ))}
        </View>
      </View>

      <TouchableOpacity style={[setup.startBtn, !canStart && setup.startBtnDisabled]} onPress={() => canStart && onStart(mode, source, count)} activeOpacity={0.85}>
        <Text style={setup.startBtnText}>시험 시작</Text>
        <Ionicons name="arrow-forward" size={18} color="#fff" />
      </TouchableOpacity>
    </ScrollView>
  );
}

// --- Quiz ---
function QuizScreen({ questions, onFinish }: { questions: QuizQuestion[]; onFinish: (score: number) => void }) {
  const insets = useSafeAreaInsets();
  const [index, setIndex] = useState(0);
  const [selected, setSelected] = useState<string | null>(null);
  const [score, setScore] = useState(0);
  const q = questions[index];
  const isLast = index === questions.length - 1;

  const handleSelect = (choice: string) => {
    if (selected !== null) return;
    setSelected(choice);
    if (choice === q.answer) setScore(s => s + 1);
  };

  const handleNext = () => {
    const finalScore = score + (selected === q.answer ? 0 : 0); // already updated
    if (isLast) { onFinish(selected === q.answer ? score + 1 : score); return; }
    setSelected(null);
    setIndex(i => i + 1);
  };

  const progress = (index + 1) / questions.length;

  return (
    <View style={[quiz.container, { paddingTop: insets.top + 16, paddingBottom: TAB_H + insets.bottom + 16 }]}>
      <View style={quiz.headerRow}>
        <Text style={quiz.progress}>{index + 1} / {questions.length}</Text>
        <Text style={quiz.score}>점수 {score}</Text>
      </View>
      <View style={quiz.progressBar}><View style={[quiz.progressFill, { width: `${progress * 100}%` as any }]} /></View>
      <View style={quiz.questionBox}>
        <Text style={quiz.questionText}>{q.question}</Text>
        {q.hint ? <Text style={quiz.hintText}>{q.hint}</Text> : null}
      </View>
      <View style={quiz.choices}>
        {q.choices.map((choice, i) => {
          const isSelected = selected === choice;
          const isCorrect = choice === q.answer;
          let bg = '#f2f2f7';
          let color = '#1c1c1e';
          if (selected !== null) {
            if (isCorrect) { bg = '#d1fae5'; color = '#065f46'; }
            else if (isSelected) { bg = '#fee2e2'; color = '#991b1b'; }
          }
          return (
            <TouchableOpacity key={i} style={[quiz.choiceBtn, { backgroundColor: bg }]} onPress={() => handleSelect(choice)} activeOpacity={selected !== null ? 1 : 0.7}>
              <Text style={[quiz.choiceText, { color }]}>{choice}</Text>
              {selected !== null && isCorrect && <Ionicons name="checkmark-circle" size={20} color="#16a34a" />}
              {selected !== null && isSelected && !isCorrect && <Ionicons name="close-circle" size={20} color="#dc2626" />}
            </TouchableOpacity>
          );
        })}
      </View>
      {selected !== null && (
        <TouchableOpacity style={quiz.nextBtn} onPress={handleNext} activeOpacity={0.85}>
          <Text style={quiz.nextBtnText}>{isLast ? '결과 보기' : '다음 문제'}</Text>
          <Ionicons name="arrow-forward" size={18} color="#fff" />
        </TouchableOpacity>
      )}
    </View>
  );
}

// --- Result ---
function ResultScreen({ score, total, onRetry, onHome }: { score: number; total: number; onRetry: () => void; onHome: () => void }) {
  const insets = useSafeAreaInsets();
  const pct = Math.round((score / total) * 100);
  const emoji = pct >= 90 ? '🎉' : pct >= 70 ? '😊' : pct >= 50 ? '😐' : '😅';
  return (
    <View style={[result.container, { paddingBottom: TAB_H + insets.bottom + 16 }]}>
      <Text style={result.emoji}>{emoji}</Text>
      <Text style={result.scoreText}>{score} / {total}</Text>
      <Text style={result.pctText}>{pct}점</Text>
      <Text style={result.comment}>{pct >= 90 ? '완벽합니다!' : pct >= 70 ? '잘 하셨어요!' : pct >= 50 ? '조금 더 연습해봐요' : '다시 도전해보세요!'}</Text>
      <TouchableOpacity style={result.btn} onPress={onRetry}>
        <Ionicons name="refresh" size={18} color="#fff" />
        <Text style={result.btnText}>다시 하기</Text>
      </TouchableOpacity>
      <TouchableOpacity style={[result.btn, result.btnSecondary]} onPress={onHome}>
        <Ionicons name="home-outline" size={18} color={DARK} />
        <Text style={[result.btnText, { color: DARK }]}>처음으로</Text>
      </TouchableOpacity>
    </View>
  );
}

export default function QuizTab() {
  const { state } = useVocab();
  const insets = useSafeAreaInsets();
  const [phase, setPhase] = useState<'setup' | 'quiz' | 'result'>('setup');
  const [questions, setQuestions] = useState<QuizQuestion[]>([]);
  const [finalScore, setFinalScore] = useState(0);
  const [config, setConfig] = useState<{ mode: QuizMode; source: QuizSource; count: number } | null>(null);

  const words = Array.isArray(state.words) ? state.words : [];
  const sentences = Array.isArray(state.sentences) ? state.sentences : [];

  const handleStart = (mode: QuizMode, source: QuizSource, count: number) => {
    const sw = source === 'mem' ? words.filter(w => w.mem) : words;
    const ss = source === 'mem' ? sentences.filter(s => s.mem) : sentences;
    const qs = mode === 'sentence' ? buildSentenceQuestions(ss, count) : buildWordQuestions(sw, mode, count);
    if (qs.length === 0) { Alert.alert('오류', '문제를 만들 수 있는 항목이 부족합니다.'); return; }
    setConfig({ mode, source, count });
    setQuestions(qs);
    setPhase('quiz');
  };

  const handleRetry = () => { if (config) handleStart(config.mode, config.source, config.count); };

  return (
    <View style={{ flex: 1, backgroundColor: '#fff' }}>
      {/* Large title header */}
      <View style={[styles.header, { paddingTop: insets.top }]}>
        <Text style={styles.largeTitle}>시험</Text>
        {phase !== 'setup' && (
          <TouchableOpacity onPress={() => setPhase('setup')} hitSlop={8}>
            <Text style={styles.backBtn}>설정</Text>
          </TouchableOpacity>
        )}
      </View>

      {phase === 'setup' && <SetupScreen onStart={handleStart} />}
      {phase === 'quiz' && <QuizScreen questions={questions} onFinish={score => { setFinalScore(score); setPhase('result'); }} />}
      {phase === 'result' && <ResultScreen score={finalScore} total={questions.length} onRetry={handleRetry} onHome={() => setPhase('setup')} />}
    </View>
  );
}

const styles = StyleSheet.create({
  header: {
    flexDirection: 'row', alignItems: 'flex-end', justifyContent: 'space-between',
    paddingHorizontal: 16, paddingBottom: 10,
    borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: '#e5e5ea',
    backgroundColor: '#fff',
  },
  largeTitle: { fontSize: 34, fontWeight: '700', color: '#000', letterSpacing: 0.37, paddingTop: 8 },
  backBtn: { fontSize: 17, color: '#007AFF', paddingBottom: 4 },
});

const setup = StyleSheet.create({
  container: { padding: 20 },
  section: { marginBottom: 24 },
  sectionLabel: { fontSize: 13, fontWeight: '700', color: '#8e8e93', marginBottom: 10, textTransform: 'uppercase', letterSpacing: 0.5 },
  modeBtn: { flexDirection: 'row', alignItems: 'center', padding: 14, borderRadius: 12, backgroundColor: '#f2f2f7', marginBottom: 8 },
  modeBtnActive: { backgroundColor: '#f2f2f7', borderWidth: 2, borderColor: DARK },
  modeLabel: { fontSize: 15, fontWeight: '600', color: '#6d6d72' },
  modeLabelActive: { color: DARK },
  modeDesc: { fontSize: 12, color: '#aeaeb2', marginTop: 2 },
  modeDescActive: { color: '#6d6d72' },
  sourceBtn: { paddingHorizontal: 18, paddingVertical: 10, borderRadius: 20, backgroundColor: '#e9e9eb', flex: 1, alignItems: 'center' },
  sourceBtnActive: { backgroundColor: DARK },
  sourceBtnText: { fontSize: 14, fontWeight: '500', color: '#6d6d72' },
  sourceBtnTextActive: { color: '#fff' },
  availableText: { fontSize: 12, color: '#8e8e93', marginTop: 8 },
  countBtn: { paddingHorizontal: 18, paddingVertical: 10, borderRadius: 20, backgroundColor: '#e9e9eb' },
  countBtnActive: { backgroundColor: DARK },
  countBtnText: { fontSize: 14, color: '#6d6d72', fontWeight: '500' },
  countBtnTextActive: { color: '#fff' },
  startBtn: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', backgroundColor: DARK, borderRadius: 14, paddingVertical: 16, gap: 8, marginTop: 8 },
  startBtnDisabled: { backgroundColor: '#aeaeb2' },
  startBtnText: { color: '#fff', fontSize: 17, fontWeight: '700' },
});

const quiz = StyleSheet.create({
  container: { flex: 1, paddingHorizontal: 20 },
  headerRow: { flexDirection: 'row', justifyContent: 'space-between', paddingBottom: 8 },
  progress: { fontSize: 14, color: '#8e8e93' },
  score: { fontSize: 14, color: '#8e8e93' },
  progressBar: { height: 4, backgroundColor: '#e9e9eb', borderRadius: 2, marginBottom: 24 },
  progressFill: { height: 4, backgroundColor: DARK, borderRadius: 2 },
  questionBox: { backgroundColor: '#f2f2f7', borderRadius: 16, padding: 24, alignItems: 'center', marginBottom: 24, minHeight: 100, justifyContent: 'center' },
  questionText: { fontSize: 26, fontWeight: '700', color: DARK, textAlign: 'center', lineHeight: 36 },
  hintText: { fontSize: 14, color: '#8e8e93', marginTop: 8 },
  choices: { gap: 10 },
  choiceBtn: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', borderRadius: 12, paddingHorizontal: 18, paddingVertical: 16 },
  choiceText: { fontSize: 16, fontWeight: '500', flex: 1 },
  nextBtn: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', backgroundColor: DARK, borderRadius: 14, paddingVertical: 16, gap: 8, marginTop: 24 },
  nextBtnText: { color: '#fff', fontSize: 16, fontWeight: '700' },
});

const result = StyleSheet.create({
  container: { flex: 1, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 32, gap: 12 },
  emoji: { fontSize: 64 },
  scoreText: { fontSize: 36, fontWeight: '800', color: DARK },
  pctText: { fontSize: 48, fontWeight: '900', color: TEAL },
  comment: { fontSize: 16, color: '#6d6d72', marginBottom: 16 },
  btn: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', backgroundColor: DARK, borderRadius: 14, paddingVertical: 14, paddingHorizontal: 32, gap: 8, width: '100%' },
  btnSecondary: { backgroundColor: '#e9e9eb', marginTop: -4 },
  btnText: { color: '#fff', fontSize: 16, fontWeight: '700' },
});
