import * as Notifications from 'expo-notifications';
import * as Device from 'expo-device';
import { Platform } from 'react-native';
import { Word } from '../types';

// 알림 핸들러 설정 (앱이 포그라운드일 때도 표시)
Notifications.setNotificationHandler({
  handleNotification: async () => ({
    shouldShowAlert: true,
    shouldPlaySound: true,
    shouldSetBadge: false,
  }),
});

export async function requestNotificationPermission(): Promise<boolean> {
  if (!Device.isDevice) {
    console.log('Notifications only work on physical devices');
    return false;
  }

  const { status: existingStatus } = await Notifications.getPermissionsAsync();
  let finalStatus = existingStatus;

  if (existingStatus !== 'granted') {
    const { status } = await Notifications.requestPermissionsAsync();
    finalStatus = status;
  }

  if (finalStatus !== 'granted') return false;

  if (Platform.OS === 'android') {
    await Notifications.setNotificationChannelAsync('vocab-quiz', {
      name: '단어 테스트',
      importance: Notifications.AndroidImportance.HIGH,
      vibrationPattern: [0, 250, 250, 250],
    });
  }

  return true;
}

export async function scheduleQuizNotifications(
  times: string[],       // ['09:00', '21:00']
  words: Word[],
  mode: 'jp2kr' | 'kr2jp' | 'both',
): Promise<void> {
  // 기존 예약 취소
  await Notifications.cancelAllScheduledNotificationsAsync();

  if (!words.length) return;

  for (const timeStr of times) {
    const [hour, minute] = timeStr.split(':').map(Number);

    // 랜덤 단어 선택 (외우지 못한 단어 우선)
    const unmemorized = words.filter(w => !w.mem);
    const pool = unmemorized.length > 0 ? unmemorized : words;
    const word = pool[Math.floor(Math.random() * pool.length)];

    // 퀴즈 방향 결정
    const actualMode =
      mode === 'both'
        ? Math.random() > 0.5 ? 'jp2kr' : 'kr2jp'
        : mode;

    const title = actualMode === 'jp2kr'
      ? `🇯🇵 ${word.w}${word.r ? ` (${word.r})` : ''}`
      : `🇰🇷 ${word.m}`;
    const body = actualMode === 'jp2kr'
      ? '이 단어의 뜻은 무엇일까요? 탭해서 확인하세요.'
      : '이 뜻에 해당하는 일본어는? 탭해서 확인하세요.';

    await Notifications.scheduleNotificationAsync({
      content: {
        title,
        body,
        data: {
          wordId: word.id,
          mode: actualMode,
          word: word.w,
          reading: word.r,
          meaning: word.m,
        },
        categoryIdentifier: 'vocab-quiz',
      },
      trigger: {
        hour,
        minute,
        repeats: true,
      },
    });
  }
}

export async function cancelAllQuizNotifications(): Promise<void> {
  await Notifications.cancelAllScheduledNotificationsAsync();
}

// 테스트 알림 (즉시 발송)
export async function sendTestNotification(word: Word): Promise<void> {
  await Notifications.scheduleNotificationAsync({
    content: {
      title: `🇯🇵 ${word.w}${word.r ? ` (${word.r})` : ''}`,
      body: '이 단어의 뜻은 무엇일까요? 탭해서 확인하세요.',
      data: {
        wordId: word.id,
        mode: 'jp2kr',
        word: word.w,
        reading: word.r,
        meaning: word.m,
      },
    },
    trigger: { seconds: 3 },
  });
}
