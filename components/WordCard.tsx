import React from 'react';
import { View, Text, TouchableOpacity, StyleSheet, Pressable } from 'react-native';
import { Ionicons } from '@expo/vector-icons';
import { Word } from '../types';
import { Colors } from '../constants/colors';

interface Props {
  word: Word;
  onEdit: () => void;
  onDelete: () => void;
  onSpeak: () => void;
  onToggleMem: () => void;
}

export default function WordCard({ word, onEdit, onDelete, onSpeak, onToggleMem }: Props) {
  return (
    <View style={styles.card}>
      <Pressable style={styles.mainArea} onPress={onEdit}>
        <View style={styles.topRow}>
          <Text style={styles.word}>{word.w}</Text>
          {word.r ? <Text style={styles.reading}>({word.r})</Text> : null}
          {word.pos ? <Text style={styles.pos}>{word.pos}</Text> : null}
        </View>
        <Text style={styles.meaning}>{word.m}</Text>
        {word.notes ? <Text style={styles.notes}>{word.notes}</Text> : null}
      </Pressable>
      <View style={styles.actions}>
        <TouchableOpacity onPress={onSpeak} style={styles.actionBtn}>
          <Ionicons name="volume-medium-outline" size={20} color={Colors.primary} />
        </TouchableOpacity>
        <TouchableOpacity onPress={onToggleMem} style={styles.actionBtn}>
          <Ionicons
            name={word.mem ? 'star' : 'star-outline'}
            size={20}
            color={word.mem ? Colors.memOn : Colors.textMuted}
          />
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
    paddingVertical: 10,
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
  topRow: {
    flexDirection: 'row',
    alignItems: 'baseline',
    flexWrap: 'wrap',
    gap: 6,
    marginBottom: 2,
  },
  word: {
    fontSize: 20,
    fontWeight: '600',
    color: Colors.text,
  },
  reading: {
    fontSize: 14,
    color: Colors.textSub,
  },
  pos: {
    fontSize: 11,
    color: Colors.primary,
    backgroundColor: Colors.primaryLight,
    paddingHorizontal: 6,
    paddingVertical: 1,
    borderRadius: 4,
    overflow: 'hidden',
  },
  meaning: {
    fontSize: 15,
    color: Colors.textSub,
    marginTop: 2,
  },
  notes: {
    fontSize: 12,
    color: Colors.textMuted,
    marginTop: 4,
    fontStyle: 'italic',
  },
  actions: {
    flexDirection: 'column',
    gap: 2,
  },
  actionBtn: {
    padding: 6,
    alignItems: 'center',
    justifyContent: 'center',
  },
});
