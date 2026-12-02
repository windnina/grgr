# 日本語単語帳 — React Native (Expo)

일본어 단어장 앱 — Expo 기반, iOS & Android

## 시작하기

### 1. 의존성 설치
```bash
npm install
```

### 2. 앱 실행
```bash
npx expo start
```
- 폰에 **Expo Go** 앱 설치 후 QR 코드 스캔
- 또는 `npx expo start --ios` / `--android` (시뮬레이터)

## 설정

앱 실행 후 **설정 탭**에서 입력:

| 항목 | 설명 |
|------|------|
| 단어장 이름 | GitHub에 저장될 파일명 접두사 (`myvocab_words.json`) |
| GitHub 토큰 | Personal Access Token (repo 권한 필요) |
| Owner | GitHub 사용자명 |
| 저장소 | 데이터를 저장할 레포지토리명 |
| Google TTS API 키 | 음성 재생용 (선택사항) |

## 주요 기능

- **단어 탭**: 단어 추가/편집/삭제, TTS 발음, 암기 체크 (⭐)
- **문장 탭**: 문장 추가/편집, 후리가나 입력, 형광펜 강조
- **퀴즈 알림**: 매일 설정한 시간에 단어 테스트 푸시 알림
- **GitHub 동기화**: 웹 버전과 데이터 공유 가능

## 앱 배포 (선택사항)

```bash
# EAS Build로 TestFlight/Google Play 배포
npm install -g eas-cli
eas build --platform ios
eas build --platform android
```

## 기술 스택

- Expo SDK 51
- Expo Router (파일 기반 라우팅)
- expo-av (TTS 오디오)
- expo-notifications (푸시 알림)
- GitHub REST API (데이터 저장)
