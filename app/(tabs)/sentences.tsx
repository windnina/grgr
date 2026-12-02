import React, { useState, useRef, useCallback } from 'react';
import {
  View, FlatList, TouchableOpacity, StyleSheet, Text,
  Alert, ActivityIndicator, RefreshControl, TextInput,
  ScrollView, Animated,
} from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { Ionicons } from '@expo/vector-icons';
import { useVocab } from '../../store/VocabContext';
import { Sentence } from '../../types';
import RubyText from '../../components/RubyText';
import AddSentenceModal from '../../components/AddSentenceModal';

const PAGE_SIZE = 30;
const DARK = '#111';
const HEADER_H = 120;
const TAB_H = 49;

export default function SentencesScreen() {
  const { state, dispatch, saveSentences, loadData } = useVocab();
  const { sentences: rawSentences, isLoading, saveStatus, settings } = state;
  const sentences: Sentence[] = Array.isArray(rawSentences) ? rawSentences : [];
  const insets = useSafeAreaInsets();

  const [filter, setFilter] = useState<'all' | 'mem'>('all');
  const [searchOpen, setSearchOpen] = useState(false);
  const [search, setSearch] = useState('');
  const [page, setPage] = useState(1);
  const [addVisible, setAddVisible] = useState(false);
  const [editSentence, setEditSentence] = useState<Sentence | null>(null);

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

  const memCount = sentences.filter(s => s.mem).length;
  const memPct = sentences.length ? Math.round((memCount / sentences.length) * 100) : 0;

  const filtered = sentences.filter(s => {
    if (filter === 'mem' && !s.mem) return false;
    if (search.trim()) {
      const q = search.toLowerCase();
      return s.s.includes(q) || s.t.includes(q);
    }
    return true;
  });
  const totalPages = Math.max(1, Math.ceil(filtered.length / PAGE_SIZE));
  const paged = filtered.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE);

  React.useEffect(() => { setPage(1); }, [filter, search]);

  const handleToggleMem = async (sent: Sentence) => {
    const updated = { ...sent, mem: !sent.mem };
    dispatch({ type: 'UPDATE_SENTENCE', payload: updated });
    await saveSentences(sentences.map(s => s.id === updated.id ? updated : s));
  };

  const handleDelete = (sent: Sentence) => {
    Alert.alert('삭제', '이 문장을 삭제할까요?', [
      { text: '취소', style: 'cancel' },
      { text: '삭제', style: 'destructive', onPress: async () => {
        dispatch({ type: 'DELETE_SENTENCE', payload: sent.id });
        await saveSentences(sentences.filter(s => s.id !== sent.id));
      }},
    ]);
  };

  const handleMore = (sent: Sentence) => {
    Alert.alert('문장', sent.s.slice(0, 40), [
      { text: '취소', style: 'cancel' },
      { text: '수정', onPress: () => { setEditSentence(sent); setAddVisible(true); } },
      { text: '삭제', style: 'destructive', onPress: () => handleDelete(sent) },
    ]);
  };

  const handleSaveSentence = async (sentence: Sentence) => {
    if (editSentence) {
      dispatch({ type: 'UPDATE_SENTENCE', payload: sentence });
      await saveSentences(sentences.map(s => s.id === sentence.id ? sentence : s));
    } else {
      dispatch({ type: 'ADD_SENTENCE', payload: sentence });
      await saveSentences([sentence, ...sentences]);
    }
    setEditSentence(null);
  };

  const saveStatusText = saveStatus === 'saving' ? '저장 중...'
    : saveStatus === 'saved' ? '✓ 저장됨'
    : saveStatus === 'error' ? '저장 실패' : '';

  const contentTop = HEADER_H + insets.top + (searchOpen ? 48 : 0);
  const bottomPad = TAB_H + insets.bottom + (totalPages > 1 ? 56 : 0);

  const renderItem = ({ item: s }: { item: Sentence }) => (
    <View style={styles.item}>
      <View style={styles.itemMain}>
        {s.ruby && s.ruby.length > 0 ? (
          <RubyText segments={s.ruby} highlights={s.hl} fontSize={18} />
        ) : (
          <Text style={styles.sentenceJP}>{s.s}</Text>
        )}
        <Text style={styles.sentenceKR}>{s.t}</Text>
      </View>
      <View style={styles.itemActions}>
        <TouchableOpacity onPress={() => handleMore(s)} hitSlop={8}>
          <Ionicons name="ellipsis-horizontal" size={18} color="#c7c7cc" />
        </TouchableOpacity>
        <TouchableOpacity onPress={() => handleToggleMem(s)} hitSlop={8} style={{ marginTop: 8 }}>
          <Ionicons name={s.mem ? 'star' : 'star-outline'} size={20} color={s.mem ? '#3b82f6' : '#c7c7cc'} />
        </TouchableOpacity>
      </View>
    </View>
  );

  return (
    <View style={styles.container}>
      <FlatList
        data={paged}
        keyExtractor={item => item.id}
        renderItem={renderItem}
        ItemSeparatorComponent={() => <View style={styles.divider} />}
        refreshControl={<RefreshControl refreshing={isLoading} onRefresh={loadData} />}
        contentContainerStyle={{ paddingTop: contentTop + 8, paddingBottom: bottomPad }}
        scrollEventThrottle={16}
        onScroll={onScroll}
        ListEmptyComponent={
          <View style={styles.empty}>
            <Ionicons name="chatbubbles-outline" size={44} color="#d1d1d6" />
            <Text style={styles.emptyText}>
              {settings.githubToken ? '문장을 추가해보세요' : '설정에서 GitHub 정보를 입력하세요'}
            </Text>
          </View>
        }
      />

      {/* Header */}
      <Animated.View style={[styles.header, { paddingTop: insets.top, transform: [{ translateY: headerY }] }]}>
        <View style={styles.titleRow}>
          <Text style={styles.largeTitle}>문장</Text>
          <View style={styles.titleRight}>
            {saveStatusText ? <Text style={styles.saveStatus}>{saveStatusText}</Text> : null}
            {isLoading ? <ActivityIndicator size="small" color={DARK} style={{ marginLeft: 4 }} /> : null}
            <TouchableOpacity style={styles.searchBtn} onPress={() => { setSearchOpen(v => !v); if (searchOpen) setSearch(''); }} hitSlop={8}>
              <Ionicons name="search" size={20} color={DARK} />
            </TouchableOpacity>
          </View>
        </View>
        <View style={styles.segContainer}>
          <TouchableOpacity style={[styles.seg, filter === 'all' && styles.segActive]} onPress={() => setFilter('all')} activeOpacity={0.7}>
            <Text style={[styles.segText, filter === 'all' && styles.segTextActive]}>전체</Text>
          </TouchableOpacity>
          <TouchableOpacity style={[styles.seg, filter === 'mem' && styles.segActive]} onPress={() => setFilter('mem')} activeOpacity={0.7}>
            <Text style={[styles.segText, filter === 'mem' && styles.segTextActive]}>★ 중요 {memPct}%</Text>
          </TouchableOpacity>
        </View>
        <Text style={styles.count}>총 {filtered.length}개</Text>
      </Animated.View>

      {searchOpen && (
        <Animated.View style={[styles.searchBar, { top: HEADER_H + insets.top, transform: [{ translateY: headerY }] }]}>
          <Ionicons name="search-outline" size={16} color="#8e8e93" />
          <TextInput style={styles.searchInput} value={search} onChangeText={setSearch} placeholder="문장 검색..." placeholderTextColor="#c7c7cc" autoFocus clearButtonMode="while-editing" />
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

      <TouchableOpacity
        style={[styles.fab, { bottom: TAB_H + insets.bottom + 16 }]}
        onPress={() => { setEditSentence(null); setAddVisible(true); }}
        activeOpacity={0.85}
      >
        <Ionicons name="add" size={28} color="#fff" />
      </TouchableOpacity>

      <AddSentenceModal
        visible={addVisible}
        onClose={() => { setAddVisible(false); setEditSentence(null); }}
        onSave={handleSaveSentence}
        editSentence={editSentence}
      />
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
  titleRight: { flexDirection: 'row', alignItems: 'center', gap: 8 },
  saveStatus: { fontSize: 12, color: '#8e8e93' },
  searchBtn: { padding: 4 },
  segContainer: { flexDirection: 'row', backgroundColor: '#e9e9eb', borderRadius: 10, padding: 2, marginBottom: 8 },
  seg: { flex: 1, alignItems: 'center', paddingVertical: 7, borderRadius: 8 },
  segActive: { backgroundColor: '#fff', shadowColor: '#000', shadowOpacity: 0.1, shadowRadius: 3, shadowOffset: { width: 0, height: 1 }, elevation: 2 },
  segText: { fontSize: 13, color: '#8e8e93', fontWeight: '500' },
  segTextActive: { color: '#000', fontWeight: '600' },
  count: { fontSize: 12, color: '#8e8e93', paddingBottom: 2 },
  searchBar: {
    position: 'absolute', left: 0, right: 0, zIndex: 9,
    flexDirection: 'row', alignItems: 'center', gap: 8,
    paddingHorizontal: 16, paddingVertical: 10,
    backgroundColor: '#fff', borderBottomWidth: StyleSheet.hairlineWidth, borderBottomColor: '#e5e5ea',
  },
  searchInput: { flex: 1, fontSize: 15, color: '#111', padding: 0 },
  item: { flexDirection: 'row', paddingHorizontal: 16, paddingVertical: 16, alignItems: 'flex-start' },
  itemMain: { flex: 1 },
  sentenceJP: { fontSize: 18, fontWeight: '500', color: '#000', lineHeight: 26 },
  sentenceKR: { fontSize: 14, color: '#6d6d72', marginTop: 6, lineHeight: 20 },
  itemActions: { alignItems: 'center', paddingLeft: 10, paddingTop: 2 },
  divider: { height: StyleSheet.hairlineWidth, backgroundColor: '#e5e5ea', marginLeft: 16 },
  empty: { alignItems: 'center', marginTop: 80, gap: 10 },
  emptyText: { fontSize: 15, color: '#8e8e93', textAlign: 'center' },
  pagination: { position: 'absolute', left: 0, right: 0, backgroundColor: '#fff', borderTopWidth: StyleSheet.hairlineWidth, borderTopColor: '#e5e5ea', paddingVertical: 10 },
  pageRow: { paddingHorizontal: 10, gap: 6 },
  pageBtn: { width: 34, height: 34, borderRadius: 17, backgroundColor: '#e9e9eb', alignItems: 'center', justifyContent: 'center' },
  pageBtnActive: { backgroundColor: DARK },
  pageBtnText: { fontSize: 13, color: '#8e8e93', fontWeight: '500' },
  pageBtnTextActive: { color: '#fff' },
  fab: {
    position: 'absolute', right: 20,
    width: 54, height: 54, borderRadius: 27, backgroundColor: DARK,
    alignItems: 'center', justifyContent: 'center',
    shadowColor: '#000', shadowOffset: { width: 0, height: 3 },
    shadowOpacity: 0.25, shadowRadius: 8, elevation: 6,
  },
});
