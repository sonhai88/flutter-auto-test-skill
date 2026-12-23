#!/bin/bash
# Install script — tạo symlink ~/.claude/skills/flutter-auto-test/ → repo này

set -e

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILL_DIR="$HOME/.claude/skills/flutter-auto-test"

echo "📦 Installing flutter-auto-test skill..."
echo "  Repo:  $REPO_DIR"
echo "  Skill: $SKILL_DIR"

if [ -L "$SKILL_DIR" ]; then
  echo "  ✓ Symlink đã tồn tại — re-link"
  rm "$SKILL_DIR"
elif [ -d "$SKILL_DIR" ]; then
  echo "  ⚠️  $SKILL_DIR là folder thật, không phải symlink"
  echo "     Backup → ${SKILL_DIR}.backup-$(date +%Y%m%d)"
  mv "$SKILL_DIR" "${SKILL_DIR}.backup-$(date +%Y%m%d)"
fi

ln -s "$REPO_DIR" "$SKILL_DIR"
echo "  ✓ Symlinked"

# Verify SKILL.md accessible
if [ -f "$SKILL_DIR/SKILL.md" ]; then
  echo "  ✓ SKILL.md found"
else
  echo "  ❌ SKILL.md not found!"
  exit 1
fi

echo ""
echo "✅ Install complete!"
echo ""
echo "Test bằng cách restart Claude Code → gõ:"
echo "  /flutter-auto-test <path-to-flutter-screen>"
echo ""
echo "Hoặc nói tự nhiên:"
echo "  audit cho anh màn hình lib/features/auth/login_screen.dart"
