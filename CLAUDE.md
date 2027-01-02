# Design rules

- The app is monochrome by default: black, white, and gray only. Color appears only
  when the person picks a main color in Settings, and only through `.tint`, so never
  hard-code a hue in a view. The one exception is the system's red on actions that
  delete or discard something.
- Never use sparkle icons (`sparkles`, `sparkle`, `wand.and.sparkles`, and so on),
  including for anything to do with Apple Intelligence.
- The tab bar shows icons only. They're custom solid SVGs in the asset catalog
  (`TabDashboard`, `TabIdeas`, `TabReminders`), and each keeps a VoiceOver name.
- Otherwise follow Apple's Human Interface Guidelines.
