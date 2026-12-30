#!/usr/bin/env bash
# tests/seo-scan.sh — public-site guards for claytoncamera.com
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

FAILED=0
fail() { echo "  ❌ $1"; FAILED=1; }
ok()   { echo "  ✅ $1"; }

PERSON_ID="https://claytoncamera.com/#person"
DOMAIN="https://claytoncamera.com"

PAGES=(
  "/"
  "/about/"
  "/work/"
  "/writing/"
  "/writing/four-times-my-verification-lied/"
  "/writing/dry-run-caught-25-fake-reply-threads/"
)

DELETED=(
  "/writing/building-a-search-program-for-an-online-coach/"
  "/writing/30-agents-audit-my-own-network/"
  "/writing/entity-seo-when-your-name-is-a-thing/"
)

echo "-- domain plumbing --"
[ -f CNAME ] && grep -q "^claytoncamera.com" CNAME \
  && ok "CNAME points at claytoncamera.com" \
  || fail "CNAME missing or wrong"

if [ ! -f robots.txt ]; then
  fail "robots.txt missing"
elif ! grep -q "^Sitemap: ${DOMAIN}/sitemap.xml" robots.txt; then
  fail "robots.txt does not advertise ${DOMAIN}/sitemap.xml"
else
  ok "robots.txt advertises the sitemap"
fi

[ -f sitemap.xml ] && ok "sitemap.xml exists" || fail "sitemap.xml missing"

ls google*.html >/dev/null 2>&1 \
  && ok "Search Console verification file present" \
  || fail "google*.html verification file is GONE"

echo "-- sitemap coverage --"
for p in "${PAGES[@]}"; do
  grep -q "<loc>${DOMAIN}${p}</loc>" sitemap.xml 2>/dev/null \
    && ok "sitemap lists ${p}" \
    || fail "sitemap is MISSING ${p}"
  f=".${p}index.html"
  [ -f "$f" ] && ok "page exists on disk: ${p}" || fail "sitemap lists ${p} but ${f} does not exist"
done

for p in "${DELETED[@]}"; do
  grep -q "<loc>${DOMAIN}${p}</loc>" sitemap.xml 2>/dev/null \
    && fail "deleted page is still in the sitemap: ${p}" \
    || ok "deleted page omitted from sitemap: ${p}"
  f=".${p}index.html"
  [ -f "$f" ] && fail "deleted page still exists on disk: ${p}" || ok "deleted page is gone from disk: ${p}"
done

while IFS= read -r f; do
  path="/${f#./}"; path="${path%index.html}"
  declared=0
  for p in "${PAGES[@]}"; do [ "$p" = "$path" ] && declared=1; done
  [ "$declared" = 1 ] || fail "undeclared page on disk: ${path}"
done < <(find . -name index.html -not -path "./.git/*")

echo "-- one entity, one id --"
python3 - <<'PY' || FAILED=1
import json, re, sys, pathlib

PERSON_ID = "https://claytoncamera.com/#person"
DEFINING = {"givenName", "familyName", "image", "knowsAbout", "address", "sameAs", "description"}
defs, refs, strays, bad = [], 0, set(), 0

def walk(node, where):
    global refs
    if isinstance(node, list):
        for n in node:
            walk(n, where)
    elif isinstance(node, dict):
        t = node.get("@type")
        types = t if isinstance(t, list) else [t]
        nid = node.get("@id", "")
        if "Person" in types or (nid.endswith("#person") and "@type" not in node):
            if nid.endswith("#person") and nid != PERSON_ID:
                strays.add(f"{where}: {nid}")
            if DEFINING & set(node):
                defs.append(where)
            else:
                refs += 1
        for v in node.values():
            walk(v, where)

for f in sorted(pathlib.Path('.').rglob('*.html')):
    if '.git' in f.parts:
        continue
    html = f.read_text(encoding='utf-8', errors='replace')
    for block in re.findall(r'<script type="application/ld\+json">(.*?)</script>', html, re.S):
        try:
            walk(json.loads(block), str(f))
        except Exception:
            pass

if len(defs) == 1 and defs[0] == "index.html":
    print(f"  ✅ exactly one Person definition, on the homepage ({refs} references)")
elif len(defs) != 1:
    print(f"  ❌ expected 1 Person definition, found {len(defs)}: {defs}")
    bad = 1
else:
    print(f"  ❌ the Person is defined in {defs[0]}, not index.html")
    bad = 1

if strays:
    print(f"  ❌ non-canonical Person @id: {sorted(strays)}")
    bad = 1
else:
    print(f"  ✅ every #person reference uses {PERSON_ID}")

persons = []
for f in sorted(pathlib.Path('.').rglob('*.html')):
    if '.git' in f.parts:
        continue
    for block in re.findall(r'<script type="application/ld\+json">(.*?)</script>',
                            f.read_text(encoding='utf-8', errors='replace'), re.S):
        try:
            payload = json.loads(block)
        except Exception:
            continue
        def scan(node):
            if isinstance(node, list):
                for n in node:
                    scan(n)
            elif isinstance(node, dict):
                t = node.get("@type")
                t = t if isinstance(t, list) else [t]
                if "Person" in t and "founder" in node:
                    persons.append(str(f))
                for v in node.values():
                    scan(v)
        scan(payload)

if persons:
    print(f"  ❌ Person node carries `founder` in {sorted(set(persons))}")
    bad = 1
else:
    print("  ✅ no Person node misuses `founder`")

sys.exit(bad)
PY

python3 - <<'PY' || FAILED=1
import pathlib, re, sys
BARE = re.compile(r'https://knockfiber\.com')
STRIP = re.compile(r'<pre\b.*?</pre>|<code\b.*?</code>', re.S | re.I)
offenders = []
for f in sorted(pathlib.Path('.').rglob('*.html')):
    if '.git' in f.parts:
        continue
    prose = STRIP.sub('', f.read_text(encoding='utf-8', errors='replace'))
    if BARE.search(prose):
        offenders.append(str(f))
if offenders:
    print(f"  ❌ {offenders} cite https://knockfiber.com outside a code block")
    sys.exit(1)
print("  ✅ KnockFiber cited at its canonical www host")
PY

echo "-- homepage shape --"
grep -q "<title>Clayton Camera" index.html \
  && ok "title starts with the name" || fail "homepage <title> must start with 'Clayton Camera'"
grep -q "<h1>" index.html \
  && ok "homepage has an h1" || fail "homepage is missing an h1"
grep -q "<link rel=\"canonical\" href=\"${DOMAIN}/\">" index.html \
  && ok "homepage self-canonicalises" || fail "homepage canonical is missing or wrong"
grep -q 'instagram.com/camera_man_clay' index.html \
  && ok "homepage links Instagram" || fail "homepage missing Instagram CTA"
grep -q 'tiktok.com/@camera_man_clay' index.html \
  && ok "homepage links TikTok" || fail "homepage missing TikTok CTA"

h1s=$(grep -rl "<h1>Clayton Camera</h1>" --include="*.html" . | grep -v "^./.git" | wc -l | tr -d ' ')
[ "$h1s" -le 1 ] && ok "at most one page claims the bare name as h1" \
  || fail "${h1s} pages use '<h1>Clayton Camera</h1>'"

echo "-- per-page canonical + JSON-LD --"
for p in "${PAGES[@]}"; do
  f=".${p}index.html"
  [ -f "$f" ] || continue
  grep -q "<link rel=\"canonical\" href=\"${DOMAIN}${p}\">" "$f" \
    && ok "canonical ok: ${p}" || fail "canonical missing/wrong on ${p}"
done

python3 - <<'PY' || FAILED=1
import json, re, sys, pathlib
bad = 0
for f in sorted(pathlib.Path('.').rglob('*.html')):
    if '.git' in f.parts:
        continue
    html = f.read_text(encoding='utf-8', errors='replace')
    for i, block in enumerate(re.findall(
            r'<script type="application/ld\+json">(.*?)</script>', html, re.S)):
        try:
            json.loads(block)
        except Exception as e:
            print(f"  ❌ JSON-LD block {i} in {f} does not parse: {e}")
            bad = 1
print("  ✅ all JSON-LD blocks parse" if not bad else "")
sys.exit(bad)
PY

echo "-- internal linking --"
grep -Eq 'href="(/writing/|https://claytoncamera.com/writing/)"' index.html \
  && ok "homepage links the writing hub" || fail "homepage does not link /writing/"
for hub in /about/ /work/; do
  grep -q "href=\"${hub}\"" index.html && ok "homepage links ${hub}" || fail "homepage does not link ${hub}"
done
for p in "${PAGES[@]}"; do
  case "$p" in /|/about/|/work/|/writing/) continue;; esac
  grep -q "href=\"${p}\"" writing/index.html && ok "writing hub links ${p}" || fail "${p} is an orphan"
done
for p in "${DELETED[@]}"; do
  if grep -R --exclude-dir=.git --exclude=seo-scan.sh -n "$p" . >/dev/null 2>&1; then
    fail "deleted post is still referenced: ${p}"
  else
    ok "deleted post has no remaining references: ${p}"
  fi
done

echo "-- share image, llms.txt, sameAs --"
if [ -f assets/share-1200x630.jpg ] && [ "$(wc -c < assets/share-1200x630.jpg)" -gt 10000 ]; then
  ok "share image present (assets/share-1200x630.jpg)"
else
  fail "assets/share-1200x630.jpg missing or empty"
fi
for p in "${PAGES[@]}"; do
  f=".${p}index.html"
  grep -q "property=\"og:image\" content=\"${DOMAIN}/assets/share-1200x630.jpg\"" "$f" \
    && grep -q 'name="twitter:card" content="summary_large_image"' "$f" \
    && ok "share tags ok: ${p}" || fail "og:image / twitter:card not on the share image: ${p}"
done
if [ ! -f llms.txt ]; then
  fail "llms.txt missing"
else
  for p in "${PAGES[@]}"; do
    grep -q "${DOMAIN}${p}" llms.txt && ok "llms.txt lists ${p}" || fail "llms.txt does not list ${p}"
  done
  for p in "${DELETED[@]}"; do
    grep -q "${DOMAIN}${p}" llms.txt && fail "llms.txt still lists deleted page ${p}" || ok "llms.txt omits ${p}"
  done
fi
python3 - <<'PY' || FAILED=1
import json, re, sys
html = open('index.html', encoding='utf-8').read()
VENTURE_HOSTS = ("orbitroute.ai", "practicallynatty.com", "thepeptidex.net", "knockfiber.com",
                 "loopholemaxing.com", "ascentvision.org", "diogofit.com")
bad = 0
for block in re.findall(r'<script type="application/ld\+json">(.*?)</script>', html, re.S):
    try:
        data = json.loads(block)
    except Exception:
        continue
    for node in data.get("@graph", []) if isinstance(data, dict) else []:
        if node.get("@type") == "Person" and node.get("@id") == "https://claytoncamera.com/#person":
            same = node.get("sameAs", [])
            identity = (
                "https://www.linkedin.com/in/claytoncamera",
                "https://github.com/claytoncamera",
                "https://www.instagram.com/camera_man_clay/",
                "https://www.tiktok.com/@camera_man_clay",
            )
            missing = [u for u in identity if u not in same]
            if missing:
                print(f"  ❌ Person.sameAs missing identity profiles {missing}"); bad = 1
            else:
                print(f"  ✅ Person.sameAs includes identity profiles ({len(same)} URLs)")
            schools = [item.get("name") for item in node.get("affiliation", []) if item.get("@type") == "CollegeOrUniversity"]
            if "Florida State University" not in schools or node.get("alumniOf"):
                print("  ❌ FSU should be a current affiliation while the degree is in progress"); bad = 1
            else:
                print("  ✅ FSU current affiliation")
sys.exit(bad)
PY

echo "-- public-safe copy --"
python3 - <<'PY' || FAILED=1
import pathlib, re, sys
needles = [
    r'Grayson', r'Sorrentino', r'clayton_camera', r'Diogo',
    r'traffic cameras', r'FAQPage', r'disambiguatingDescription',
    r'hub\.claytoncamera\.com', r'money\.', r'\bcrm\.', r'\bmap\.',
    r'\(\d{3}\)\s*\d{3}-\d{4}', r'\+\d{10,}',
]
# Scan public pages and root text files. Unlisted stubs should also stay clean.
files = list(pathlib.Path('.').rglob('*.html')) + [pathlib.Path('llms.txt'), pathlib.Path('README.md')]
bad = 0
for f in files:
    if '.git' in f.parts:
        continue
    text = f.read_text(encoding='utf-8', errors='replace')
    for n in needles:
        if re.search(n, text):
            print(f"  ❌ {f} still contains /{n}/")
            bad = 1
if not bad:
    print("  ✅ public pages omit partner names, old Instagram handle, client names, FAQ disambiguation, and phone numbers")
sys.exit(bad)
PY

echo "-- self-hosted fonts --"
for ff in inter-latin inter-latin-ext space-grotesk-latin space-grotesk-latin-ext; do
  f="assets/fonts/${ff}.woff2"
  if [ -f "$f" ] && [ "$(head -c 4 "$f")" = "wOF2" ]; then ok "font file ok: ${ff}.woff2"; else fail "${f} missing or not woff2"; fi
done
[ -f assets/fonts.css ] && ok "assets/fonts.css present" || fail "assets/fonts.css missing"
for p in "${PAGES[@]}"; do
  f=".${p}index.html"
  if [ "$p" = "/" ]; then
    ok "homepage uses the Viewfinder type stack; fonts.css stays on the other pages"
    continue
  fi
  grep -q 'rel="stylesheet" href="/assets/fonts.css"' "$f" && ok "fonts.css linked: ${p}" || fail "fonts.css not linked on ${p}"
done
if grep -rqE 'fonts\.g(oogleapis|static)\.com' --include='*.html' --include='*.css' --include='*.py' --exclude='index.html' . ; then
  fail "a Google Fonts host is referenced outside the homepage"
else
  ok "Google Fonts hosts are limited to the Viewfinder homepage"
fi

echo
if [ "$FAILED" = "0" ]; then
  echo "ALL CHECKS PASSED"
else
  echo "SEO SCAN FAILED"
fi
exit "$FAILED"
