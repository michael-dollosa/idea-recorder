# Title - Idea Recorder

A native iPhone app for recording ideas the moment you have them. Type or say an
idea, and Apple Intelligence turns it into a title, summary, category, next steps,
and open questions. The dashboard shows patterns across your ideas and what's due.

## Run it

1. Open `IdeaRecorder.xcodeproj` in Xcode 27.
2. Under **Signing & Capabilities**, choose your team for the `IdeaRecorder` target.
3. Run on an iPhone with iOS 26 or later.

Organizing ideas needs an iPhone that supports Apple Intelligence, with it turned on
in Settings. Without it, ideas are still saved, and the app organizes them once
Apple Intelligence becomes available.

To look around with made-up content, add `-sample-data` to the scheme's launch
arguments (debug builds only).

## How it's put together

| Folder | What's there |
| --- | --- |
| `App` | Launch, tabs, the "Record Idea" shortcut for Siri and the Action button |
| `Capture` | The new idea sheet and on-device speech to text |
| `Intelligence` | Apple's on-device model, and the queue that runs ideas through it |
| `Models` | What's stored (SwiftData) and the dashboard's numbers |
| `Reminders` | Reminders and their notifications |
| `Features` | The Dashboard, Ideas, Reminders, and Settings screens |

Ideas stay on the iPhone. Audio is turned into text on the device and isn't saved.
