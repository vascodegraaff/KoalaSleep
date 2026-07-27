#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

failed=0
forbidden_families='AvenirNext|Anton-|Figtree|Manrope|Newsreader|PlusJakarta|Barlow|Anybody|DMSans|InstrumentSans|Karla|Sora|Alegreya|Overpass|Rubik|MonaSans|MuliKoala|Outfit|SplineSans|RedHat|UbuntuSans|Asap'

if rg -n \
    -U \
    --glob '*.swift' \
    --glob '!**/KoalaTypography.swift' \
    '\.font\(\s*\.(system|custom|largeTitle|title|title2|title3|headline|body|callout|subheadline|footnote|caption|caption2)|\bFont\.(system|custom)|\.fontDesign\(|\.fontWeight\(' \
    Koala; then
    echo "Direct or legacy SwiftUI font construction found."
    failed=1
fi

if rg -n "$forbidden_families" KoalaSleep.xcodeproj/project.pbxproj; then
    echo "A legacy font family is still bundled by the app target."
    failed=1
fi

if rg -n \
    --glob '*.swift' \
    --glob '!**/KoalaTypography.swift' \
    "$forbidden_families" \
    Koala; then
    echo "A legacy font family is still referenced by app code."
    failed=1
fi

actual_fonts="$(
    plutil -extract UIAppFonts json -o - Koala/Info.plist \
        | jq -r '.[]' \
        | sort
)"
expected_fonts="$(
    printf '%s\n' \
        'BricolageGrotesqueKoala-ExtraBold.ttf' \
        'WorkSansKoala-Regular.ttf' \
        'WorkSansKoala-SemiBold.ttf' \
        | sort
)"
if [[ "$actual_fonts" != "$expected_fonts" ]]; then
    echo "UIAppFonts must contain only Bricolage Grotesque and Work Sans."
    failed=1
fi

if (( failed != 0 )); then
    exit 1
fi

echo "Koala typography audit passed."
