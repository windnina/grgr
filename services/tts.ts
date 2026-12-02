import { Audio } from 'expo-av';

let currentSound: Audio.Sound | null = null;

export async function speakJapanese(text: string, apiKey: string): Promise<void> {
  if (!apiKey || !text) return;

  // 이전 재생 중지
  if (currentSound) {
    await currentSound.unloadAsync();
    currentSound = null;
  }

  try {
    const res = await fetch(
      `https://texttospeech.googleapis.com/v1/text:synthesize?key=${apiKey}`,
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          input: { text },
          voice: { languageCode: 'ja-JP', name: 'ja-JP-Neural2-B' },
          audioConfig: { audioEncoding: 'MP3', speakingRate: 0.9 },
        }),
      },
    );

    if (!res.ok) throw new Error(`TTS API error: ${res.status}`);
    const { audioContent } = await res.json();

    // base64 MP3를 Expo AV로 재생
    await Audio.setAudioModeAsync({ playsInSilentModeIOS: true });
    const { sound } = await Audio.Sound.createAsync(
      { uri: `data:audio/mp3;base64,${audioContent}` },
      { shouldPlay: true },
    );
    currentSound = sound;

    sound.setOnPlaybackStatusUpdate((status) => {
      if (status.isLoaded && status.didJustFinish) {
        sound.unloadAsync();
        if (currentSound === sound) currentSound = null;
      }
    });
  } catch (e) {
    console.error('TTS error:', e);
    throw e;
  }
}

export async function stopSpeaking(): Promise<void> {
  if (currentSound) {
    await currentSound.stopAsync();
    await currentSound.unloadAsync();
    currentSound = null;
  }
}
