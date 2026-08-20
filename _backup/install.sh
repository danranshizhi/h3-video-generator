#!/usr/bin/env bash
# H3 Video Generator Skill - Linux/macOS Installation Script
# Usage:
#   1. Local install:  ./install.sh
#   2. Remote install: curl -fsSL https://raw.githubusercontent.com/<user>/h3-video-generator/main/install.sh | bash

set -e

SKILL_NAME="h3-video-generator"
INSTALL_DIR="${TRA_SKILLS_DIR:-$HOME/.trae-cn/skills}"
SKILL_PATH="$INSTALL_DIR/$SKILL_NAME"

echo "=== H3 Video Generator Skill Installer ==="
echo "Skill name: $SKILL_NAME"
echo "Install dir: $SKILL_PATH"
echo ""

# Create install directory
mkdir -p "$INSTALL_DIR"

# Detect source: script directory (local) or GitHub (remote)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ -f "$SCRIPT_DIR/SKILL.md" ]; then
    echo "Installing from local directory: $SCRIPT_DIR"
    rm -rf "$SKILL_PATH"
    cp -r "$SCRIPT_DIR" "$SKILL_PATH"
else
    echo "Installing from GitHub (remote)..."
    REPO="https://github.com/danranshizhi/h3-video-generator"
    if command -v git >/dev/null 2>&1; then
        git clone "$REPO" "$SKILL_PATH"
    else
        echo "git not found, falling back to download zip..."
        TMP_ZIP="$(mktemp).zip"
        curl -fsSL "$REPO/archive/refs/heads/main.zip" -o "$TMP_ZIP"
        TMP_DIR="$(mktemp -d)"
        unzip -q "$TMP_ZIP" -d "$TMP_DIR"
        mv "$TMP_DIR/h3-video-generator-main" "$SKILL_PATH"
        rm -rf "$TMP_DIR" "$TMP_ZIP"
    fi
fi

# Verify install
if [ -f "$SKILL_PATH/SKILL.md" ]; then
    echo ""
    echo "=== Installation succeeded ==="
    echo "Skill location: $SKILL_PATH"
    echo ""
    echo "Usage:"
    echo "  1. Restart Trae/agent IDE"
    echo "  2. Provide: prompt + optional images + ComfyUI address with mgat"
    echo "  3. AI will auto-route to T2VA / I2VA / Ref2VA based on image count"
    echo ""
    echo "Example:"
    echo "  'prompt: baby sunscreen ad; comfyui: http://...?mgat=xxx; duration: 5s'"
else
    echo ""
    echo "=== Installation FAILED ==="
    echo "SKILL.md not found at $SKILL_PATH"
    exit 1
fi
