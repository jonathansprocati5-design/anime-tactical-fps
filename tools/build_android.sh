#!/usr/bin/env bash
set -euo pipefail

# Compilador Android (APK) para Anime Tactical FPS (Godot 4.4)
# Uso:
#   ./tools/build_android.sh           # gera APK debug (padrão)
#   ./tools/build_android.sh --debug   # gera APK debug assinado
#   ./tools/build_android.sh --release # gera APK release (requer env vars de keystore)

MODE="debug"
if [[ "${1:-}" == "--release" ]]; then
  MODE="release"
elif [[ "${1:-}" == "--debug" || -z "${1:-}" ]]; then
  MODE="debug"
else
  echo "Uso: $0 [--debug|--release]" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
GODOT_VERSION="4.4-stable"
TEMPLATE_DIR="$HOME/.local/share/godot/export_templates/4.4.stable"
OUT_DIR="$PROJECT_DIR/build/android"
OUT_APK="$OUT_DIR/anime-tactical-fps-${MODE}.apk"

echo "=== Compilador Android — Anime Tactical FPS (modo: $MODE) ==="

# 1. Resolver binário Godot 4.4
GODOT_BIN="${GODOT_BIN:-}"
if [[ -z "$GODOT_BIN" ]]; then
  if command -v godot4 >/dev/null 2>&1; then
    GODOT_BIN="$(command -v godot4)"
  elif command -v godot >/dev/null 2>&1; then
    GODOT_BIN="$(command -v godot)"
  elif [[ -x "/tmp/godot4/Godot_v${GODOT_VERSION}_linux.x86_64" ]]; then
    GODOT_BIN="/tmp/godot4/Godot_v${GODOT_VERSION}_linux.x86_64"
  else
    echo "[1/5] Baixando Godot ${GODOT_VERSION} para /tmp/godot4..."
    mkdir -p /tmp/godot4
    curl -fL "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_linux.x86_64.zip" -o /tmp/godot4/godot.zip
    unzip -q -o /tmp/godot4/godot.zip -d /tmp/godot4
    chmod +x "/tmp/godot4/Godot_v${GODOT_VERSION}_linux.x86_64"
    GODOT_BIN="/tmp/godot4/Godot_v${GODOT_VERSION}_linux.x86_64"
  fi
fi
echo "[1/5] Godot: $GODOT_BIN ($("$GODOT_BIN" --version))"

# 2. Verificar ANDROID_HOME e JAVA_HOME
ANDROID_SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
if [[ -z "$ANDROID_SDK" || ! -d "$ANDROID_SDK" ]]; then
  echo "ERRO: ANDROID_HOME (ou ANDROID_SDK_ROOT) não está definido ou não existe." >&2
  exit 1
fi
if [[ -z "${JAVA_HOME:-}" || ! -d "$JAVA_HOME" ]]; then
  echo "ERRO: JAVA_HOME não está definido ou não existe." >&2
  exit 1
fi
echo "[2/5] ANDROID_HOME=$ANDROID_SDK | JAVA_HOME=$JAVA_HOME"

# 3. Garantir export templates Android 4.4.stable
if [[ ! -f "$TEMPLATE_DIR/version.txt" || ! -f "$TEMPLATE_DIR/android_debug.apk" || ! -f "$TEMPLATE_DIR/android_release.apk" ]]; then
  echo "[3/5] Baixando templates de exportação Android (Godot ${GODOT_VERSION})..."
  mkdir -p "$TEMPLATE_DIR" /tmp/godot4
  TPZ_PATH="/tmp/godot4/Godot_v${GODOT_VERSION}_export_templates.tpz"
  curl -fL "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}/Godot_v${GODOT_VERSION}_export_templates.tpz" -o "$TPZ_PATH"
  unzip -o -j "$TPZ_PATH" "templates/version.txt" "templates/android_debug.apk" "templates/android_release.apk" -d "$TEMPLATE_DIR"
  rm -f "$TPZ_PATH"
else
  echo "[3/5] Templates Android já instalados em $TEMPLATE_DIR"
fi

# 4. Garantir importação e debug.keystore
mkdir -p "$OUT_DIR" "$HOME/.local/share/godot/keystores" "$HOME/.config/godot"
DEBUG_KS="$HOME/.local/share/godot/keystores/debug.keystore"
if [[ ! -f "$DEBUG_KS" ]]; then
  echo "[4/5] Gerando debug.keystore..."
  keytool -genkey -v -keystore "$DEBUG_KS" -storepass android -alias androiddebugkey \
    -keypass android -keyalg RSA -keysize 2048 -validity 10000 \
    -dname "CN=Android Debug,O=Android,C=US" >/dev/null
fi

EDITOR_CFG="$HOME/.config/godot/editor_settings-4.4.tres"
if [[ ! -f "$EDITOR_CFG" ]]; then
  cat > "$EDITOR_CFG" <<EOF
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/debug_keystore = "$DEBUG_KS"
export/android/debug_keystore_pass = "android"
export/android/java_sdk_path = "$JAVA_HOME"
export/android/android_sdk_path = "$ANDROID_SDK"
EOF
else
  # Garante que os caminhos Android/Java existam caso o arquivo tenha sido criado previamente pelo --import
  if ! grep -q '^export/android/android_sdk_path' "$EDITOR_CFG"; then
    awk -v ks="$DEBUG_KS" -v java="$JAVA_HOME" -v sdk="$ANDROID_SDK" '
      /^\[resource\]$/ {
        print
        print "export/android/debug_keystore = \"" ks "\""
        print "export/android/debug_keystore_pass = \"android\""
        print "export/android/java_sdk_path = \"" java "\""
        print "export/android/android_sdk_path = \"" sdk "\""
        next
      }
      { print }
    ' "$EDITOR_CFG" > "${EDITOR_CFG}.tmp" && mv "${EDITOR_CFG}.tmp" "$EDITOR_CFG"
  fi
fi

echo "[4/5] Importando projeto (incluindo texturas ETC2/ASTC)..."
"$GODOT_BIN" --headless --path "$PROJECT_DIR" --import --quit

# 5. Exportar APK
echo "[5/5] Exportando APK ($MODE) -> $OUT_APK"
rm -f "$OUT_APK"
if [[ "$MODE" == "release" ]]; then
  if [[ -z "${ANDROID_RELEASE_KEYSTORE:-}" || -z "${ANDROID_RELEASE_KEYSTORE_USER:-}" || -z "${ANDROID_RELEASE_KEYSTORE_PASS:-}" ]]; then
    echo "ERRO: Para --release defina ANDROID_RELEASE_KEYSTORE, ANDROID_RELEASE_KEYSTORE_USER e ANDROID_RELEASE_KEYSTORE_PASS." >&2
    exit 1
  fi
  export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$ANDROID_RELEASE_KEYSTORE"
  export GODOT_ANDROID_KEYSTORE_RELEASE_USER="$ANDROID_RELEASE_KEYSTORE_USER"
  export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$ANDROID_RELEASE_KEYSTORE_PASS"
  "$GODOT_BIN" --headless --path "$PROJECT_DIR" --export-release "Android" "$OUT_APK"
else
  export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$DEBUG_KS"
  export GODOT_ANDROID_KEYSTORE_DEBUG_USER="androiddebugkey"
  export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD="android"
  "$GODOT_BIN" --headless --path "$PROJECT_DIR" --export-debug "Android" "$OUT_APK"
fi

if [[ ! -f "$OUT_APK" ]]; then
  echo "ERRO: APK não foi gerado em $OUT_APK" >&2
  exit 1
fi

# Verificação de assinatura com apksigner mais recente
APKSIGNER="$(find "$ANDROID_SDK/build-tools" -maxdepth 2 -name apksigner 2>/dev/null | sort -V | tail -n 1 || true)"
if [[ -n "$APKSIGNER" && -x "$APKSIGNER" ]]; then
  echo "--- Verificando assinatura APK ---"
  "$APKSIGNER" verify --verbose "$OUT_APK" | head -n 12
else
  echo "AVISO: apksigner não encontrado em $ANDROID_SDK/build-tools; pulando verificação de assinatura."
fi

APK_SIZE="$(du -h "$OUT_APK" | cut -f1)"
echo "=== SUCESSO! APK gerado: $OUT_APK ($APK_SIZE) ==="
echo "Para instalar no celular via USB: adb install -r \"$OUT_APK\""
