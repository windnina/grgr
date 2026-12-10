//
//  JapaneseVocabApp.swift
//  JapaneseVocab
//
//  Created by MAC_AL03228448 on 12/3/26.
//

import SwiftUI

@main
struct JapaneseVocabApp: App {
    init() {
        // 세그먼트 컨트롤 텍스트 크기 +2pt (기본 13 → 15)
        let normalAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 15, weight: .regular)
        ]
        let selectedAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 15, weight: .semibold)
        ]
        UISegmentedControl.appearance().setTitleTextAttributes(normalAttrs, for: .normal)
        UISegmentedControl.appearance().setTitleTextAttributes(selectedAttrs, for: .selected)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
