#!/usr/bin/env bash
# Build the Makepad kumkaj-site (wasm) + static shell (privacy, terms, OG)
# and deploy ONE tree to Firebase Hosting → kumkaj.com.
#
# One-time: npm i -g firebase-tools && firebase login
# The Firebase project is the default in sites/kumkaj/.firebaserc, and only
# that: the script reads it and always passes it to firebase.
# Domain: Firebase Console → Hosting → add kumkaj.com
#
#   ./sites/kumkaj/scripts/deploy-firebase.sh
#   ./sites/kumkaj/scripts/deploy-firebase.sh --dry-run
#   ./sites/kumkaj/scripts/deploy-firebase.sh --i-approve-firebase-deploy  # owner-approved upload
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
SITE="$ROOT/sites/kumkaj"
OUT="$SITE/public"
WASM_PKG="$ROOT/target/makepad-wasm-app/release/kumkaj-site"
DRY=0

# This site's own Firebase project: the default in .firebaserc, read here and
# always passed to firebase. Without --project the CLI uses whatever
# `firebase use` last set for this folder — on 2026-11-21 that was a sibling
# site's project on four of the five Kumkaj sites.
PROJECT="$(sed -n 's/.*"default"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$SITE/.firebaserc" 2>/dev/null | head -1)"
if [[ -z "$PROJECT" ]]; then
  echo "error: no default project in ${SITE#"$ROOT"/}/.firebaserc" >&2
  exit 1
fi
if [[ -n "${FIREBASE_PROJECT:-}" && "$FIREBASE_PROJECT" != "$PROJECT" ]]; then
  echo "error: FIREBASE_PROJECT=$FIREBASE_PROJECT is not this site's project ($PROJECT)" >&2
  exit 1
fi

for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY=1 ;;
    --i-approve-firebase-deploy) ;;  # handled by require_firebase_deploy_approval
    -h|--help)
      sed -n '2,16p' "$0"
      exit 0
      ;;
    *)
      echo "Unknown arg: $arg" >&2
      exit 1
      ;;
  esac
done

# Dev = complete local, deploy = complete production: refuse to deploy if the local/production
# switch is broken (scripts/check-dev-prod-split.sh — static, no network; also run on --dry-run).
"$ROOT/scripts/check-dev-prod-split.sh"


# Firebase Hosting uploads burn quota — require owner approval (docs/WEBSITES.md).
# shellcheck source=../../../scripts/require-firebase-deploy-approval.sh
source "$ROOT/scripts/require-firebase-deploy-approval.sh"
require_firebase_deploy_approval "$DRY" "$@"


export PATH="${HOME}/.local/bin:${PATH}"

if [[ ! -d "$ROOT/vendor/makepad/widgets" ]]; then
  echo "error: vendor/makepad missing — run ./scripts/setup-makepad.sh" >&2
  exit 1
fi
if ! command -v firebase >/dev/null 2>&1; then
  echo "error: firebase CLI not found (npm i -g firebase-tools)" >&2
  exit 1
fi

echo "1/4 Bundle Firebase Auth → static/js/firebase-init.js"
(
  cd "$SITE"
  if [[ ! -d node_modules/firebase ]]; then
    npm install
  fi
  npm run build
)
if [[ ! -f "$SITE/static/js/firebase-init.js" ]]; then
  echo "error: missing $SITE/static/js/firebase-init.js" >&2
  exit 1
fi

echo "2/4 Build Makepad wasm (kumkaj-site, release, --no-threads)"
(
  cd "$ROOT"
  # -Z trim-paths: panic locations and file!() say /rustc/<hash>/library/…,
  # /cargo/registry/<id>/<crate>-<version>/… or a workspace-relative path,
  # never $HOME/.rustup or $HOME/.cargo (cargo-makepad sets RUSTFLAGS itself;
  # arguments after `build` reach cargo as they are).
  cargo run -q --manifest-path vendor/makepad-full/tools/cargo_makepad/Cargo.toml -- \
    wasm --no-threads --strip --brotli build -p kumkaj-site --release \
    -Z trim-paths --config 'profile.release.trim-paths="object"'
)

if [[ ! -f "$WASM_PKG/index.html" || ! -f "$WASM_PKG/kumkaj-site.wasm" ]]; then
  echo "error: wasm package incomplete at $WASM_PKG" >&2
  exit 1
fi

echo "3/4 Stage Firebase public/ = wasm package + static shell"
rm -rf "$OUT"
mkdir -p "$OUT"
# cargo-makepad writes a .br twin beside every file; Firebase Hosting
# compresses on its own and never serves those.
rsync -a --delete --exclude='*.br' "$WASM_PKG/" "$OUT/"
rsync -a "$SITE/static/" "$OUT/"
# Language packs (site i18n): the wasm and site-i18n.js fetch /i18n/<code>.tsv.
mkdir -p "$OUT/i18n"
cp "$SITE"/translations/*.tsv "$OUT/i18n/"
"$SITE/scripts/patch-web-shell.sh" "$OUT/index.html"
# §06 WordChips cover the full app catalogue — WorldFonts script faces required.
if ! bash "$ROOT/scripts/check-language-parity.sh"; then
  echo "error: language parity failed — fix apps before deploying kumkaj.com" >&2
  exit 1
fi
for noto in \
  NotoSans-Regular.ttf \
  NotoSansDevanagari-Regular.ttf \
  NotoSansGujarati-Regular.ttf \
  NotoSansTamil-Regular.ttf \
  NotoSansBengali-Regular.ttf \
  NotoSansTelugu-Regular.ttf \
  NotoSansKannada-Regular.ttf \
  NotoSansMalayalam-Regular.ttf \
  NotoSansGurmukhi-Regular.ttf \
  NotoSansOriya-Regular.ttf \
  NotoSansArabic-Regular.ttf \
  NotoSansHebrew-Regular.ttf \
  NotoSansThai-Regular.ttf \
  NotoSansSinhala-Regular.ttf \
  NotoSansMyanmar-Regular.ttf \
  NotoSansKhmer-Regular.ttf \
  NotoSansLao-Regular.ttf \
  NotoSansTibetan-Regular.ttf \
  NotoSansEthiopic-Regular.ttf \
  NotoSansThaana-Regular.ttf \
  NotoSansGeorgian-Regular.ttf \
  NotoSansArmenian-Regular.ttf \
  NotoSansMeeteiMayek-Regular.ttf \
  NotoSansOlChiki-Regular.ttf \
  CatalogueCJK.ttf \
  CatalogueHangul.ttf
do
  if [[ ! -f "$SITE/resources/fonts/$noto" ]]; then
    echo "error: missing $SITE/resources/fonts/$noto (catalogue WordChips need WorldFont)" >&2
    echo "copy from apps/khaynjo/resources/fonts/ — do not strip while chips remain" >&2
    exit 1
  fi
done
# Fonts: only the characters this site draws (the repo keeps them whole).
"$SITE/scripts/subset-fonts.sh" "$OUT"

PRIVACY_MD="$ROOT/sites/kumkaj/PRIVACY.md"
PRIVACY_TMPL="$SITE/privacy-template.html"
if [[ ! -f "$PRIVACY_MD" ]]; then
  echo "error: missing $PRIVACY_MD" >&2
  exit 1
fi
if ! command -v pandoc >/dev/null 2>&1; then
  echo "error: pandoc required to present privacy at /privacy" >&2
  exit 1
fi
PREVIEW="$SITE/static/media/link-preview.jpg"
if [[ ! -f "$PREVIEW" ]]; then
  echo "error: missing sites/kumkaj/static/media/link-preview.jpg — run sites/kumkaj/scripts/make-link-preview.sh" >&2
  exit 1
fi
PREVIEW_V="$(sha256sum "$PREVIEW" | cut -c1-10)"
PREVIEW_URL="https://kumkaj.com/media/link-preview.jpg?v=$PREVIEW_V"
mkdir -p "$OUT/privacy"
pandoc "$PRIVACY_MD" \
  -f markdown \
  -t html5 \
  --template="$PRIVACY_TMPL" \
  --metadata title="Privacy — Kumkaj" \
  -V lang=en \
  -V preview_v="$PREVIEW_V" \
  -o "$OUT/privacy/index.html"
cp "$PRIVACY_MD" "$OUT/privacy.md"
echo "Presented /privacy from $PRIVACY_MD"

# Cancellation — additional to Gotigin; same present pattern as privacy.
CANCELLATION_MD="$ROOT/sites/kumkaj/CANCELLATION.md"
CANCELLATION_TMPL="$SITE/cancellation-template.html"
if [[ ! -f "$CANCELLATION_MD" ]]; then
  echo "error: missing $CANCELLATION_MD" >&2
  exit 1
fi
if [[ ! -f "$CANCELLATION_TMPL" ]]; then
  echo "error: missing $CANCELLATION_TMPL" >&2
  exit 1
fi
mkdir -p "$OUT/cancellation"
pandoc "$CANCELLATION_MD" \
  -f markdown \
  -t html5 \
  --template="$CANCELLATION_TMPL" \
  --metadata title="Cancellation — Kumkaj" \
  -V lang=en \
  -V preview_v="$PREVIEW_V" \
  -o "$OUT/cancellation/index.html"
cp "$CANCELLATION_MD" "$OUT/cancellation.md"
echo "Presented /cancellation from $CANCELLATION_MD"


# Cache-bust og/twitter image on secondary shells (same sha10 as home).
for secondary in privacy terms cancellation account shop; do
  f="$OUT/$secondary/index.html"
  [[ -f "$f" ]] || continue
  sed -i -E "s#(https://kumkaj\.com/media/link-preview\.jpg)(\?v=[0-9a-f]+)?\"#\1?v=$PREVIEW_V\"#g" "$f"
done


if [[ ! -f "$OUT/privacy/index.html" ]]; then
  echo "error: privacy page missing after pandoc" >&2
  exit 1
fi
if [[ ! -f "$OUT/cancellation/index.html" ]]; then
  echo "error: cancellation page missing after pandoc" >&2
  exit 1
fi
if [[ ! -f "$OUT/terms/index.html" ]]; then
  echo "error: missing $OUT/terms/index.html" >&2
  exit 1
fi

BUILD_ID="$(date -u +%Y%m%d%H%M%S)-$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo local)"
# /shop and /account load the same chrome scripts and styles as the home page
# (lang-nav.js, site-i18n.js, shop.css). Version them with the build id like
# the home page does, so a returning visitor never runs a cached script
# against new HTML (firebase.json keeps /js and /css for 5 minutes).
for secondary in shop account; do
  f="$OUT/$secondary/index.html"
  [[ -f "$f" ]] || continue
  sed -i -E 's#((src|href)="/(js|css)/[A-Za-z0-9._-]+\.(js|css))"#\1?v='"$BUILD_ID"'"#g' "$f"
done
INDEX="$OUT/index.html"
TMP="$OUT/index.html.tmp"
# Title, description and link-preview tags live in shell/head.html (one copy
# for deploy and preview). Crawlers and chat apps read this HTML only — they
# never run the wasm.
# PREVIEW_URL already set above (sha10 of link-preview.jpg).
HEAD_INJECT="$(sed -e "s|__BUILD_ID__|$BUILD_ID|g" -e "s|__PREVIEW_URL__|$PREVIEW_URL|g" "$SITE/shell/head.html")"
BODY_INJECT='        <link rel="stylesheet" href="./css/auth-nav.css?v='"$BUILD_ID"'">
        <script src="./js/lang-nav.js?v='"$BUILD_ID"'" defer></script>
        <script src="./js/auth-nav.js?v='"$BUILD_ID"'" defer></script>
        <noscript><p>Kumkaj — business operating systems by Gotigin. <a href="/privacy">Privacy</a> · <a href="/terms">Terms</a> · <a href="/cancellation">Cancellation</a></p></noscript>
    </body>'
# Optional Analytics bundle if the owner added client/firebase-init.js later.
if [[ -f "$OUT/js/firebase-init.js" ]]; then
  BODY_INJECT='        <script src="./js/firebase-init.js?v='"$BUILD_ID"'" defer></script>
'"$BODY_INJECT"
fi
awk -v head="$HEAD_INJECT" -v body="$BODY_INJECT" -v bid="$BUILD_ID" '
  BEGIN { done_title=0; done_body=0 }
  /<title>kumkaj-site<\/title>/ && !done_title {
    print head
    done_title=1
    next
  }
  {
    gsub(/\.\/makepad_platform\/web_gl\.js/, "./makepad_platform/web_gl.js?v=" bid)
    gsub(/\.\/kumkaj-site\.wasm/, "./kumkaj-site.wasm?v=" bid)
  }
  /<\/body>/ && !done_body {
    print body
    done_body=1
    next
  }
  { print }
  END {
    if (!done_title) exit 2
    if (!done_body) exit 3
  }
' "$INDEX" > "$TMP"
mv "$TMP" "$INDEX"
printf '%s\n' "$BUILD_ID" > "$OUT/build-id.txt"
echo "Patched $INDEX (title/OG + noscript + cache-bust v=$BUILD_ID)"

echo "4/4 firebase deploy --only hosting → $PROJECT"
FB_ARGS=(deploy --only hosting --project "$PROJECT")
(
  cd "$SITE"
  if [[ "$DRY" -eq 1 ]]; then
    firebase "${FB_ARGS[@]}" --dry-run
  else
    firebase "${FB_ARGS[@]}"
  fi
)

echo "Done → https://kumkaj.com/ (Makepad wasm + /privacy /terms)"
