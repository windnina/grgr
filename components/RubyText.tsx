import React from 'react';
import { View, Text, StyleSheet } from 'react-native';
import { RubySegment } from '../types';
import { Colors } from '../constants/colors';

interface Props {
  segments: RubySegment[];
  hlPositions?: Set<number>;
  fontSize?: number;
  furiganaSize?: number;
  color?: string;
}

export default function RubyText({
  segments,
  hlPositions,
  fontSize = 22,
  furiganaSize = 10,
  color = Colors.text,
}: Props) {
  let pos = 0;

  return (
    <View style={styles.container}>
      {segments.map((seg, si) => {
        const segStart = pos;
        pos += seg.t.length;

        if (seg.f) {
          // 후리가나 있는 경우: 세그먼트 전체를 하나의 블록으로
          const anyHighlighted = [...seg.t].some((_, i) => hlPositions?.has(segStart + i));
          return (
            <View key={si} style={styles.rubyBlock}>
              <Text
                style={[
                  styles.furigana,
                  { fontSize: furiganaSize, color: Colors.textSub },
                ]}
                numberOfLines={1}
              >
                {seg.f}
              </Text>
              <View style={[styles.rubyTextWrap, anyHighlighted && styles.highlighted]}>
                <Text style={[styles.text, { fontSize, color }]}>{seg.t}</Text>
              </View>
            </View>
          );
        } else {
          // 후리가나 없는 경우: 글자 단위로 형광펜 적용
          return (
            <View key={si} style={styles.rubyBlock}>
              <Text style={{ fontSize: furiganaSize }}>{' '}</Text>
              <View style={styles.inlineChars}>
                {[...seg.t].map((ch, ci) => {
                  const isHL = hlPositions?.has(segStart + ci);
                  return (
                    <View key={ci} style={[styles.charWrap, isHL && styles.highlighted]}>
                      <Text style={[styles.text, { fontSize, color }]}>{ch}</Text>
                    </View>
                  );
                })}
              </View>
            </View>
          );
        }
      })}
    </View>
  );
}

const styles = StyleSheet.create({
  container: {
    flexDirection: 'row',
    flexWrap: 'wrap',
    alignItems: 'flex-end',
  },
  rubyBlock: {
    alignItems: 'center',
    marginHorizontal: 0.5,
  },
  furigana: {
    textAlign: 'center',
    includeFontPadding: false,
  },
  rubyTextWrap: {
    borderRadius: 2,
  },
  inlineChars: {
    flexDirection: 'row',
  },
  charWrap: {
    borderRadius: 2,
  },
  text: {
    includeFontPadding: false,
  },
  highlighted: {
    backgroundColor: Colors.highlight,
  },
});
