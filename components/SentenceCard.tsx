import React from 'react';
import { View, Text, TouchableOpacity, StyleSheet, Pressable } from 'react-native';
import { Ionicons } from '@expo/vector-icons';
import { Sentence } from '../types';
import { Colors } from '../constants/colors';
import RubyText from './RubyText';

interface Props {
  sentence: Sentence;
  onEdit: () => void;
  onDelete: () => void;
  onSpeak: () => void;
}

function hlToPositionSet(s: Sentence): Set<number> | undefined {
  if (!s.hl || !s.hl.length) return undefined;
  // 새 포맷: number[]
  if (typeof s.hl[0] === 'number') return new Set(s.hl as number[]);
  // 구 포맷: string[] → position set
  const chars = new Set((s.hl as unknown as string[]).flatMap(h => [...h]));
  const positions = new Set<number>();
  [...s.s].forEach((ch, i) => { if (chars.has(ch)) positions.add(i); });
  return positions.size > 0 ? positions : undefined;
}

export default function SentenceCard({ sentence, onEdit, onDelete, onSpeak }: Props) {
  const hlPositions = hlToPositionSet(sentence);

  return (
    <View style={styles.card}>
      <Pressable style={styles.mainArea} onPress={onEdit}>
        <View style={styles.jpRow}>
          {sentence.ruby && sentence.ruby.length > 0 ? (
            <RubyText segments={sentence.ruby} hlPositions={hlPositions} fontSize={20} />
          ) : (
            <Text style={styles.jpText}>{sentence.s}</Text>
          )}
        </View>
        {sentence.t ? (
          <Text style={styles.translation}>{sentence.t}</Text>
        ) : null}
      </Pressable>
      <View style={styles.actions}>
        <TouchableOpacity onPress={onSpeak} style={styles.actionBtn}>
          <Ionicons name="volume-medium-outline" size={20} color={Colors.primary} />
        </TouchableOpacity>
        <TouchableOpacity onPress={onDelete} style={styles.actionBtn}>
          <Ionicons name="trash-outline" size={18} color={Colors.textMuted} />
        </TouchableOpacity>
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  card: {
    backgroundColor: Colors.card,
    borderRadius: 10,
    marginHorizontal: 12,
    marginBottom: 8,
    paddingLeft: 14,
    paddingRight: 6,
    paddingVertical: 12,
    flexDirection: 'row',
    alignItems: 'center',
    shadowColor: '#000',
    shadowOffset: { width: 0, height: 1 },
    shadowOpacity: 0.06,
    shadowRadius: 3,
    elevation: 2,
  },
  mainArea: {
    flex: 1,
    paddingRight: 8,
  },
  jpRow: {
    marginBottom: 4,
  },
  jpText: {
    fontSize: 20,
    color: Colors.text,
    lineHeight: 30,
  },
  translation: {
    fontSize: 14,
    color: Colors.textSub,
    marginTop: 4,
    lineHeight: 20,
  },
  actions: {
    flexDirection: 'column',
    gap: 4,
  },
  actionBtn: {
    padding: 6,
    alignItems: 'center',
  },
});
