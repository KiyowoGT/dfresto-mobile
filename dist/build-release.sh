#!/usr/bin/env bash
# build-release.sh — Build split-per-abi release APKs (64-bit & 32-bit),
# validate versionCode/ABI, publish atomically to dist/, and sync manifest.json & index.html.
set -euo pipefail

DIST_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$DIST_DIR/.." && pwd)"
PUBSPEC="$ROOT_DIR/pubspec.yaml"

if [ ! -f "$PUBSPEC" ]; then
  echo "[ERROR] pubspec.yaml tidak ditemukan di $ROOT_DIR" >&2
  exit 1
fi

VERSION_RAW="$(grep -E '^version:[[:space:]]*' "$PUBSPEC" | head -n 1 | sed -E 's/^version:[[:space:]]*([^[:space:]#]+).*/\1/')"
if [[ ! "$VERSION_RAW" =~ ^([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)$ ]]; then
  echo "[ERROR] Format version di pubspec.yaml tidak valid: '$VERSION_RAW'" >&2
  exit 1
fi
VERSION_NAME="${BASH_REMATCH[1]}"
BUILD_NUMBER="${BASH_REMATCH[2]}"

echo "=== Building D'Fresto POS v${VERSION_NAME}+${BUILD_NUMBER} ==="
cd "$ROOT_DIR"
mkdir -p "$ROOT_DIR/build/app/outputs/symbols"
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64 --obfuscate --split-debug-info=build/app/outputs/symbols

APK_DIR="$ROOT_DIR/build/app/outputs/flutter-apk"
ARM64_SRC="$APK_DIR/app-arm64-v8a-release.apk"
ARM32_SRC="$APK_DIR/app-armeabi-v7a-release.apk"

for f in "$ARM64_SRC" "$ARM32_SRC"; do
  if [ ! -f "$f" ]; then
    echo "[ERROR] Output APK tidak ditemukan: $f" >&2
    exit 1
  fi
done

# Find latest aapt2 from Android SDK build-tools
SDK_DIR="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}}"
AAPT2=""
if [ -d "$SDK_DIR/build-tools" ]; then
  LATEST_BT="$(find "$SDK_DIR/build-tools" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -n 1 || true)"
  if [ -n "$LATEST_BT" ] && [ -x "$LATEST_BT/aapt2" ]; then
    AAPT2="$LATEST_BT/aapt2"
  fi
fi

ARM64_VC="N/A"
ARM32_VC="N/A"
if [ -n "$AAPT2" ]; then
  read -r ARM64_VC ARM32_VC < <(python3 - "$AAPT2" "$ARM64_SRC" "$ARM32_SRC" <<'PY'
import re, subprocess, sys

aapt2, arm64_apk, arm32_apk = sys.argv[1:4]

def inspect(apk, min_vc, expected_abi):
    out = subprocess.check_output([aapt2, "dump", "badging", apk], text=True)
    m_vc = re.search(r"versionCode='(\d+)'", out)
    if not m_vc:
        sys.exit(f"[ERROR] versionCode tidak ditemukan pada {apk}")
    vc = int(m_vc.group(1))
    if vc < min_vc:
        sys.exit(f"[ERROR] versionCode {vc} < {min_vc} pada {apk}")
    m_abi = re.search(r"^native-code:\s*(.+)$", out, re.MULTILINE)
    if not m_abi:
        sys.exit(f"[ERROR] native-code tidak ditemukan pada {apk}")
    abis = re.findall(r"'([^']+)'", m_abi.group(1))
    if abis != [expected_abi]:
        sys.exit(f"[ERROR] native-code pada {apk} adalah {abis}, seharusnya hanya ['{expected_abi}']")
    return vc

vc64 = inspect(arm64_apk, 2000, "arm64-v8a")
vc32 = inspect(arm32_apk, 1000, "armeabi-v7a")
print(f"{vc64} {vc32}")
PY
)
else
  echo "[WARN] aapt2 tidak ditemukan; melewati validasi badging." >&2
fi

ARM64_DST="$DIST_DIR/dfresto.apk"
ARM32_DST="$DIST_DIR/dfresto-32bit.apk"

cp "$ARM64_SRC" "${ARM64_DST}.tmp" && mv "${ARM64_DST}.tmp" "$ARM64_DST"
cp "$ARM32_SRC" "${ARM32_DST}.tmp" && mv "${ARM32_DST}.tmp" "$ARM32_DST"

python3 - "$DIST_DIR" "$VERSION_NAME" "$BUILD_NUMBER" "$ARM64_VC" "$ARM32_VC" <<'PY'
import datetime, hashlib, json, os, re, sys
from urllib.parse import urlsplit, urlunsplit

dist_dir, version_name, build_number, vc64, vc32 = sys.argv[1:6]

def file_info(filename):
    path = os.path.join(dist_dir, filename)
    size_bytes = os.path.getsize(path)
    size_mib = f"{size_bytes / (1024 * 1024):.1f}".replace(".", ",") + " MB"
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return size_bytes, size_mib, h.hexdigest()

b64, mib64, sha64 = file_info("dfresto.apk")
b32, mib32, sha32 = file_info("dfresto-32bit.apk")

manifest_path = os.path.join(dist_dir, "manifest.json")
with open(manifest_path, "r", encoding="utf-8") as f:
    manifest = json.load(f)

download_url = manifest.get("download_url", "https://uncrushed-unroll-cold.ngrok-free.dev/dfresto.apk")
parts = urlsplit(download_url)
download_url_32 = urlunsplit((parts.scheme, parts.netloc, "/dfresto-32bit.apk", "", "")) if parts.scheme and parts.netloc else "dfresto-32bit.apk"

manifest["latest_version"] = version_name
manifest["build_number"] = int(build_number)
manifest["download_url"] = download_url
manifest["released_at"] = datetime.date.today().isoformat()
manifest["sha256"] = sha64
manifest["download_url_32bit"] = download_url_32
manifest["sha256_32bit"] = sha32

with open(manifest_path + ".tmp", "w", encoding="utf-8") as f:
    json.dump(manifest, f, indent=2, ensure_ascii=False)
    f.write("\n")
os.replace(manifest_path + ".tmp", manifest_path)

index_path = os.path.join(dist_dir, "index.html")
with open(index_path, "r", encoding="utf-8") as f:
    html = f.read()

html = re.sub(r"(<title>Unduh D'Fresto POS )[^<]*(</title>)", rf"\g<1>{version_name}\g<2>", html, count=1)
html = re.sub(r'(<span class="pill v">Versi )[^<]*(</span>)', rf"\g<1>{version_name}\g<2>", html, count=1)
html = re.sub(r'(<span\b[^>]*\bdata-size="arm64"[^>]*>)[^<]*(</span>)', rf"\g<1>{mib64}\g<2>", html, count=1)
html = re.sub(r'(<span\b[^>]*\bdata-size="arm32"[^>]*>)[^<]*(</span>)', rf"\g<1>{mib32}\g<2>", html, count=1)

with open(index_path + ".tmp", "w", encoding="utf-8") as f:
    f.write(html)
os.replace(index_path + ".tmp", index_path)

print("")
print("============================================")
print(f"  Rilis      : v{version_name}+{build_number}")
print(f"  arm64-v8a  : dfresto.apk       | versionCode={vc64} | {mib64} ({b64} B)")
print(f"    sha256   : {sha64}")
print(f"  armeabi-v7a: dfresto-32bit.apk | versionCode={vc32} | {mib32} ({b32} B)")
print(f"    sha256   : {sha32}")
print("============================================")
PY
