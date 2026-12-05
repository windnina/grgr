//
//  JapaneseVocabWidgetBundle.swift
//  JapaneseVocabWidget
//
//  Created by MAC_AL03228448 on 12/4/26.
//

import WidgetKit
import SwiftUI

@main
struct JapaneseVocabWidgetBundle: WidgetBundle {
    var body: some Widget {
        JapaneseVocabWidget()
        JapaneseVocabWidgetControl()
        JapaneseVocabWidgetLiveActivity()
    }
}
