#!/usr/bin/env bash
set -euo pipefail

TARGET="${1:-}"
OUT="${2:-}"
MODE="${3:-standard}"
RATE="${4:-30}"
CUSTOM_WORDLIST="${5:-}"

if [ -z "$TARGET" ]; then
  echo "Usage: $0 <url> [output_dir] [mode: quick|standard|deep|api|custom] [rate] [custom_wordlist]"
  exit 1
fi

HOST="$(echo "$TARGET" | sed -E 's#https?://##' | cut -d/ -f1 | tr ':/' '__')"
DATE="$(date +%Y%m%d)"

if [ -z "$OUT" ]; then
  OUT="output/web-fuzzing-${HOST}-${DATE}"
fi

mkdir -p "$OUT/raw"

SECLISTS="/usr/share/wordlists/seclists"

WEB_QUICK="$SECLISTS/Discovery/Web-Content/common.txt"
WEB_STANDARD="$SECLISTS/Discovery/Web-Content/raft-small-directories.txt"
WEB_DEEP="$SECLISTS/Discovery/Web-Content/raft-medium-directories.txt"
WEB_FILES="$SECLISTS/Discovery/Web-Content/raft-small-files.txt"
WEB_FILES_DEEP="$SECLISTS/Discovery/Web-Content/raft-medium-files.txt"
WEB_API="$SECLISTS/Discovery/Web-Content/api/api-endpoints.txt"
WEB_PARAMS="$SECLISTS/Discovery/Web-Content/burp-parameter-names.txt"

case "$MODE" in
  quick)
    WEB_WORDLIST="$WEB_QUICK"
    FILE_WORDLIST="$WEB_FILES"
    ;;
  standard)
    WEB_WORDLIST="$WEB_STANDARD"
    FILE_WORDLIST="$WEB_FILES"
    ;;
  deep)
    WEB_WORDLIST="$WEB_DEEP"
    FILE_WORDLIST="$WEB_FILES_DEEP"
    ;;
  api)
    WEB_WORDLIST="$WEB_API"
    FILE_WORDLIST="$WEB_FILES"
    ;;
  custom)
    if [ -z "$CUSTOM_WORDLIST" ]; then
      echo "[!] custom mode requires a custom wordlist path"
      exit 1
    fi
    WEB_WORDLIST="$CUSTOM_WORDLIST"
    FILE_WORDLIST="$WEB_FILES"
    ;;
  *)
    echo "[!] Unknown mode: $MODE"
    echo "Use: quick, standard, deep, api, or custom"
    exit 1
    ;;
esac

printf "[*] Target: %s\n" "$TARGET"
printf "[*] Host: %s\n" "$HOST"
printf "[*] Output directory: %s\n" "$OUT"
printf "[*] Mode: %s\n" "$MODE"
printf "[*] Rate limit: %s\n" "$RATE"
printf "[*] Web wordlist: %s\n" "$WEB_WORDLIST"
printf "[*] File wordlist: %s\n" "$FILE_WORDLIST"

touch "$OUT/notes.md"
echo "$TARGET" > "$OUT/urls_input.txt"

log_note() {
  echo "$1" >> "$OUT/notes.md"
}

count_lines() {
  local file="$1"
  if [ -f "$file" ]; then
    wc -l < "$file" 2>/dev/null || echo 0
  else
    echo 0
  fi
}

echo "[*] Checking target reachability..."

if command -v httpx >/dev/null 2>&1; then
  httpx -u "$TARGET" \
    -status-code \
    -title \
    -tech-detect \
    -o "$OUT/live_checked.txt" || true
else
  log_note "[!] httpx not found; reachability check skipped"
  touch "$OUT/live_checked.txt"
fi

echo "[*] Crawling current application..."

if command -v katana >/dev/null 2>&1; then
  katana -u "$TARGET" \
    -d 3 \
    -silent \
    -jc \
    -kf all \
    -o "$OUT/crawl_urls.txt" || true
elif command -v hakrawler >/dev/null 2>&1; then
  hakrawler -url "$TARGET" \
    -depth 3 \
    -plain > "$OUT/crawl_urls.txt" || true
else
  log_note "[!] katana/hakrawler not found; crawling skipped"
  touch "$OUT/crawl_urls.txt"
fi

DOMAIN="$HOST"

echo "[*] Collecting historical URLs..."

if command -v gau >/dev/null 2>&1; then
  gau "$DOMAIN" > "$OUT/raw/gau.txt" || true
else
  log_note "[!] gau not found"
  touch "$OUT/raw/gau.txt"
fi

if command -v waybackurls >/dev/null 2>&1; then
  waybackurls "$DOMAIN" > "$OUT/raw/waybackurls.txt" || true
else
  log_note "[!] waybackurls not found"
  touch "$OUT/raw/waybackurls.txt"
fi

cat "$OUT/crawl_urls.txt" "$OUT/raw/gau.txt" "$OUT/raw/waybackurls.txt" 2>/dev/null \
  | sort -u > "$OUT/all_urls.txt"

if command -v uro >/dev/null 2>&1; then
  cat "$OUT/all_urls.txt" \
    | uro \
    | sort -u > "$OUT/normalized_urls.txt"
else
  log_note "[!] uro not found; using all_urls.txt as normalized output"
  cp "$OUT/all_urls.txt" "$OUT/normalized_urls.txt"
fi

echo "[*] Extracting paths and parameters..."

if command -v unfurl >/dev/null 2>&1; then
  cat "$OUT/normalized_urls.txt" \
    | unfurl paths \
    | sed 's#^#/#' \
    | sort -u > "$OUT/paths.txt"

  cat "$OUT/normalized_urls.txt" \
    | unfurl keys \
    | sort -u > "$OUT/params.txt"
else
  log_note "[!] unfurl not found; path and parameter extraction skipped"
  touch "$OUT/paths.txt" "$OUT/params.txt"
fi

echo "[*] Fuzzing directories and paths..."

if [ -f "$WEB_WORDLIST" ] && command -v ffuf >/dev/null 2>&1; then
  ffuf -u "$TARGET/FUZZ" \
    -w "$WEB_WORDLIST" \
    -mc 200,204,301,302,307,308,401,403 \
    -rate "$RATE" \
    -of json \
    -o "$OUT/ffuf_paths.json" || true
else
  log_note "[!] ffuf or web wordlist not available; path fuzzing skipped"
  touch "$OUT/ffuf_paths.json"
fi

echo "[*] Fuzzing files..."

if [ -f "$FILE_WORDLIST" ] && command -v ffuf >/dev/null 2>&1; then
  ffuf -u "$TARGET/FUZZ" \
    -w "$FILE_WORDLIST" \
    -mc 200,204,301,302,307,308,401,403 \
    -rate "$RATE" \
    -of json \
    -o "$OUT/ffuf_files.json" || true
else
  log_note "[!] ffuf or file wordlist not available; file fuzzing skipped"
  touch "$OUT/ffuf_files.json"
fi

echo "[*] Fuzzing parameters..."

if [ -f "$WEB_PARAMS" ] && command -v ffuf >/dev/null 2>&1; then
  ffuf -u "$TARGET?FUZZ=test" \
    -w "$WEB_PARAMS" \
    -mc 200,204,301,302,400,401,403,500 \
    -rate "$RATE" \
    -of json \
    -o "$OUT/ffuf_params.json" || true
else
  log_note "[!] ffuf or parameter wordlist not available; parameter fuzzing skipped"
  touch "$OUT/ffuf_params.json"
fi

echo "[*] Extracting interesting endpoints and parameters..."

grep -Ei 'admin|debug|internal|config|swagger|openapi|graphql|upload|download|export|import|backup|\.env|\.bak|\.zip|\.sql|actuator|health|metrics' \
  "$OUT/normalized_urls.txt" 2>/dev/null \
  | sort -u > "$OUT/interesting_endpoints.txt" || true

grep -Ei 'url|redirect|next|return|returnUrl|callback|file|path|document|id|userId|accountId|role|admin|debug|token|key' \
  "$OUT/params.txt" 2>/dev/null \
  | sort -u > "$OUT/interesting_params.txt" || true

{
  echo "# Web Fuzzing Summary"
  echo
  echo "## Target"
  echo "$TARGET"
  echo
  echo "## Mode"
  echo "$MODE"
  echo
  echo "## Wordlists Used"
  echo "- Web wordlist: $WEB_WORDLIST"
  echo "- File wordlist: $FILE_WORDLIST"
  echo "- Parameter wordlist: $WEB_PARAMS"
  echo
  echo "## Counts"
  echo "- Normalized URLs: $(count_lines "$OUT/normalized_urls.txt")"
  echo "- Unique paths: $(count_lines "$OUT/paths.txt")"
  echo "- Unique parameters: $(count_lines "$OUT/params.txt")"
  echo "- Interesting endpoints: $(count_lines "$OUT/interesting_endpoints.txt")"
  echo "- Interesting parameters: $(count_lines "$OUT/interesting_params.txt")"
  echo
  echo "## Generated Files"
  echo "- live_checked.txt"
  echo "- crawl_urls.txt"
  echo "- normalized_urls.txt"
  echo "- paths.txt"
  echo "- params.txt"
  echo "- ffuf_paths.json"
  echo "- ffuf_files.json"
  echo "- ffuf_params.json"
  echo "- interesting_endpoints.txt"
  echo "- interesting_params.txt"
  echo "- notes.md"
  echo
  echo "## Manual Verification Required"
  echo "Review endpoints, parameters, HTTP status codes, content length, soft 404 behavior, and real security impact manually."
} > "$OUT/summary.md"

echo "[+] Done."
echo "[+] Summary: $OUT/summary.md"
