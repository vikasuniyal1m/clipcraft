# EXISTING APP AUDIT

Goal:
Understand what already exists before implementing anything.

IMPORTANT:
- Do not modify any existing project file.
- Do not create or change application architecture.
- Do not refactor.
- Do not add dependencies.
- Do not scan the entire repository.
- Inspect only files directly related to the video editor.
- Reuse existing implementation wherever possible.
- Minimize file reads and token usage.
- Do not reread files unnecessarily.

Inspect only these areas:

1. Projects
2. Media import/gallery
3. Editor screen
4. EditorProject
5. Riverpod providers
6. Timeline
7. Canvas
8. Audio
9. Text
10. Sticker
11. Filters
12. Effects
13. Crop
14. Speed
15. Transition
16. Overlay
17. Export
18. Navigation
19. Theme/design system
20. Existing tests

For every feature identify:

- Existing files
- Existing functionality
- UI status
- State/provider status
- Persistence status
- What works
- What is partially implemented
- What is missing
- What should be reused
- What should NOT be changed

Do not implement anything.

Final report must contain only:

1. Existing architecture
2. Existing reusable components
3. Feature status table
4. Missing features
5. Problems found
6. Recommended implementation order
7. Files that should be created
8. Files that should be modified

Keep the report concise.

After creating the file, execute it immediately.

Do not modify application code.
Do not run full-project analysis or tests.
Use the minimum repository scan necessary.
