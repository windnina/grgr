import React, { useState, useEffect } from 'react';
import { View, Text, TouchableOpacity, StyleSheet, Pressable } from 'react-native';
import { Colors } from '../constants/colors';

interface Props {
  text: string;
  initialPositions?: number[];
  onChange: (positions: number[]) => void;
}

export default function HlSelector({ text, initialPositions = [], onChange }: Props) {
  const [selected, setSelected] = useState<Set<number>>(new Set(initialPositions));

  useEffect(() => {
    setSelected(new Set(initialPositions));
  }, [text]);

  const toggle = (idx: number) => {
    const next = new Set(selected);
    if (next.has(idx)) {
      next.delete(idx);
    } else {
      next.add(idx);
    }
    setSelected(next);
    onChange(Array.from(next).sort((a, b) => a - b));
  };

  const clearAll = () => {
    setSelected(new Set());
    onChange([]);
  };

  if (!text || !text.trim()) return null;

  const chars: { ch: string; idx: number }[] = [];
  [...text].forEach((ch, i) => {
    if (ch !== ' ' && ch !== '\n' && ch !== '\r' && ch !== '\t') {
      chars.push({ ch, idx: i });
    }
  });

  const hasSelected = selected.size > 0;

  return (
    <View style={styles.container}>
      <View style={styles.labelRow}>
        <Text style={styles.label}>클릭해서 강조표시</Text>
        {hasSelected && (
          <TouchableOpacity onPress={clearAll} style={styles.clearBtn}>
            <Text style={styles.clearText}>초기화</Text>
          </TouchableOpacity>
        )}
      </View>
      <View style={styles.chipsRow}>
        {chars.map(({ ch, idx }) => {
          const isOn = selected.has(idx);
          return (
            <Pressable
              key={idx}
              onPress={() => toggle(idx)}
              style={({ pressed }) => [
                styles.chip,
                isOn && styles.chipOn,
                pressed && styles.chipPressed,
              ]}
            >
              <Text style={styles.chipText}>{ch}</Text>
            </Pressable>
          );
        })}
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  container: {
    marginTop: 4,
  },
  labelRow: {
    flexDirection: 'row',
    alignItems: 'center',
    marginBottom: 8,
    gap: 8,
  },
  label: {
    fontSize: 13,
    color: Colors.textSub,
    fontWeight: '500',
  },
  clearBtn: {
    paddingHorizontal: 10,
    paddingVertical: 2,
    borderWidth: 1,
    borderColor: Colors.borderDark,
    borderRadius: 10,
  },
  clearText: {
    fontSize: 11,
    color: Colors.textMuted,
  },
  chipsRow: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    gap: 2,
  },
  chip: {
    paddingHorizontal: 4,
    paddingVertical: 6,
    borderBottomWidth: 2,
    borderBottomColor: '#ebebeb',
    minWidth: 28,
    alignItems: 'center',
  },
  chipOn: {
    borderBottomColor: Colors.highlight,
    borderBottomWidth: 2.5,
  },
  chipPressed: {
    opacity: 0.7,
  },
  chipText: {
    fontSize: 20,
    color: Colors.text,
  },
});
