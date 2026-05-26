---
name: web-fuzzing
description: Use this skill for authorized web content discovery, including crawling, historical URL collection, hidden path discovery, directory fuzzing, sensitive file discovery, API endpoint discovery, and parameter discovery.
---

# Web Fuzzing Skill

## Purpose

This skill standardizes safe web content discovery for authorized bug bounty and penetration testing engagements.

It helps the tester crawl applications, collect historical URLs, extract paths and parameters, fuzz hidden directories, identify interesting files, and generate structured output for manual verification.

This skill is designed for discovery and triage, not exploitation.

---

## Safety Rules

Always follow these rules:

- Only test URLs and hosts that are explicitly in scope.
- Do not fuzz third-party assets unless they are clearly included in the authorized scope.
- Use conservative rate limits.
- Do not brute-force credentials.
- Do not attack login, password reset, payment, or destructive workflows unless explicitly authorized.
- Do not run exploit payloads.
- Do not bypass WAF, monitoring, or detection controls.
- Do not use stealth, IP rotation, or evasion techniques.
- Do not generate excessive traffic.
- Do not automatically submit forms that modify server-side state.
- Do not claim a vulnerability exists unless it has been manually verified.
- All results must be treated as discovery data until confirmed by the tester.

---

## Expected Inputs

The user may provide:

- A single URL, for example: `https://app.example.com`
- A file containing URLs, for example: `http_live.txt`
- Scope file
- Wordlist path
- Output directory
- Rate limit
- Fuzzing mode: `quick`, `standard`, `deep`, `api`, or `custom`

If no output directory is provided, use:

```bash
output/web-fuzzing-<host>-<date>
```

---

## Recommended Tools

Use available tools from the local environment.

### HTTP Probing

```text
httpx
curl
```

### Crawling

```text
katana
hakrawler
```

### Historical URL Collection

```text
gau
waybackurls
```

### URL Normalization and Analysis

```text
uro
unfurl
qsreplace
gf
awk
grep
sed
sort
cut
jq
```

### Web Content Fuzzing

```text
ffuf
dirsearch
feroxbuster
gobuster
```

---

## Wordlist Policy

This skill supports SecLists and custom wordlists.

Default SecLists base path:

```bash
/usr/share/wordlists/seclists
```

Recommended web content wordlists:

```bash
/usr/share/wordlists/seclists/Discovery/Web-Content/common.txt
/usr/share/wordlists/seclists/Discovery/Web-Content/directory-list-2.3-small.txt
/usr/share/wordlists/seclists/Discovery/Web-Content/directory-list-2.3-medium.txt
/usr/share/wordlists/seclists/Discovery/Web-Content/raft-small-directories.txt
/usr/share/wordlists/seclists/Discovery/Web-Content/raft-medium-directories.txt
/usr/share/wordlists/seclists/Discovery/Web-Content/raft-small-files.txt
/usr/share/wordlists/seclists/Discovery/Web-Content/raft-medium-files.txt
/usr/share/wordlists/seclists/Discovery/Web-Content/api/api-endpoints.txt
/usr/share/wordlists/seclists/Discovery/Web-Content/burp-parameter-names.txt
```

Recommended API wordlists:

```bash
/usr/share/wordlists/seclists/Discovery/Web-Content/api/api-endpoints.txt
/usr/share/wordlists/seclists/Discovery/Web-Content/graphql.txt
/usr/share/wordlists/seclists/Discovery/Web-Content/swagger.txt
```

Recommended parameter wordlists:

```bash
/usr/share/wordlists/seclists/Discovery/Web-Content/burp-parameter-names.txt
/usr/share/wordlists/seclists/Discovery/Web-Content/raft-small-words.txt
/usr/share/wordlists/seclists/Discovery/Web-Content/raft-medium-words.txt
```

Default behavior:

- Use small wordlists for quick discovery.
- Use medium wordlists for standard discovery.
- Use API-specific wordlists for API targets.
- Use custom wordlists when provided by the user.
- Use large wordlists only when the user explicitly requests deep scanning.
- Avoid password, exploit payload, and web shell wordlists.

Recommended modes:

| Mode | Purpose | Example Wordlist |
|---|---|---|
| quick | Fast initial discovery | `common.txt` |
| standard | Normal path and directory fuzzing | `raft-small-directories.txt` |
| deep | Large authorized scope | `raft-medium-directories.txt` and `raft-medium-files.txt` |
| api | API endpoint discovery | `api-endpoints.txt`, `swagger.txt`, `graphql.txt` |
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
└── web-fuzzing-app/
    ├── raw/
    ├── urls_input.txt
    ├── live_checked.txt
    ├── crawl_urls.txt
    ├── archive_urls.txt
    ├── all_urls.txt
    ├── normalized_urls.txt
    ├── paths.txt
    ├── params.txt
    ├── ffuf_paths.json
    ├── ffuf_files.json
    ├── ffuf_params.json
    ├── interesting_endpoints.txt
    ├── interesting_params.txt
    ├── noise.txt
    ├── notes.md
    └── summary.md
```

### 2. Validate Scope

Before fuzzing:

- Confirm the target URL or input file.
- Check whether a scope file exists.
- Remove out-of-scope hosts.
- Document assumptions in `notes.md`.

If the scope is unclear, only fuzz the exact URL or host provided by the user.

### 3. Check Target Reachability

For a single target:

```bash
httpx -u <url> \
  -status-code \
  -title \
  -tech-detect \
  -o <output_dir>/live_checked.txt
```

For a list of targets:

```bash
httpx -l <input_file> \
  -status-code \
  -title \
  -tech-detect \
  -o <output_dir>/live_checked.txt
```

### 4. Crawl Current Application

Use `katana` when available:

```bash
katana -u <url> \
  -d 3 \
  -silent \
  -jc \
  -kf all \
  -o <output_dir>/crawl_urls.txt
```

Alternative with `hakrawler`:

```bash
hakrawler -url <url> \
  -depth 3 \
  -plain \
  | tee <output_dir>/crawl_urls.txt
```

### 5. Collect Historical URLs

Use `gau` and `waybackurls`:

```bash
gau <domain> | tee <output_dir>/raw/gau.txt
waybackurls <domain> | tee <output_dir>/raw/waybackurls.txt
```

Merge:

```bash
cat <output_dir>/crawl_urls.txt <output_dir>/raw/gau.txt <output_dir>/raw/waybackurls.txt 2>/dev/null \
  | sort -u > <output_dir>/all_urls.txt
```

### 6. Normalize URLs

Use `uro` when available:

```bash
cat <output_dir>/all_urls.txt \
  | uro \
  | sort -u > <output_dir>/normalized_urls.txt
```

Fallback:

```bash
cp <output_dir>/all_urls.txt <output_dir>/normalized_urls.txt
```

### 7. Extract Paths and Parameters

Extract paths:

```bash
cat <output_dir>/normalized_urls.txt \
  | unfurl paths \
  | sed 's#^#/#' \
  | sort -u > <output_dir>/paths.txt
```

Extract parameters:

```bash
cat <output_dir>/normalized_urls.txt \
  | unfurl keys \
  | sort -u > <output_dir>/params.txt
```

### 8. Fuzz Directories and Paths

Example with `ffuf`:

```bash
ffuf -u <url>/FUZZ \
  -w /usr/share/wordlists/seclists/Discovery/Web-Content/raft-small-directories.txt \
  -mc 200,204,301,302,307,308,401,403 \
  -rate 30 \
  -of json \
  -o <output_dir>/ffuf_paths.json
```

Example with `feroxbuster`:

```bash
feroxbuster -u <url> \
  -w /usr/share/wordlists/seclists/Discovery/Web-Content/raft-small-directories.txt \
  --rate-limit 30 \
  --depth 2 \
  --status-codes 200,204,301,302,307,308,401,403 \
  -o <output_dir>/ferox_paths.txt
```

### 9. Fuzz Files

Use file-focused wordlists:

```bash
ffuf -u <url>/FUZZ \
  -w /usr/share/wordlists/seclists/Discovery/Web-Content/raft-small-files.txt \
  -mc 200,204,301,302,307,308,401,403 \
  -rate 30 \
  -of json \
  -o <output_dir>/ffuf_files.json
```

Look for potentially sensitive file patterns:

```text
.env
config
backup
old
bak
zip
tar
gz
sql
log
json
xml
yml
yaml
properties
```

### 10. API Endpoint Discovery

For API targets:

```bash
ffuf -u <url>/FUZZ \
  -w /usr/share/wordlists/seclists/Discovery/Web-Content/api/api-endpoints.txt \
  -mc 200,204,301,302,307,308,400,401,403,405 \
  -rate 30 \
  -of json \
  -o <output_dir>/ffuf_api.json
```

Prioritize manual review for:

```text
/api
/api/v1
/api/v2
/swagger
/swagger-ui
/openapi.json
/graphql
/graphiql
/docs
/redoc
/actuator
/health
/metrics
```

### 11. Parameter Discovery

Use parameters extracted from URLs and SecLists parameter wordlists.

Example:

```bash
ffuf -u '<url>?FUZZ=test' \
  -w /usr/share/wordlists/seclists/Discovery/Web-Content/burp-parameter-names.txt \
  -mc 200,204,301,302,400,401,403,500 \
  -rate 20 \
  -of json \
  -o <output_dir>/ffuf_params.json
```

High-priority parameters for manual review:

```text
url
redirect
next
return
returnUrl
callback
file
path
document
id
user
userId
account
accountId
role
admin
debug
token
key
```

### 12. Identify Interesting Endpoints

Extract interesting endpoints:

```bash
grep -Ei 'admin|debug|internal|config|swagger|openapi|graphql|upload|download|export|import|backup|\.env|\.bak|\.zip|\.sql|actuator|health|metrics' \
  <output_dir>/normalized_urls.txt \
  | sort -u > <output_dir>/interesting_endpoints.txt
```

Extract interesting parameters:

```bash
grep -Ei 'url|redirect|next|return|returnUrl|callback|file|path|document|id|userId|accountId|role|admin|debug|token|key' \
  <output_dir>/params.txt \
  | sort -u > <output_dir>/interesting_params.txt
```

---

## Output Classification

Classify results as:

| Category | Meaning |
|---|---|
| Confirmed | Endpoint, path, or parameter has been verified as existing |
| Needs Manual Verification | Result looks interesting but needs review |
| Likely False Positive | Result may be noise, soft 404, duplicate redirect, or static content |

---

## Manual Verification Checklist

The tester must manually verify:

- Is the endpoint reachable?
- Does it require authentication?
- Does it expose sensitive data?
- Does it behave differently by user role?
- Does the parameter affect file access, URL fetching, redirects, or object lookup?
- Is the behavior reproducible?
- What is the real security impact?
- Is the finding in scope?

---

## Summary Report Format

Generate:

```text
<output_dir>/summary.md
```

Use this structure:

```markdown
# Web Fuzzing Summary

## Target

## Scope

## Methodology

## Tools Used

## Wordlists Used

## Counts
- Crawled URLs:
- Historical URLs:
- Normalized URLs:
- Unique paths:
- Unique parameters:
- Interesting endpoints:
- Interesting parameters:

## Interesting Endpoints

## Interesting Parameters

## API Endpoints

## Sensitive File Candidates

## 401/403 Endpoints

## Likely False Positives

## Manual Verification Items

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
- Do not fuzz out-of-scope hosts.
- Do not run exploit payloads.
- Keep raw output and filtered output separate.
- Prefer repeatable commands and clear file names.
- Always generate a final `summary.md`.
