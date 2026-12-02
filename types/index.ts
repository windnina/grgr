export interface Word {
  id: string;
  w: string;      // 단어 (일본어)
  r: string;      // 읽기 (후리가나)
  m: string;      // 뜻 (한국어)
  km?: string;    // 한자 뜻 (막을방, 거느릴어)
  pos?: string;   // 품사
  notes?: string; // 메모
  mem?: boolean;  // 외웠음 체크
}

export interface RubySegment {
  t: string;   // 텍스트
  f?: string;  // 후리가나
}

export interface Sentence {
  id: string;
  s: string;           // 문장 (일본어)
  t: string;           // 번역 (한국어)
  ruby?: RubySegment[];
  hl?: number[];       // 형광펜 position indices
  mem?: boolean;       // 중요 체크
}

export interface Settings {
  vocabName: string;
  githubToken: string;
  githubOwner: string;
  githubRepo: string;
  githubBranch: string;
  ttsApiKey: string;
  notificationsEnabled: boolean;
  notificationTimes: string[];  // HH:MM 형식
  quizMode: 'jp2kr' | 'kr2jp' | 'both';  // 퀴즈 방향
}

export type SaveStatus = 'idle' | 'saving' | 'saved' | 'error';
