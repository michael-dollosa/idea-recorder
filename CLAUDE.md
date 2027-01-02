# Design rules

- The default main color is Radiant Earth (#B94335, lighter in Dark Mode). People can
  pick another in Settings: other WGSN and Coloro Colours of the Year, by their
  published names, or Monochrome. Don't add plain color names or purples. Everything else is black, white, and
  gray. Use the main color only through `.tint`, and never hard-code a hue in a view.
- Red means deleting or discarding. Radiant Earth is close to it, so those actions
  always have a word or a trash icon as well, and ask before removing an idea.
- Never use sparkle icons (`sparkles`, `sparkle`, `wand.and.sparkles`, and so on),
  including for anything to do with Apple Intelligence.
- The tab bar shows icons only. They're custom solid SVGs in the asset catalog
  (`TabDashboard`, `TabIdeas`, `TabReminders`,
  `TabSettings`), and each keeps a VoiceOver name.
- Otherwise follow Apple's Human Interface Guidelines.
