#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Fast (<60s) unified test & static hygiene suite for rtl9617c-packages.
# Runs identically on local dev hosts and in GitHub Actions.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_UCODE=0
for arg in "$@"; do
	case "$arg" in
	--build-ucode) BUILD_UCODE=1 ;;
	-h|--help)
		echo "Usage: $0 [--build-ucode]"
		echo "  --build-ucode  Clone and build host ucode (fs+math) in a temp dir if not on PATH"
		exit 0
		;;
	*)
		echo "Unknown option: $arg" >&2
		exit 2
		;;
	esac
done

TMPD="$(mktemp -d)"
trap 'rm -rf "$TMPD"' EXIT

UCODE_BIN="${UCODE_BIN:-$(command -v ucode || true)}"
UCODE_SO_ARGS=()
if [ -z "$UCODE_BIN" ] && [ "$BUILD_UCODE" = "1" ]; then
	echo "=== [0/6] Building host ucode (fs + math) ==="
	git clone --depth=1 https://github.com/jow-/ucode.git "$TMPD/ucode"
	cmake -S "$TMPD/ucode" -B "$TMPD/ucode-build" \
		-DFS_SUPPORT=ON -DMATH_SUPPORT=ON \
		-DDEBUG_SUPPORT=OFF -DIO_SUPPORT=OFF -DNETADDR_SUPPORT=OFF \
		-DFFI_SUPPORT=OFF -DUBUS_SUPPORT=OFF -DUCI_SUPPORT=OFF \
		-DRTNL_SUPPORT=OFF -DNL80211_SUPPORT=OFF -DRESOLV_SUPPORT=OFF \
		-DSTRUCT_SUPPORT=OFF -DULOOP_SUPPORT=OFF -DLOG_SUPPORT=OFF \
		-DSOCKET_SUPPORT=OFF -DSERIAL_SUPPORT=OFF -DZLIB_SUPPORT=OFF \
		-DDIGEST_SUPPORT=OFF -DDIGEST_SUPPORT_EXTENDED=OFF
	cmake --build "$TMPD/ucode-build" -j"$(nproc)"
	UCODE_BIN="$TMPD/ucode-build/ucode"
	UCODE_SO_ARGS=(-L "$TMPD/ucode-build/*.so")
fi

echo "=== [1/6] rtl9617c-fxs: H.248 & V.90 HTTP C11 unit tests (ASan + UBSan) & host -Werror compile ==="
make -C "$ROOT/rtl9617c-fxs/rtl9617c-fxs-h248/tests" check
make -C "$ROOT/rtl9617c-fxs/rtl9617c-fxs-v90d/tests" check
gcc -std=gnu11 -O2 -Wall -Wextra -Werror \
	"$ROOT/rtl9617c-fxs/rtl9617c-fxs/tools/fxs-bridge.c" -lm -o "$TMPD/fxs-bridge"
echo "fxs-bridge host compile (-Werror): PASS"

echo "=== [2/6] rtl9617c-pon-control: 4 C unit tests (ASan + UBSan) & 25 Rust OMCI tests ==="
make -C "$ROOT/rtl9617c-pon-control/tests" check
CARGO_TARGET_DIR="$TMPD/cargo-pon" cargo test \
	--manifest-path "$ROOT/rtl9617c-pon-control/omci/Cargo.toml" --locked

echo "=== [3/6] luci-app-rtl9617c-qos (v1 & v2): ucode unit tests ==="
if [ -n "$UCODE_BIN" ]; then
	(cd "$ROOT/luci-app-rtl9617c-qos" && \
		"$UCODE_BIN" "${UCODE_SO_ARGS[@]}" -L "$PWD/root/usr/share/ucode/*.uc" tests/test_qos.uc)
	(cd "$ROOT/luci-app-rtl9617c-qos-v2" && \
		"$UCODE_BIN" "${UCODE_SO_ARGS[@]}" -L "$PWD/root/usr/share/ucode/*.uc" tests/test_qos_v2.uc)
else
	echo "ERROR: ucode not found (set UCODE_BIN=/path/to/ucode or pass --build-ucode)" >&2
	exit 1
fi

echo "=== [4/6] Shell scripts (sh -n) & LuCI JS syntax (node --check) ==="
sh_count=0
while IFS= read -r -d '' f; do
	if head -n 1 "$f" | grep -q '^#!/bin/sh'; then
		sh -n "$f"
		sh_count=$((sh_count + 1))
	fi
done < <(find "$ROOT" -maxdepth 6 -type f \
	! -path '*/.git/*' \
	\( -name '*.sh' -o -path '*/init.d/*' -o -path '*/hotplug.d/*' -o -path '*/uci-defaults/*' -o -path '*/usr/libexec/*' \) \
	-print0)
echo "Shell scripts checked with sh -n: $sh_count (0 errors)"

if command -v node >/dev/null 2>&1; then
	js_count=0
	while IFS= read -r -d '' js; do
		node --check "$js"
		js_count=$((js_count + 1))
	done < <(find "$ROOT" -maxdepth 7 -type f -name '*.js' ! -path '*/.git/*' -print0)
	echo "JS files checked with node --check: $js_count (0 errors)"
else
	echo "node not installed on host; skipping node --check"
fi

echo "=== [5/6] PO translations (msgfmt -c), JSON validity & LuCI CSS dark-mode guard ==="
po_count=0
while IFS= read -r -d '' po; do
	msgfmt -c -o /dev/null "$po"
	po_count=$((po_count + 1))
done < <(find "$ROOT" -maxdepth 5 -type f -name '*.po' ! -path '*/.git/*' -print0)
echo "PO catalogs validated with msgfmt -c: $po_count (0 errors)"

ROOT="$ROOT" python3 - <<'PY'
import glob, json, os, re

root = os.environ["ROOT"]

# 1. Validate all JSON files across all submodules
json_files = [p for p in glob.glob(os.path.join(root, "**", "*.json"), recursive=True) if "/.git/" not in p]
for p in json_files:
    with open(p, encoding="utf-8") as f:
        json.load(f)
print(f"JSON files validated: {len(json_files)} (0 errors)")

# 2. Verify all 6 LuCI CSS files + rtl9617c-cpu.js dark-mode media queries & brace balance
css_files = [
    "rtl9617c-fxs/luci-app-rtl9617c-fxs/htdocs/luci-static/resources/rtl9617c-fxs/fxs.css",
    "luci-app-rtl9617c-pe/htdocs/luci-static/resources/rtl9617c-pe/pe.css",
    "luci-app-rtl9617c-pon/htdocs/luci-static/resources/rtl9617c/status.css",
    "luci-app-rtl9617c-qos-v2/htdocs/luci-static/resources/rtl9617c-qos-v2/common.css",
    "luci-app-rtl9617c-qos/htdocs/luci-static/resources/rtl9617c-qos/common.css",
    "luci-app-fttr/htdocs/luci-static/resources/fttr/common.css",
]
for rel in css_files:
    p = os.path.join(root, rel)
    s = open(p, encoding="utf-8").read()
    assert s.count("{") == s.count("}"), f"Unbalanced braces in {rel}"
    assert 'not([data-argon-mode="light"])' not in s, f"Regressed dark-mode selector in {rel}"
    assert 'html[data-vt-look-theme]:not([data-darkmode="false"])' in s, f"Missing Vantage guard in {rel}"
cpu_js = open(os.path.join(root, "luci-app-rtl9617c-pon/htdocs/luci-static/resources/view/system/rtl9617c-cpu.js"), encoding="utf-8").read()
assert 'not([data-argon-mode="light"])' not in cpu_js, "Regressed dark-mode selector in rtl9617c-cpu.js"
print(f"LuCI CSS dark-mode & brace checks: {len(css_files)} CSS + rtl9617c-cpu.js PASS")

# 3. Verify FXS JS <-> zh_Hans PO parity
js = open(os.path.join(root, "rtl9617c-fxs/luci-app-rtl9617c-fxs/htdocs/luci-static/resources/view/rtl9617c-fxs/dashboard.js"), encoding="utf-8").read()
po = open(os.path.join(root, "rtl9617c-fxs/luci-app-rtl9617c-fxs/po/zh_Hans/rtl9617c-fxs.po"), encoding="utf-8").read()
js_keys = set(re.findall(r"_\('([^']+)'\)", js))
po_keys = {k.replace('\\"', '"') for k in re.findall(r'^msgid "((?:[^"\\]|\\.)+)"', po, re.M)}
missing = sorted(js_keys - po_keys)
assert not missing, f"Missing FXS zh_Hans PO keys: {missing}"
print(f"FXS JS-to-PO parity: {len(js_keys)} keys, 0 missing")
PY

echo "=== [6/6] Binary/artifact hygiene ==="
if [ -e "$ROOT/rtl9617c-pe-offload/firmware/pe-offload.bin" ]; then
	echo "FAIL: prebuilt rtl9617c-pe-offload/firmware/pe-offload.bin must not be committed!" >&2
	exit 1
fi
bad_bins=$(git -C "$ROOT" submodule --quiet foreach 'git ls-files "*.ko" "*.o" "*.apk" "*.ipk"' || true)
if [ -n "$bad_bins" ]; then
	echo "FAIL: tracked build artifacts found in submodules:" >&2
	echo "$bad_bins" >&2
	exit 1
fi
echo "Binary/artifact hygiene: PASS"

echo "=== ALL rtl9617c-packages CI CHECKS PASSED ==="
