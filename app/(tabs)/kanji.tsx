import React, { useState, useRef, useCallback } from 'react';
import {
  View, FlatList, TouchableOpacity, StyleSheet, Text,
  RefreshControl, TextInput, ScrollView, Animated,
} from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { Ionicons } from '@expo/vector-icons';
import { useVocab } from '../../store/VocabContext';
import { Word } from '../../types';

const PAGE_SIZE = 50;
const DARK = '#111';
const HEADER_H = 100;
const TAB_H = 49;

interface KanjiEntry {
  kanji: string;
  readings: string[];
  meanings: string[];
  kmMeanings: string[];
  words: Word[];
}

function extractKanji(str: string): string[] {
  return Array.from(str).filter(ch => {
    const cp = ch.codePointAt(0) ?? 0;
    return (cp >= 0x4e00 && cp <= 0x9fff) || (cp >= 0x3400 && cp <= 0x4dbf);
  });
}

function buildKanjiMap(words: Word[]): KanjiEntry[] {
  const map = new Map<string, KanjiEntry>();
  for (const word of words) {
    for (const kanji of extractKanji(word.w)) {
      if (!map.has(kanji)) {
        map.set(kanji, { kanji, readings: [], meanings: [], kmMeanings: [], words: [] });
      }
      const e = map.get(kanji)!;
      if (!e.words.some(w => w.id === word.id)) {
        e.words.push(word);
        if (word.r && !e.readings.includes(word.r)) e.readings.push(word.r);
        if (word.m && !e.meanings.includes(word.m)) e.meanings.push(word.m);
        if (word.km) {
          word.km.split(/[,，、]+/).map(s => s.trim()).filter(Boolean).forEach(km => {
            if (!e.kmMeanings.includes(km)) e.kmMeanings.push(km);
          });
        }
      }
    }
  }
  return Array.from(map.values()).sort((a, b) => a.kanji.localeCompare(b.kanji));
}

export default function KanjiScreen() {
  const { state, loadData } = useVocab();
  const { words: rawWords, isLoading } = state;
  const words: Word[] = Array.isArray(rawWords) ? rawWords : [];
  const insets = useSafeAreaInsets();

  const [search, setSearch] = useState('');
  const [searchOpen, setSearchOpen] = useState(false);
  const [page, setPage] = useState(1);
  const [expanded, setExpanded] = useState<string | null>(null);

  const headerY = useRef(new Animated.Value(0)).current;
  const footerY = useRef(new Animated.Value(0)).current;
  const prevScrollY = useRef(0);
  const headerShown = useRef(true);

  const onScroll = useCallback((e: any) => {
    const y = e.nativeEvent.contentOffset.y;
    const dy = y - prevScrollY.current;
    prevScrollY.current = y;
    if (dy > 10 && y > 20 && headerShown.current) {
      headerShown.current = false;
      Animated.parallel([
        Animated.timing(headerY, { toValue: -(HEADER_H + insets.top), duration: 240, useNativeDriver: true }),
        Animated.timing(footerY, { toValue: 100, duration: 240, useNativeDriver: true }),
      ]).start();
    } else if (dy < -8 && !headerShown.current) {
      headerShown.current = true;
      Animated.parallel([
        Animated.timing(headerY, { toValue: 0, duration: 240, useNativeDriver: true }),
        Animated.timing(footerY, { toValue: 0, duration: 240, useNativeDriver: true }),
      ]).start();
    }
  }, [insets.top]);

  const allKanji = buildKanjiMap(words);
  const filtered = allKanji.filter(e => {
    if (!search.trim()) return true;
    const q = search.toLowerCase();
    return e.kanji.includes(q) || e.meanings.some(m => m.includes(q)) || e.kmMeanings.some(km => km.includes(q));
  });
  const totalPages = Math.max(1, Math.ceil(filtered.length / PAGE_SIZE));
  const paged = filtered.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE);

  React.useEffect(() => { setPage(1); }, [search]);

  const contentTop = HEADER_H + insets.top + (searchOpen ? 48 : 0);
  const bottomPad = TAB_H + insets.bottom + (totalPages > 1 ? 56 : 0);

  const renderItem = ({ item: e }: { item: KanjiEntry }) => {
    const isOpen = expanded === e.kanji;
    return (
      <TouchableOpacity onPress={() => setExpanded(isOpen ? null : e.kanji)} activeOpacity={0.7}>
        <View style={styles.item}>
          <View style={styles.kanjiBox}>
            <Text style={styles.kanjiChar}>{e.kanji}</Text>
          </View>
          <View style={styles.itemBody}>
            {e.kmMeanings.length > 0 && (
              <Text style={styles.kmLine}>{e.kmMeanings.slice(0, 3).join(' · ')}</Text>
            )}
            <Text style={styles.meaningLine} numberOfLines={isOpen ? undefined : 2}>
              {e.meanings.slice(0, 3).join(', ')}
            </Text>
          </View>
          <Text style={styles.wordCount}>{e.words.length}단어</Text>
          <Ionicons name={isOpen ? 'chevron-up' : 'chevron-down'} size={15} color="#c7c7cc" style={{ marginLeft: 4 }} />
        </View>
        {isOpen && (
          <View style={styles.expandedPanel}>
            <Text style={styles.expandedLabel}>포함 단어</Text>
            {e.words.map(w => (
              <View key={w.id} style={styles.wordRow}>
                <Text style={styles.wordKanji}>{w.w}</Text>
                <Text style={styles.wordReading}> {w.r}</Text>
                <Text style={styles.wordMeaning}>  {w.m}</Text>
              </View>
            ))}
          </View>
        )}
      </TouchableOpacity>
    );
  };

  return (
    <View style={styles.container}>
      <FlatList
        data={paged}
        keyExtractor={item => item.kanji}
        renderItem={renderItem}
        ItemSeparatorComponent={() => <View style={styles.divider} />}
        refreshControl={<RefreshControl refreshing={isLoading} onRefresh={loadData} />}
        contentContainerStyle={{ paddingTop: contentTop + 8, paddingBottom: bottomPad }}
        scrollEventThrottle={16}
        onScroll={onScroll}
        ListEmptyComponent={
          <View style={styles.empty}>
            <Ionicons name="language-outline" size={44} color="#d1d1d6" />
            <Text style={styles.emptyText}>
              {words.length === 0 ? '단어 탭에서 단어를 먼저 불러오세요' : '한자가 포함된 단어가 없습니다'}
            </Text>
          </View>
        }
      />

      {/* Header */}
      <Animated.View style={[styles.header, { paddingTop: insets.top, transform: [{ translateY: headerY }] }]}>
        <View style={styles.titleRow}>
          <Text style={styles.largeTitle}>한자</Text>
          <TouchableOpacity style={styles.searchBtn} onPress={() => { setSearchOpen(v => !v); if (searchOpen) setSearch(''); }} hitSlop={8}>
            <Ionicons name="search" size={20} color={DARK} />
          </TouchableOpacity>
        </View>
        <Text style={styles.count}>총 {filtered.length}개 (단어 {words.length}개에서 추출)</Text>
      </Animated.View>

      {searchOpen && (
        <Animated.View style={[styles.searchBar, { top: HEADER_H + insets.top, transform: [{ translateY: headerY }] }]}>
          <Ionicons name="search-outline" size={16} color="#8e8e93" />
          <TextInput
            style={styles.searchInput}
            value={search}
            onChangeText={setSearch}
            placeholder="한자/뜻 검색..."
            placeholderTextColor="#c7c7cc"
            autoFocus
            clearButtonMode="while-editing"
          />
        </Animated.View>
      )}

      {totalPages > 1 && (
        <Animated.View style={[styles.pagination, { bottom: TAB_H + insets.bottom, transform: [{ translateY: footerY }] }]}>
          <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={styles.pageRow}>
            {Array.from({ length: totalPages }, (_, i) => i + 1).map(p => (
              <TouchableOpacity key={p} style={[styles.pageBtn, p === page && styles.pageBtnActive]} onPress={() => setPage(p)}>
                <Text style={[styles.pageBtnText, p === page && styles.pageBtnTextActive]}>{p}</Text>
              </TouchableOpacity>
            ))}
          </ScrollView>
        </Animated.View>
      )}
    </View>
  );
}

const styles = StyleSheet.create({
  container: { flex: 1, backgroundColor: '#fff' },
  header: {
    position: 'absolute', top: 0, left: 0, right: 0, zIndex: 10,
    backgroundColor: '#fff', paddingHorizontal: 16, paddingBottom: 10,
    borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: '#e5e5ea',
  },
  titleRow: { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', paddingTop: 8, paddingBottom: 6 },
  largeTitle: { fontSize: 34, fontWeight: '700', color: '#000', letterSpacing: 0.37 },
  searchBtn: { padding: 4 },
  count: { fontSize: 12, color: '#8e8e93', paddingBottom: 2 },
  searchBar: {
    position: 'absolute', left: 0, right: 0, zIndex: 9,
    flexDirection: 'row', alignItems: 'center', gap: 8,
    paddingHorizontal: 16, paddingVertical: 10,
    backgroundColor: '#fff', borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: '#e5e5ea',
  },
  searchInput: { flex: 1, fontSize: 15, color: '#111', padding: 0 },
  item: { flexDirection: 'row', alignItems: 'center', paddingHorizontal: 16, paddingVertical: 12 },
  kanjiBox: { width: 52, height: 52, borderRadius: 10, backgroundColor: '#f2f2f7', alignItems: 'center', justifyContent: 'center', marginRight: 14 },
  kanjiChar: { fontSize: 28, fontWeight: '700', color: DARK },
  itemBody: { flex: 1 },
  kmLine: { fontSize: 13, color: '#3b82f6', fontWeight: '600', marginBottom: 2 },
  meaningLine: { fontSize: 13, color: '#3c3c43', lineHeight: 18 },
  wordCount: { fontSize: 11, color: '#aeaeb2', marginLeft: 8 },
  expandedPanel: { backgroundColor: '#f9f9fb', paddingHorizontal: 16, paddingBottom: 12, paddingTop: 4, borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: '#e5e5ea' },
  expandedLabel: { fontSize: 11, color: '#8e8e93', marginBottom: 8, fontWeight: '600', textTransform: 'uppercase' },
  wordRow: { flexDirection: 'row', alignItems: 'baseline', marginBottom: 6, flexWrap: 'wrap' },
  wordKanji: { fontSize: 16, fontWeight: '700', color: DARK },
  wordReading: { fontSize: 12, color: '#8e8e93' },
  wordMeaning: { fontSize: 13, color: '#3c3c43' },
  divider: { height: StyleSheet.hairlineWidth, backgroundColor: '#e5e5ea', marginLeft: 16 },
  empty: { alignItems: 'center', marginTop: 80, gap: 10 },
  emptyText: { fontSize: 15, color: '#8e8e93', textAlign: 'center', paddingHorizontal: 24 },
  pagination: { position: 'absolute', left: 0, right: 0, backgroundColor: '#fff', borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: '#e5e5ea', paddingVertical: 10 },
  pageRow: { paddingHorizontal: 10, gap: 6 },
  pageBtn: { width: 34, height: 34, borderRadius: 17, backgroundColor: '#e9e9eb', alignItems: 'center', justifyContent: 'center' },
  pageBtnActive: { backgroundColor: DARK },
  pageBtnText: { fontSize: 13, color: '#8e8e93', fontWeight: '500' },
  pageBtnTextActive: { color: '#fff' },
});
