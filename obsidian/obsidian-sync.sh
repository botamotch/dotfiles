#!/usr/bin/env bash
# Obsidian Headless の常時同期を起動する (systemd / launchd / 手動で共用)
# usage: obsidian-sync.sh [vault_path]

VAULT="${1:-${OBSIDIAN_VAULT:-$HOME/Documents/Obsidian/Diary}}"

# サービスからの起動では zshrc が読まれないので、mise の shims を PATH に追加する
MISE_SHIMS="${MISE_DATA_DIR:-$HOME/.local/share/mise}/shims"
if [ -x "$MISE_SHIMS/ob" ]; then
  export PATH="$MISE_SHIMS:$PATH"
fi

# mise に ob がない環境では nvm を読み込む
if ! command -v ob >/dev/null 2>&1; then
  export NVM_DIR="${NVM_DIR:-$HOME/.nvm}"
  for nvm_sh in /usr/share/nvm/nvm.sh /opt/homebrew/opt/nvm/nvm.sh "$NVM_DIR/nvm.sh"; do
    if [ -s "$nvm_sh" ]; then
      . "$nvm_sh"
      break
    fi
  done
fi

if ! command -v ob >/dev/null 2>&1; then
  echo "ob が見つかりません: npm install -g obsidian-headless" >&2
  exit 1
fi

if [ ! -d "$VAULT" ]; then
  echo "保管庫がありません: $VAULT" >&2
  exit 1
fi

# 同じ端末でアプリの Sync と併用すると競合の恐れがあるので起動しない
if grep -Eq '"sync": *true' "$VAULT/.obsidian/core-plugins.json" 2>/dev/null; then
  echo "アプリの Sync が有効です。コアプラグインの Sync を無効にしてください: $VAULT" >&2
  exit 1
fi

exec ob sync --continuous --path "$VAULT"
