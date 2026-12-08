#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-only
# Fast (<60s) unified test & static hygiene suite for rtl9617c-packages.
# Runs identically on local dev hosts and in GitHub Actions.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
UCODE_SHA="dcfb42fce160eba72cb351875cf3380d6c00270e"
BUILD_UCODE=0
for arg in "$@"; do
	case "$arg" in
	--build-ucode) BUILD_UCODE=1 ;;
	-h|--help)
		echo "Usage: $0 [--build-ucode]"
		echo "  --build-ucode  Clone pinned ucode ($UCODE_SHA) and build host ucode (fs+math) if not on PATH"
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
	echo "=== [0/6] Building pinned host ucode ($UCODE_SHA, fs + math) ==="
	git init -q "$TMPD/ucode"
	git -C "$TMPD/ucode" fetch --depth=1 https://github.com/jow-/ucode.git "$UCODE_SHA"
	git -C "$TMPD/ucode" checkout -q FETCH_HEAD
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

echo "=== [2/6] rtl9617c-pon-control: C unit tests (ASan + UBSan) & Rust OMCI tests ==="
make -C "$ROOT/rtl9617c-pon-control/tests" check
CARGO_TARGET_DIR="$TMPD/cargo-pon" cargo test \
	--manifest-path "$ROOT/rtl9617c-pon-control/omci/Cargo.toml" --locked

echo "=== [3/6] ucode unit tests (QoS v1/v2) & full ucode -c compile check across all feed packages ==="
if [ -n "$UCODE_BIN" ]; then
	(cd "$ROOT/luci-app-rtl9617c-qos" && \
		"$UCODE_BIN" "${UCODE_SO_ARGS[@]}" -L "$PWD/root/usr/share/ucode/*.uc" tests/test_qos.uc)
	(cd "$ROOT/luci-app-rtl9617c-qos-v2" && \
		"$UCODE_BIN" "${UCODE_SO_ARGS[@]}" -L "$PWD/root/usr/share/ucode/*.uc" tests/test_qos_v2.uc)

	mkdir -p "$TMPD/ucode-stubs"
	printf 'export function cursor() { return null; }\n' > "$TMPD/ucode-stubs/uci.uc"

	UCODE_L_ARGS=(
		"${UCODE_SO_ARGS[@]}"
		-L "$TMPD/ucode-stubs/*.uc"
		-L "$ROOT/luci-app-rtl9617c-pon/root/usr/share/ucode/*.uc"
		-L "$ROOT/luci-app-rtl9617c-qos/root/usr/share/ucode/*.uc"
		-L "$ROOT/luci-app-rtl9617c-qos-v2/root/usr/share/ucode/*.uc"
		-L "$ROOT/rtl9617c-pe-offload/files/usr/share/ucode/*.uc"
	)

	uc_count=0
	while IFS= read -r -d '' f; do
		if [[ "$f" == */usr/share/ucode/*.uc ]]; then
			"$UCODE_BIN" "${UCODE_L_ARGS[@]}" -cmodule -o "$TMPD/uc.out" "$f"
			uc_count=$((uc_count + 1))
		elif [[ "$f" == *.uc ]] || [[ "$f" == */rpcd/ucode/* ]] || head -n 1 "$f" | grep -q '^#!.*ucode'; then
			"$UCODE_BIN" "${UCODE_L_ARGS[@]}" -c -o "$TMPD/uc.out" "$f"
			uc_count=$((uc_count + 1))
		fi
	done < <(find "$ROOT" -type f ! -path '*/.git/*' ! -path '*/target/*' -print0 | sort -z)
	if [ "$uc_count" -lt 20 ]; then
		echo "FAIL: expected >= 20 ucode files, only checked $uc_count" >&2
		exit 1
	fi
	echo "ucode files syntax-checked with ucode -c: $uc_count (0 errors)"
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
done < <(find "$ROOT" -type f \
	! -path '*/.git/*' ! -path '*/target/*' \
	\( -name '*.sh' -o -path '*/init.d/*' -o -path '*/hotplug.d/*' -o -path '*/uci-defaults/*' -o -path '*/usr/libexec/*' -o -path '*/usr/sbin/*' -o -path '*/usr/bin/*' \) \
	-print0)
echo "Shell scripts checked with sh -n: $sh_count (0 errors)"

if command -v node >/dev/null 2>&1; then
	js_count=0
	while IFS= read -r -d '' js; do
		node --check "$js"
		js_count=$((js_count + 1))
	done < <(find "$ROOT" -type f -name '*.js' ! -path '*/.git/*' ! -path '*/target/*' -print0)
	echo "JS files checked with node --check: $js_count (0 errors)"
elif [ "${CI:-}" = "true" ]; then
	echo "FAIL: node is required in CI to validate JS syntax" >&2
	exit 1
else
	echo "node not installed on host; skipping node --check (required in CI)"
fi

echo "=== [5/6] PO translations (msgfmt -c), JSON validity, LuCI CSS dark-mode guard & full 6-app JS-to-PO parity ==="
po_count=0
while IFS= read -r -d '' po; do
	msgfmt -c -o /dev/null "$po"
	po_count=$((po_count + 1))
done < <(find "$ROOT" -type f -name '*.po' ! -path '*/.git/*' ! -path '*/target/*' -print0)
echo "PO catalogs validated with msgfmt -c: $po_count (0 errors)"

ROOT="$ROOT" python3 - <<'PY'
import glob, json, os, re

root = os.environ["ROOT"]

# 1. Validate all JSON files across all submodules (excluding git & Rust target dirs)
json_files = [
    p for p in glob.glob(os.path.join(root, "**", "*.json"), recursive=True)
    if "/.git/" not in p and "/target/" not in p
]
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

# 3. Verify JS <-> zh_Hans PO parity across ALL 6 LuCI apps (0 missing, 0 duplicate msgids, 0 empty msgstrs)
def unescape_c_str(s):
    out, i, n = [], 0, len(s)
    while i < n:
        if s[i] == '\\' and i + 1 < n:
            c = s[i + 1]
            if c == 'u' and i + 5 < n:
                out.append(chr(int(s[i + 2:i + 6], 16)))
                i += 6
                continue
            out.append({'n': '\n', 't': '\t', 'r': '\r', '"': '"', "'": "'", '\\': '\\'}.get(c, c))
            i += 2
        else:
            out.append(s[i])
            i += 1
    return ''.join(out)

def parse_po(path):
    entries, dups, empty = {}, [], []
    cur_id = cur_str = mode = None
    with open(path, encoding="utf-8") as f:
        for raw in f:
            line = raw.strip()
            if not line or line.startswith('#'):
                continue
            if line.startswith('msgid '):
                if cur_id is not None and cur_id != "":
                    if cur_id in entries:
                        dups.append(cur_id)
                    entries[cur_id] = cur_str
                    if cur_str == "":
                        empty.append(cur_id)
                cur_id = unescape_c_str(line[6:].strip()[1:-1])
                cur_str = ""
                mode = 'id'
            elif line.startswith('msgstr '):
                cur_str = unescape_c_str(line[7:].strip()[1:-1])
                mode = 'str'
            elif line.startswith('"'):
                val = unescape_c_str(line[1:-1])
                if mode == 'id':
                    cur_id += val
                elif mode == 'str':
                    cur_str += val
        if cur_id is not None and cur_id != "":
            if cur_id in entries:
                dups.append(cur_id)
            entries[cur_id] = cur_str
            if cur_str == "":
                empty.append(cur_id)
    return entries, dups, empty

str_re = re.compile(r"(?<![A-Za-z0-9_$])_\(\s*('(?:\\.|[^'\\])*'|\"(?:\\.|[^\"\\])*\")")
luci_apps = [
    "luci-app-rtl9617c-pon",
    "luci-app-rtl9617c-qos",
    "luci-app-rtl9617c-qos-v2",
    "luci-app-rtl9617c-pe",
    "luci-app-fttr",
    "rtl9617c-fxs/luci-app-rtl9617c-fxs",
]
total_js_keys = 0
for app_rel in luci_apps:
    app_dir = os.path.join(root, app_rel)
    js_keys = set()
    for js_path in glob.glob(os.path.join(app_dir, "htdocs", "**", "*.js"), recursive=True):
        txt = open(js_path, encoding="utf-8").read()
        for m in str_re.finditer(txt):
            js_keys.add(unescape_c_str(m.group(1)[1:-1]))
    po_files = glob.glob(os.path.join(app_dir, "po", "zh_Hans", "*.po"))
    assert po_files, f"No zh_Hans PO file found in {app_rel}"
    for po_path in po_files:
        entries, dups, empty = parse_po(po_path)
        missing = sorted(k for k in js_keys if k not in entries)
        assert not missing, f"{app_rel}: missing zh_Hans PO keys: {missing[:20]}"
        assert not dups, f"{app_rel}: duplicate PO msgids: {dups[:10]}"
        assert not empty, f"{app_rel}: empty PO msgstrs: {empty[:10]}"
    total_js_keys += len(js_keys)
print(f"LuCI JS-to-PO parity across {len(luci_apps)} apps: {total_js_keys} JS keys, 0 missing/dups/empty")
PY

echo "=== [6/6] Binary/artifact hygiene ==="
if [ -e "$ROOT/rtl9617c-pe-offload/firmware/pe-offload.bin" ]; then
	echo "FAIL: prebuilt rtl9617c-pe-offload/firmware/pe-offload.bin must not be committed!" >&2
	exit 1
fi
bad_bins_root=$(git -C "$ROOT" ls-files "*.ko" "*.o" "*.apk" "*.ipk" "*.bin" "*.elf" "*.so" "*.a" "*.lmo" "*.out")
bad_bins_sub=$(git -C "$ROOT" submodule --quiet foreach 'git ls-files "*.ko" "*.o" "*.apk" "*.ipk" "*.bin" "*.elf" "*.so" "*.a" "*.lmo" "*.out"')
if [ -n "$bad_bins_root" ] || [ -n "$bad_bins_sub" ]; then
	echo "FAIL: tracked build artifacts found:" >&2
	[ -n "$bad_bins_root" ] && echo "$bad_bins_root" >&2
	[ -n "$bad_bins_sub" ] && echo "$bad_bins_sub" >&2
	exit 1
fi
echo "Binary/artifact hygiene: PASS"

echo "=== ALL rtl9617c-packages CI CHECKS PASSED ==="
