#!/bin/sh
# Claude Code PostToolUse hook: exit 2 makes stderr visible to the agent.
file_path=$(grep -o '"file_path"[[:space:]]*:[[:space:]]*"[^"]*"' | head -n1 |
  sed -E 's/.*"([^"]*)"$/\1/')
case "$file_path" in
  *pubspec.yaml|*core?colors.dart|*core??colors.dart|*theme_mode_manager.dart|*app_text_styles.dart)
    echo "This file backs a documented convention. If the convention changed, update docs/agents/ui.md in the same change; dependency swaps need user approval." >&2
    exit 2 ;;
esac
exit 0
