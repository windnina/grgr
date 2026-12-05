//
//  JapaneseVocabWidgetLiveActivity.swift
//  JapaneseVocabWidget
//
//  Created by MAC_AL03228448 on 12/4/26.
//

import ActivityKit
import WidgetKit
import SwiftUI

struct JapaneseVocabWidgetAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        // Dynamic stateful properties about your activity go here!
        var emoji: String
    }

    // Fixed non-changing properties about your activity go here!
    var name: String
}

struct JapaneseVocabWidgetLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: JapaneseVocabWidgetAttributes.self) { context in
            // Lock screen/banner UI goes here
            VStack {
                Text("Hello \(context.state.emoji)")
            }
            .activityBackgroundTint(Color.cyan)
            .activitySystemActionForegroundColor(Color.black)

        } dynamicIsland: { context in
            DynamicIsland {
                // Expanded UI goes here.  Compose the expanded UI through
                // various regions, like leading/trailing/center/bottom
                DynamicIslandExpandedRegion(.leading) {
                    Text("Leading")
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("Trailing")
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("Bottom \(context.state.emoji)")
                    // more content
                }
            } compactLeading: {
                Text("L")
            } compactTrailing: {
                Text("T \(context.state.emoji)")
            } minimal: {
                Text(context.state.emoji)
            }
            .widgetURL(URL(string: "http://www.apple.com"))
            .keylineTint(Color.red)
        }
    }
}

extension JapaneseVocabWidgetAttributes {
    fileprivate static var preview: JapaneseVocabWidgetAttributes {
        JapaneseVocabWidgetAttributes(name: "World")
    }
}

extension JapaneseVocabWidgetAttributes.ContentState {
    fileprivate static var smiley: JapaneseVocabWidgetAttributes.ContentState {
        JapaneseVocabWidgetAttributes.ContentState(emoji: "😀")
     }
     
     fileprivate static var starEyes: JapaneseVocabWidgetAttributes.ContentState {
         JapaneseVocabWidgetAttributes.ContentState(emoji: "🤩")
     }
}

#Preview("Notification", as: .content, using: JapaneseVocabWidgetAttributes.preview) {
   JapaneseVocabWidgetLiveActivity()
} contentStates: {
    JapaneseVocabWidgetAttributes.ContentState.smiley
    JapaneseVocabWidgetAttributes.ContentState.starEyes
}
