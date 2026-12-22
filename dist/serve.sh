#!/usr/bin/env bash
# serve.sh — Serve D'Fresto APK via local HTTP + ngrok tunnel.
# Pakai: ./serve.sh
#
# CATATAN: ngrok free-tier menampilkan interstitial "Visit Site" saat pertama
# dibuka di browser HP. Klik tombol tsb untuk lanjut ke halaman unduhan.
# URL ngrok berubah setiap kali tunnel di-restart.
set -euo pipefail

cd "$(dirname "$0")"
PORT="${PORT:-8000}"
LOG="/tmp/ngrok.log"

echo "=== D'Fresto Web Serve (ngrok) ==="

# 1. Cek APK ada
if [ ! -f dfresto.apk ]; then
  echo "[ERROR] dfresto.apk tidak ditemukan"
  exit 1
fi

# 2. Matikan proses lama
pkill -f "python3 -m http.server $PORT" 2>/dev/null || true
pkill -f "ngrok" 2>/dev/null || true
sleep 1

# 3. HTTP server lokal
python3 -m http.server "$PORT" --bind 127.0.0.1 >/tmp/dfresto-httpd.log 2>&1 &
echo "[OK] HTTP server  http://127.0.0.1:$PORT"

# 4. Jalankan ngrok tunnel
> "$LOG"
ngrok http "$PORT" --log=stdout >> "$LOG" 2>&1 &
echo "[OK] Menunggu ngrok ready (10 detik)..."
sleep 10

# 5. Ambil URL publik
URL=$(grep -oE 'https://[a-zA-Z0-9_.-]+\.ngrok(-free\.app|-app\.com)' "$LOG" | head -1)
if [ -z "$URL" ]; then
  echo "[ERROR] Gagal dapat URL ngrok. Cek: cat $LOG"
  exit 1
fi

echo ""
echo "============================================"
echo "  Situs lokal : http://127.0.0.1:$PORT"
echo "  Publik      : $URL"
echo "============================================"
echo ""
echo "  APK download: $URL/dfresto.apk"
echo "  Cek update  : $URL/manifest.json"
echo ""
echo "  CATATAN: Di browser HP, pertama kali buka '$URL'"
echo "  lalu klik tombol 'Visit Site' (interstitial ngrok)."
echo "  Setelah itu halaman unduhan D'Fresto akan tampil."
echo ""
echo "  Untuk hentikan: pkill -f ngrok; pkill -f 'http.server $PORT'"
echo ""

# 6. Auto-patch manifest.json download_url
if [ -f manifest.json ]; then
  python3 - <<PY
import json
d=json.load(open('manifest.json'))
d['download_url']='${URL}/dfresto.apk'
open('manifest.json','w').write(json.dumps(d,indent=2)+'\n')
PY
  echo "[OK] manifest.json download_url → $URL/dfresto.apk"
fi

# 7. Verifikasi
for path in "/" "/dfresto.apk" "/manifest.json"; do
  CODE=$(curl -s -o /dev/null -w "%{http_code}" "${URL}${path}")
  echo "  ${path} → HTTP $CODE"
done
echo ""
echo "[OK] Servis aktif. Tekan Ctrl+C untuk berhenti."
wait
