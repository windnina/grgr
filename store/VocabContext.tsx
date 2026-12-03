import React, { createContext, useContext, useReducer, useEffect, useCallback } from 'react';
import AsyncStorage from '@react-native-async-storage/async-storage';
import { AppState } from 'react-native';
import { Word, Sentence, Settings, SaveStatus } from '../types';
import { githubLoad, githubSave } from '../services/github';

// ─── Web ↔ Mobile 형식 변환 ────────────────────────────────────────────────────
// 웹 앱 vocab.json: { vocab: [{k,h,r,km,imp}], memorized:[], savedAt:'' }
// 웹 앱 sentences.json: { sentences: [{s, r(=한국어번역), ruby}] }
// 모바일:  Word[] = [{id,w,r(=히라가나),m,mem}],  Sentence[] = [{id,s,t,ruby}]

function normalizeWords(raw: any): Word[] {
  if (!raw) return [];
  if (Array.isArray(raw)) return raw; // 이미 모바일 형식
  if (Array.isArray(raw.vocab)) {
    // memorized 배열(iOS/웹 모두 저장)을 source of truth로 사용
    const memorizedSet = new Set<string>(
      Array.isArray(raw.memorized) ? raw.memorized : []
    );
    return raw.vocab.map((item: any, idx: number) => {
      const japanese = item.k ?? item.w ?? '';
      return {
        id: item.id || String(idx),
        w: japanese,                        // 한자
        r: item.h ?? '',                    // 히라가나 읽기 (웹: h)
        m: item.r ?? item.m ?? '',          // 한국어 뜻 (웹: r이 뜻)
        km: item.km,                        // 한자 뜻 (막을방, 거느릴어)
        // mem: memorized 배열 우선, 없으면 per-word 필드 (mem → imp 순)
        mem: memorizedSet.size > 0
          ? memorizedSet.has(japanese)
          : (item.mem ?? item.imp ?? false),
        pos: item.pos,
        notes: item.notes,
      };
    });
  }
  return [];
}

function normalizeSentences(raw: any): Sentence[] {
  if (!raw) return [];
  if (Array.isArray(raw)) return raw; // 이미 모바일 형식
  if (Array.isArray(raw.sentences)) {
    return raw.sentences.map((item: any, idx: number) => ({
      id: item.id || String(idx),
      s: item.s ?? '',
      t: item.t ?? item.r ?? '',  // 웹: r이 한국어번역, 모바일: t
      ruby: item.ruby,
      hl: item.hl,
    }));
  }
  return [];
}

// 모바일 → 웹 형식 (저장 시 웹 앱과 호환 유지)
function wordsToWebFormat(words: Word[]): object {
  return {
    vocab: words.map(w => ({
      id: w.id,
      k: w.w,
      h: w.r,
      r: w.m,
      ...(w.km ? { km: w.km } : {}),
      mem: w.mem ?? false,
    })),
    memorized: words.filter(w => w.mem).map(w => w.w),
    savedAt: new Date().toISOString(),
  };
}

function sentencesToWebFormat(sentences: Sentence[]): object {
  return {
    sentences: sentences.map(s => ({
      id: s.id,
      s: s.s,
      r: s.t,  // 모바일 t → 웹 r
      ruby: s.ruby,
    })),
  };
}

// ─── State ───────────────────────────────────────────────────────────────────

interface AppState {
  settings: Settings;
  words: Word[];
  sentences: Sentence[];
  isLoading: boolean;
  saveStatus: SaveStatus;
  initialized: boolean;
}

const defaultSettings: Settings = {
  vocabName: 'vocab',
  githubToken: '',
  githubOwner: '',
  githubRepo: '',
  githubBranch: 'master',
  ttsApiKey: '',
  notificationsEnabled: false,
  notificationTimes: ['09:00', '21:00'],
  quizMode: 'both',
};

const initialState: AppState = {
  settings: defaultSettings,
  words: [],
  sentences: [],
  isLoading: false,
  saveStatus: 'idle',
  initialized: false,
};

// ─── Actions ─────────────────────────────────────────────────────────────────

type Action =
  | { type: 'SET_SETTINGS'; payload: Partial<Settings> }
  | { type: 'SET_WORDS'; payload: Word[] }
  | { type: 'SET_SENTENCES'; payload: Sentence[] }
  | { type: 'ADD_WORD'; payload: Word }
  | { type: 'UPDATE_WORD'; payload: Word }
  | { type: 'DELETE_WORD'; payload: string }
  | { type: 'TOGGLE_MEM'; payload: string }
  | { type: 'ADD_SENTENCE'; payload: Sentence }
  | { type: 'UPDATE_SENTENCE'; payload: Sentence }
  | { type: 'DELETE_SENTENCE'; payload: string }
  | { type: 'SET_LOADING'; payload: boolean }
  | { type: 'SET_SAVE_STATUS'; payload: SaveStatus }
  | { type: 'SET_INITIALIZED' };

function reducer(state: AppState, action: Action): AppState {
  switch (action.type) {
    case 'SET_SETTINGS':
      return { ...state, settings: { ...state.settings, ...action.payload } };
    case 'SET_WORDS':
      return { ...state, words: action.payload };
    case 'SET_SENTENCES':
      return { ...state, sentences: action.payload };
    case 'ADD_WORD':
      return { ...state, words: [action.payload, ...state.words] };
    case 'UPDATE_WORD':
      return { ...state, words: state.words.map(w => w.id === action.payload.id ? action.payload : w) };
    case 'DELETE_WORD':
      return { ...state, words: state.words.filter(w => w.id !== action.payload) };
    case 'TOGGLE_MEM':
      return { ...state, words: state.words.map(w => w.id === action.payload ? { ...w, mem: !w.mem } : w) };
    case 'ADD_SENTENCE':
      return { ...state, sentences: [action.payload, ...state.sentences] };
    case 'UPDATE_SENTENCE':
      return { ...state, sentences: state.sentences.map(s => s.id === action.payload.id ? action.payload : s) };
    case 'DELETE_SENTENCE':
      return { ...state, sentences: state.sentences.filter(s => s.id !== action.payload) };
    case 'SET_LOADING':
      return { ...state, isLoading: action.payload };
    case 'SET_SAVE_STATUS':
      return { ...state, saveStatus: action.payload };
    case 'SET_INITIALIZED':
      return { ...state, initialized: true };
    default:
      return state;
  }
}

// ─── Context ─────────────────────────────────────────────────────────────────

interface VocabContextType {
  state: AppState;
  dispatch: React.Dispatch<Action>;
  saveWords: (words?: Word[]) => Promise<void>;
  saveSentences: (sentences?: Sentence[]) => Promise<void>;
  loadData: () => Promise<void>;
  updateSettings: (settings: Partial<Settings>) => Promise<void>;
}

const VocabContext = createContext<VocabContextType | null>(null);

export function VocabProvider({ children }: { children: React.ReactNode }) {
  const [state, dispatch] = useReducer(reducer, initialState);

  // 설정 불러오기
  useEffect(() => {
    (async () => {
      try {
        const stored = await AsyncStorage.getItem('settings');
        if (stored) {
          const parsed = JSON.parse(stored);
          dispatch({ type: 'SET_SETTINGS', payload: parsed });
        }
        dispatch({ type: 'SET_INITIALIZED' });
      } catch (e) {
        dispatch({ type: 'SET_INITIALIZED' });
      }
    })();
  }, []);

  const updateSettings = useCallback(async (newSettings: Partial<Settings>) => {
    dispatch({ type: 'SET_SETTINGS', payload: newSettings });
    const merged = { ...state.settings, ...newSettings };
    await AsyncStorage.setItem('settings', JSON.stringify(merged));
  }, [state.settings]);

  const loadData = useCallback(async () => {
    const { githubToken, githubOwner, githubRepo, githubBranch, vocabName } = state.settings;
    if (!githubToken || !githubOwner || !githubRepo) return;

    dispatch({ type: 'SET_LOADING', payload: true });
    try {
      const [rawWords, rawSentences] = await Promise.all([
        githubLoad<any>(githubToken, githubOwner, githubRepo, githubBranch, `${vocabName}.json`),
        githubLoad<any>(githubToken, githubOwner, githubRepo, githubBranch, vocabName === 'vocab' ? 'sentences.json' : `${vocabName}_sentences.json`),
      ]);
      const words = normalizeWords(rawWords);
      const sentences = normalizeSentences(rawSentences);
      console.log('[loadData] words loaded:', words.length, '개, 첫번째:', JSON.stringify(words[0])?.slice(0, 100));
      console.log('[loadData] sentences loaded:', sentences.length, '개');
      dispatch({ type: 'SET_WORDS', payload: words });
      dispatch({ type: 'SET_SENTENCES', payload: sentences });
    } catch (e) {
      console.error('Load failed:', e);
    } finally {
      dispatch({ type: 'SET_LOADING', payload: false });
    }
  }, [state.settings]);

  // 설정 로드 완료 후 자동으로 단어/문장 불러오기
  useEffect(() => {
    if (state.initialized && state.settings.githubToken && state.settings.githubOwner && state.settings.githubRepo) {
      loadData();
    }
  }, [state.initialized]); // initialized가 true로 바뀔 때 1회만 실행

  // 앱 포그라운드 복귀 / 탭 활성화 시 자동 갱신
  useEffect(() => {
    if (!state.initialized) return;

    // React Native: 백그라운드 → 포그라운드 복귀
    const subscription = AppState.addEventListener('change', (nextState) => {
      if (nextState === 'active') {
        loadData();
      }
    });

    // 웹 브라우저: 다른 탭에서 돌아올 때
    const handleVisibility = () => {
      if (typeof document !== 'undefined' && document.visibilityState === 'visible') {
        loadData();
      }
    };
    if (typeof document !== 'undefined') {
      document.addEventListener('visibilitychange', handleVisibility);
    }

    // 60초마다 폴링 (두 기기가 동시에 열려 있을 때)
    const interval = setInterval(loadData, 60000);

    return () => {
      subscription.remove();
      if (typeof document !== 'undefined') {
        document.removeEventListener('visibilitychange', handleVisibility);
      }
      clearInterval(interval);
    };
  }, [state.initialized, loadData]);

  const saveWords = useCallback(async (words?: Word[]) => {
    const data = words ?? state.words;
    const { githubToken, githubOwner, githubRepo, githubBranch, vocabName } = state.settings;
    if (!githubToken || !githubOwner || !githubRepo) return;

    dispatch({ type: 'SET_SAVE_STATUS', payload: 'saving' });
    try {
      await githubSave(githubToken, githubOwner, githubRepo, githubBranch, `${vocabName}.json`, wordsToWebFormat(data));
      dispatch({ type: 'SET_SAVE_STATUS', payload: 'saved' });
      setTimeout(() => dispatch({ type: 'SET_SAVE_STATUS', payload: 'idle' }), 2000);
    } catch (e) {
      dispatch({ type: 'SET_SAVE_STATUS', payload: 'error' });
      setTimeout(() => dispatch({ type: 'SET_SAVE_STATUS', payload: 'idle' }), 3000);
    }
  }, [state.words, state.settings]);

  const saveSentences = useCallback(async (sentences?: Sentence[]) => {
    const data = sentences ?? state.sentences;
    const { githubToken, githubOwner, githubRepo, githubBranch, vocabName } = state.settings;
    if (!githubToken || !githubOwner || !githubRepo) return;

    dispatch({ type: 'SET_SAVE_STATUS', payload: 'saving' });
    try {
      await githubSave(githubToken, githubOwner, githubRepo, githubBranch, vocabName === 'vocab' ? 'sentences.json' : `${vocabName}_sentences.json`, sentencesToWebFormat(data));
      dispatch({ type: 'SET_SAVE_STATUS', payload: 'saved' });
      setTimeout(() => dispatch({ type: 'SET_SAVE_STATUS', payload: 'idle' }), 2000);
    } catch (e) {
      dispatch({ type: 'SET_SAVE_STATUS', payload: 'error' });
      setTimeout(() => dispatch({ type: 'SET_SAVE_STATUS', payload: 'idle' }), 3000);
    }
  }, [state.sentences, state.settings]);

  return (
    <VocabContext.Provider value={{ state, dispatch, saveWords, saveSentences, loadData, updateSettings }}>
      {children}
    </VocabContext.Provider>
  );
}

export function useVocab() {
  const ctx = useContext(VocabContext);
  if (!ctx) throw new Error('useVocab must be used within VocabProvider');
  return ctx;
}
