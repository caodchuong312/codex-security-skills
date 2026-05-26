#!/usr/bin/env bash
set -euo pipefail

DOMAIN="${1:-}"
OUT="${2:-}"
MODE="${3:-standard}"
RATE="${4:-50}"
CUSTOM_WORDLIST="${5:-}"

if [ -z "$DOMAIN" ]; then
  echo "Usage: $0 <domain> [output_dir] [mode: quick|standard|deep|custom] [rate] [custom_wordlist]"
  exit 1
fi

if [ -z "$OUT" ]; then
  DATE="$(date +%Y%m%d)"
  OUT="output/subdomain-recon-${DOMAIN}-${DATE}"
fi

mkdir -p "$OUT/raw" "$OUT/screenshots"

SECLISTS="/usr/share/wordlists/seclists"
DNS_QUICK="$SECLISTS/Discovery/DNS/subdomains-top1million-5000.txt"
DNS_STANDARD="$SECLISTS/Discovery/DNS/subdomains-top1million-20000.txt"
DNS_DEEP="$SECLISTS/Discovery/DNS/bitquark-subdomains-top100000.txt"

case "$MODE" in
  quick)
    DNS_WORDLIST="$DNS_QUICK"
    ;;
  standard)
    DNS_WORDLIST="$DNS_STANDARD"
    ;;
  deep)
    DNS_WORDLIST="$DNS_DEEP"
    ;;
  custom)
    if [ -z "$CUSTOM_WORDLIST" ]; then
      echo "[!] custom mode requires a custom wordlist path"
      exit 1
    fi
    DNS_WORDLIST="$CUSTOM_WORDLIST"
    ;;
  *)
    echo "[!] Unknown mode: $MODE"
    echo "Use: quick, standard, deep, or custom"
    exit 1
    ;;
esac

printf "[*] Target domain: %s\n" "$DOMAIN"
printf "[*] Output directory: %s\n" "$OUT"
printf "[*] Mode: %s\n" "$MODE"
printf "[*] Rate limit: %s\n" "$RATE"
printf "[*] DNS wordlist: %s\n" "$DNS_WORDLIST"

touch "$OUT/notes.md" "$OUT/wildcard_notes.txt"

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

echo "[*] Running passive enumeration..."

if command -v subfinder >/dev/null 2>&1; then
  subfinder -d "$DOMAIN" -all -silent -o "$OUT/raw/subfinder.txt" || true
else
  log_note "[!] subfinder not found"
  touch "$OUT/raw/subfinder.txt"
fi

if command -v assetfinder >/dev/null 2>&1; then
  assetfinder --subs-only "$DOMAIN" > "$OUT/raw/assetfinder.txt" || true
else
  log_note "[!] assetfinder not found"
  touch "$OUT/raw/assetfinder.txt"
fi

if command -v amass >/dev/null 2>&1; then
  amass enum -passive -d "$DOMAIN" -o "$OUT/raw/amass.txt" || true
else
  log_note "[!] amass not found"
  touch "$OUT/raw/amass.txt"
fi

if command -v findomain >/dev/null 2>&1; then
  findomain -t "$DOMAIN" -q > "$OUT/raw/findomain.txt" || true
else
  log_note "[!] findomain not found"
  touch "$OUT/raw/findomain.txt"
fi

cat "$OUT"/raw/*.txt 2>/dev/null \
  | sed 's/^\*\.//' \
  | tr '[:upper:]' '[:lower:]' \
  | grep -E "([a-zA-Z0-9_-]+\.)+$DOMAIN$" \
  | sort -u > "$OUT/all_subdomains.txt" || true

echo "[*] Passive subdomains: $(count_lines "$OUT/all_subdomains.txt")"

echo "[*] Optional DNS bruteforce..."

if [ -f "$DNS_WORDLIST" ]; then
  if command -v puredns >/dev/null 2>&1 && [ -f "resolvers.txt" ]; then
    puredns bruteforce "$DNS_WORDLIST" "$DOMAIN" \
      -r resolvers.txt \
      -w "$OUT/raw/bruteforce_subdomains.txt" || true
  elif command -v shuffledns >/dev/null 2>&1 && [ -f "resolvers.txt" ]; then
    shuffledns \
      -d "$DOMAIN" \
      -w "$DNS_WORDLIST" \
      -r resolvers.txt \
      -o "$OUT/raw/bruteforce_subdomains.txt" || true
  else
    log_note "[!] puredns/shuffledns or resolvers.txt not available; DNS bruteforce skipped"
    touch "$OUT/raw/bruteforce_subdomains.txt"
  fi
else
  log_note "[!] DNS wordlist not found: $DNS_WORDLIST"
  touch "$OUT/raw/bruteforce_subdomains.txt"
fi

cat "$OUT/all_subdomains.txt" "$OUT/raw/bruteforce_subdomains.txt" 2>/dev/null \
  | sort -u > "$OUT/all_subdomains_merged.txt"

mv "$OUT/all_subdomains_merged.txt" "$OUT/all_subdomains.txt"

echo "[*] Total collected subdomains: $(count_lines "$OUT/all_subdomains.txt")"

echo "[*] Resolving DNS..."

if command -v dnsx >/dev/null 2>&1; then
  dnsx -l "$OUT/all_subdomains.txt" -silent -o "$OUT/resolved.txt" || true
elif command -v puredns >/dev/null 2>&1 && [ -f "resolvers.txt" ]; then
  puredns resolve "$OUT/all_subdomains.txt" \
    -r resolvers.txt \
    -w "$OUT/resolved.txt" || true
else
  log_note "[!] dnsx/puredns not available; using collected subdomains as unresolved fallback"
  cp "$OUT/all_subdomains.txt" "$OUT/resolved.txt"
fi

echo "[*] Resolved hosts: $(count_lines "$OUT/resolved.txt")"

echo "[*] Probing HTTP services..."

if command -v httpx >/dev/null 2>&1; then
  httpx -l "$OUT/resolved.txt" \
    -title \
    -status-code \
    -tech-detect \
    -web-server \
    -follow-redirects \
    -rate-limit "$RATE" \
    -o "$OUT/http_tech.txt" || true

  awk '{print $1}' "$OUT/http_tech.txt" 2>/dev/null \
    | sort -u > "$OUT/http_live.txt"
else
  log_note "[!] httpx not found; HTTP probing skipped"
  touch "$OUT/http_tech.txt" "$OUT/http_live.txt"
fi

echo "[*] Live HTTP services: $(count_lines "$OUT/http_live.txt")"

grep -Ei 'admin|dev|test|stage|staging|uat|preprod|internal|api|old|backup|debug|portal|sso|auth|vpn' \
  "$OUT/http_live.txt" 2>/dev/null \
  | sort -u > "$OUT/interesting_hosts.txt" || true

{
  echo "# Subdomain Recon Summary"
  echo
  echo "## Target"
  echo "$DOMAIN"
  echo
  echo "## Mode"
  echo "$MODE"
  echo
  echo "## Wordlists Used"
  echo "- DNS: $DNS_WORDLIST"
  echo
  echo "## Counts"
  echo "- Total collected subdomains: $(count_lines "$OUT/all_subdomains.txt")"
  echo "- Resolved hosts: $(count_lines "$OUT/resolved.txt")"
  echo "- Live HTTP services: $(count_lines "$OUT/http_live.txt")"
  echo "- Interesting hosts: $(count_lines "$OUT/interesting_hosts.txt")"
  echo
  echo "## Generated Files"
  echo "- all_subdomains.txt"
  echo "- resolved.txt"
  echo "- http_live.txt"
  echo "- http_tech.txt"
  echo "- interesting_hosts.txt"
  echo "- notes.md"
  echo
  echo "## Manual Verification Required"
  echo "Review interesting hosts, wildcard behavior, and technologies manually."
} > "$OUT/summary.md"

echo "[+] Done."
echo "[+] Summary: $OUT/summary.md"
