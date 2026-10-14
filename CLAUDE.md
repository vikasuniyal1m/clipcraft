# Claude Code Directives & Token Optimization Rules

## 🛑 Never touch / read / inspect
- Build & IDE dirs: `build/`, `.dart_tool/`, `.gradle/`, `.idea/`, `.vscode/`,
  `node_modules/`, `captures/`, `.cxx/`, `.externalNativeBuild/`
- Generated files: `*.g.dart`, `*.freezed.dart`, `*.config.dart`
- Sensitive/local files: `local.properties`, `*.jks`, `*.keystore`, `*.p12`, `*.key`
- Git internals: `.git/`, `.gitignore`
- OS junk: `.DS_Store`, `Thumbs.db`

## ⚠️ Command execution
- Never run bash/shell/flutter/terminal commands automatically — not
  `flutter analyze`, `flutter test`, `flutter build`, nothing.
- If a command needs to run, output it in a markdown code block for the
  user to copy and run manually. Don't run it yourself.
- Never run `git commit`, `git push`, or touch Git config/state automatically.
  Ask a plain yes/no first; only act on an explicit yes.

## 💡 Token-saving output rules
- Concise outputs: never re-print whole files — show only the changed
  function/block (via Edit, not Write-the-whole-file).
- Strict scope: touch only the exact file(s)/feature requested. Don't scan
  unrelated files or print directory listings.
- No unprompted docs, markdown files, or comments unless explicitly asked.
- No verbose explanations, padding, or status reports. Direct and short.

These rules stay in effect for this project until the user says to stop following them.
