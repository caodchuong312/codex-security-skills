---
name: subdomain-recon
description: Use this skill for authorized subdomain reconnaissance, including passive enumeration, DNS bruteforce with SecLists, DNS resolving, wildcard handling, HTTP probing, technology detection, screenshotting, and safe exposure discovery.
---

# Subdomain Recon Skill

## Purpose

This skill standardizes subdomain reconnaissance for authorized bug bounty and penetration testing engagements.

It helps the tester collect subdomains, resolve DNS records, identify live HTTP services, detect technologies, and generate structured output for further manual security testing.

This skill must only be used on targets that are explicitly authorized and in scope.

---

## Safety Rules

Always follow these rules:

- Only test domains that are explicitly in scope.
- Do not scan third-party assets unless they are clearly included in the authorized scope.
- Prefer passive reconnaissance before active discovery.
- Use conservative rate limits.
- Do not perform credential brute force.
- Do not run exploit payloads.
- Do not bypass WAF, monitoring, or detection controls.
- Do not use stealth, IP rotation, or evasion techniques.
- Do not generate excessive traffic.
- Do not claim a vulnerability exists unless it has been manually verified.
- All results must be treated as discovery data until confirmed by the tester.

---

## Expected Inputs

The user may provide:

- Root domain, for example: `example.com`
- Scope file, for example: `scope.txt`
- Output directory
- Resolver file, for example: `resolvers.txt`
- Rate limit
- Recon mode: `quick`, `standard`, `deep`, or `custom`
- Custom DNS wordlist path

If no output directory is provided, use:

```bash
output/subdomain-recon-<domain>-<date>
```

---

## Recommended Tools

Use available tools from the local environment.

### Passive Subdomain Enumeration

Preferred tools:

```text
subfinder
assetfinder
amass
findomain
github-subdomains
```

### DNS Resolving and Wildcard Handling

Preferred tools:

```text
dnsx
puredns
shuffledns
massdns
```

### HTTP Probing

Preferred tools:

```text
httpx
httprobe
curl
```

### Fingerprinting

Preferred tools:

```text
httpx -tech-detect
whatweb
wappalyzer
nuclei safe detection templates only
```

### Screenshots

Preferred tools:

```text
gowitness
aquatone
eyewitness
```

### Data Processing

Preferred tools:

```text
awk
grep
sed
sort
comm
cut
tee
jq
```

---

## Wordlist Policy

This skill supports SecLists and custom wordlists.

Default SecLists base path:

```bash
/usr/share/wordlists/seclists
```

Recommended DNS wordlists:

```bash
/usr/share/wordlists/seclists/Discovery/DNS/subdomains-top1million-5000.txt
/usr/share/wordlists/seclists/Discovery/DNS/subdomains-top1million-20000.txt
/usr/share/wordlists/seclists/Discovery/DNS/bitquark-subdomains-top100000.txt
/usr/share/wordlists/seclists/Discovery/DNS/deepmagic.com-prefixes-top500.txt
/usr/share/wordlists/seclists/Discovery/DNS/namelist.txt
```

Default behavior:

- Use small wordlists for quick recon.
- Use medium wordlists for standard recon.
- Use large wordlists only when the user explicitly requests deep scanning.
- Use custom wordlists when provided by the user.
- Do not use password, payload, web shell, or exploit wordlists for this skill.

Recommended modes:

| Mode | Purpose | Example Wordlist |
|---|---|---|
| quick | Fast initial discovery | `subdomains-top1million-5000.txt` |
| standard | Normal assessment | `subdomains-top1million-20000.txt` |
| deep | Large authorized scope | `bitquark-subdomains-top100000.txt` |
| custom | Target-specific discovery | User-provided wordlist |

---

## Workflow

### 1. Prepare Workspace

Create the output directory and standard files:

```bash
mkdir -p <output_dir>
touch <output_dir>/notes.md
touch <output_dir>/summary.md
```

Expected output structure:

```text
output/
└── subdomain-recon-example/
    ├── raw/
    ├── all_subdomains.txt
    ├── resolved.txt
    ├── wildcard_notes.txt
    ├── http_live.txt
    ├── http_tech.txt
    ├── interesting_hosts.txt
    ├── screenshots/
    ├── nuclei-safe.txt
    ├── notes.md
    └── summary.md
```

### 2. Validate Scope

Before running commands:

- Confirm the root domain.
- Check whether a scope file exists.
- Exclude clearly out-of-scope domains.
- Document assumptions in `notes.md`.

If the scope is unclear, do not expand testing beyond the provided domain or URLs.

### 3. Passive Subdomain Enumeration

Run available passive tools.

Example:

```bash
subfinder -d <domain> -all -silent -o <output_dir>/raw/subfinder.txt
assetfinder --subs-only <domain> | tee <output_dir>/raw/assetfinder.txt
amass enum -passive -d <domain> -o <output_dir>/raw/amass.txt
findomain -t <domain> -q | tee <output_dir>/raw/findomain.txt
```

Merge results:

```bash
cat <output_dir>/raw/*.txt 2>/dev/null \
  | sed 's/^\*\.//' \
  | tr '[:upper:]' '[:lower:]' \
  | grep -E "([a-zA-Z0-9_-]+\.)+<domain>$" \
  | sort -u > <output_dir>/all_subdomains.txt
```

### 4. Optional DNS Bruteforce

Only run DNS bruteforce when the scope allows it.

Example with `puredns`:

```bash
puredns bruteforce \
  /usr/share/wordlists/seclists/Discovery/DNS/subdomains-top1million-20000.txt \
  <domain> \
  -r resolvers.txt \
  -w <output_dir>/raw/bruteforce_subdomains.txt
```

Example with `shuffledns`:

```bash
shuffledns \
  -d <domain> \
  -w /usr/share/wordlists/seclists/Discovery/DNS/subdomains-top1million-20000.txt \
  -r resolvers.txt \
  -o <output_dir>/raw/bruteforce_subdomains.txt
```

Merge bruteforce output:

```bash
cat <output_dir>/all_subdomains.txt <output_dir>/raw/bruteforce_subdomains.txt 2>/dev/null \
  | sort -u > <output_dir>/all_subdomains_merged.txt

mv <output_dir>/all_subdomains_merged.txt <output_dir>/all_subdomains.txt
```

### 5. DNS Resolving

Use `dnsx` when available:

```bash
dnsx -l <output_dir>/all_subdomains.txt \
  -silent \
  -resp \
  -o <output_dir>/resolved.txt
```

Alternative with `puredns`:

```bash
puredns resolve <output_dir>/all_subdomains.txt \
  -r resolvers.txt \
  -w <output_dir>/resolved.txt
```

### 6. Wildcard DNS Handling

Check for wildcard DNS behavior.

Document wildcard behavior in:

```text
<output_dir>/wildcard_notes.txt
```

If wildcard behavior is detected:

- Do not trust all resolved results blindly.
- Compare random subdomains.
- Use resolver tools that support wildcard filtering.
- Mark affected results as requiring manual review.

### 7. HTTP Probing

Probe live HTTP and HTTPS services:

```bash
httpx -l <output_dir>/resolved.txt \
  -title \
  -status-code \
  -tech-detect \
  -web-server \
  -follow-redirects \
  -rate-limit 50 \
  -o <output_dir>/http_tech.txt
```

Extract live URLs:

```bash
awk '{print $1}' <output_dir>/http_tech.txt \
  | sort -u > <output_dir>/http_live.txt
```

### 8. Identify Interesting Hosts

Look for potentially interesting hostnames:

```bash
grep -Ei 'admin|dev|test|stage|staging|uat|preprod|internal|api|old|backup|debug|portal|sso|auth|vpn' \
  <output_dir>/http_live.txt \
  | sort -u > <output_dir>/interesting_hosts.txt
```

### 9. Screenshot Live Hosts

If `gowitness` is available:

```bash
gowitness scan file \
  -f <output_dir>/http_live.txt \
  --screenshot-path <output_dir>/screenshots/
```

Screenshots are for visual triage only.

### 10. Safe Exposure Detection

Use only safe detection templates.

Example:

```bash
nuclei -l <output_dir>/http_live.txt \
  -severity info,low \
  -tags tech,exposure,misconfig \
  -o <output_dir>/nuclei-safe.txt
```

Do not run exploit-heavy or intrusive templates automatically.

---

## Output Classification

Classify results as:

| Category | Meaning |
|---|---|
| Confirmed | Host or service has been verified as reachable |
| Needs Manual Verification | Host looks interesting but needs review |
| Likely False Positive | Result may be caused by wildcard DNS, soft behavior, or noise |

---

## Summary Report Format

Generate:

```text
<output_dir>/summary.md
```

Use this structure:

```markdown
# Subdomain Recon Summary

## Target

## Scope

## Methodology

## Tools Used

## Wordlists Used

## Counts
- Total collected subdomains:
- Total resolved subdomains:
- Total live HTTP services:
- Interesting hosts:

## Interesting Hosts

## Technologies Observed

## Wildcard DNS Notes

## Screenshots

## Safe Detection Results

## Limitations

## Recommended Next Steps

## Generated Files
```

---

## Important Behavior

When using this skill:

- Do not fabricate results.
- If a tool is missing, report it clearly.
- If a command fails, explain the likely reason.
- Do not continue scanning if the target appears out of scope.
- Keep raw output and filtered output separate.
- Prefer repeatable commands and clear file names.
- Always generate a final `summary.md`.
