import { Stack } from 'expo-router';
import { useEffect, useRef } from 'react';
import * as Notifications from 'expo-notifications';
import { useRouter } from 'expo-router';
import { VocabProvider } from '../store/VocabContext';

export default function RootLayout() {
  const router = useRouter();
  const notifListener = useRef<Notifications.Subscription>();
  const responseListener = useRef<Notifications.Subscription>();

  useEffect(() => {
    // 알림 탭 → 퀴즈 화면으로 이동
    responseListener.current = Notifications.addNotificationResponseReceivedListener(response => {
      const data = response.notification.request.content.data;
      if (data?.wordId) {
        router.push({
          pathname: '/quiz',
          params: {
            wordId: data.wordId as string,
            mode: data.mode as string,
            word: data.word as string,
            reading: data.reading as string,
            meaning: data.meaning as string,
          },
        });
      }
    });

    return () => {
      if (responseListener.current) {
        Notifications.removeNotificationSubscription(responseListener.current);
      }
    };
  }, []);

  return (
    <VocabProvider>
      <Stack screenOptions={{ headerShown: false }}>
        <Stack.Screen name="(tabs)" options={{ headerShown: false }} />
        <Stack.Screen
          name="quiz"
          options={{
            headerShown: true,
            title: '단어 퀴즈',
            presentation: 'modal',
            headerStyle: { backgroundColor: '#fff' },
            headerTintColor: '#4a90e2',
          }}
        />
      </Stack>
    </VocabProvider>
  );
}
