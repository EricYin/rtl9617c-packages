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
UCODE_BUILD_DIR=""
if [ -z "$UCODE_BIN" ] && [ "$BUILD_UCODE" = "1" ]; then
	echo "=== [0/6] Building pinned host ucode ($UCODE_SHA, fs + math + socket) ==="
	git init -q "$TMPD/ucode"
	git -C "$TMPD/ucode" fetch --depth=1 https://github.com/ucode-lang/ucode.git "$UCODE_SHA"
	git -C "$TMPD/ucode" checkout -q FETCH_HEAD
	cmake -S "$TMPD/ucode" -B "$TMPD/ucode-build" \
		-DFS_SUPPORT=ON -DMATH_SUPPORT=ON -DSOCKET_SUPPORT=ON \
		-DDEBUG_SUPPORT=OFF -DIO_SUPPORT=OFF -DNETADDR_SUPPORT=OFF \
		-DFFI_SUPPORT=OFF -DUBUS_SUPPORT=OFF -DUCI_SUPPORT=OFF \
		-DRTNL_SUPPORT=OFF -DNL80211_SUPPORT=OFF -DRESOLV_SUPPORT=OFF \
		-DSTRUCT_SUPPORT=OFF -DULOOP_SUPPORT=OFF -DLOG_SUPPORT=OFF \
		-DSERIAL_SUPPORT=OFF -DZLIB_SUPPORT=OFF \
		-DDIGEST_SUPPORT=OFF -DDIGEST_SUPPORT_EXTENDED=OFF
	cmake --build "$TMPD/ucode-build" -j"$(nproc)"
	UCODE_BIN="$TMPD/ucode-build/ucode"
	UCODE_BUILD_DIR="$TMPD/ucode-build"
	UCODE_SO_ARGS=(-L "$TMPD/ucode-build/*.so")
fi

echo "=== [1/6] rtl9617c-fxs: H.248, SIP & V.90 HTTP C11 unit tests (ASan + UBSan) & host -Werror compile ==="
make -C "$ROOT/rtl9617c-fxs/rtl9617c-fxs-h248/tests" check
PYTHONDONTWRITEBYTECODE=1 make -C "$ROOT/rtl9617c-fxs/rtl9617c-fxs-sip/tests" check
make -C "$ROOT/rtl9617c-fxs/rtl9617c-fxs-v90d/tests" check
gcc -std=gnu11 -O2 -Wall -Wextra -Werror \
	"$ROOT/rtl9617c-fxs/rtl9617c-fxs/tools/fxs-bridge.c" -lm -o "$TMPD/fxs-bridge"
echo "fxs-bridge host compile (-Werror): PASS"
gcc -std=gnu11 -O2 -Wall -Wextra -Werror \
	"$ROOT/luci-app-rtl9617c-iptv-v2/src/m2u-joiner.c" -o "$TMPD/m2u-joiner"
echo "m2u-joiner host compile (-Werror): PASS"
gcc -std=gnu11 -O2 -Wall -Wextra -Werror \
	"$ROOT/luci-app-rtl9617c-iptv-v2/src/iptv-msd.c" -o "$TMPD/iptv-msd"
echo "iptv-msd host compile (-Werror): PASS"
gcc -std=gnu11 -O2 -Wall -Wextra -Werror \
	"$ROOT/luci-app-rtl9617c-multiwan/src/mwan-tcn.c" -lm -o "$TMPD/mwan-tcn"
"$TMPD/mwan-tcn" selftest
gcc -std=gnu11 -O1 -g -fsanitize=address,undefined -Wall -Wextra -Werror \
	"$ROOT/luci-app-rtl9617c-multiwan/tests/test_mwan_tcn.c" -lm -o "$TMPD/test_mwan_tcn"
"$TMPD/test_mwan_tcn"
echo "mwan-tcn C11 (-Werror + ASan/UBSan): PASS"

echo "=== [2/6] rtl9617c-pon-control: C unit tests (ASan + UBSan) & Rust OMCI tests ==="
make -C "$ROOT/rtl9617c-pon-control/tests" check
CARGO_TARGET_DIR="$TMPD/cargo-pon" cargo test \
	--manifest-path "$ROOT/rtl9617c-pon-control/omci/Cargo.toml" --locked

echo "=== [3/6] ucode unit tests (QoS v1/v2, NAS, Syslog, IPTV, MultiWAN) & full ucode -c compile check ==="
if [ -n "$UCODE_BIN" ]; then
	(cd "$ROOT/luci-app-rtl9617c-qos" && \
		"$UCODE_BIN" "${UCODE_SO_ARGS[@]}" -L "$PWD/root/usr/share/ucode/*.uc" tests/test_qos.uc)
	(cd "$ROOT/luci-app-rtl9617c-qos-v2" && \
		"$UCODE_BIN" "${UCODE_SO_ARGS[@]}" -L "$PWD/root/usr/share/ucode/*.uc" tests/test_qos_v2.uc)
	(cd "$ROOT/luci-app-rtl9617c-qos-v2" && \
		"$UCODE_BIN" "${UCODE_SO_ARGS[@]}" -L "$PWD/root/usr/share/ucode/*.uc" tests/test_nas.uc)
	(cd "$ROOT/luci-app-rtl9617c-qos-v2" && \
		"$UCODE_BIN" "${UCODE_SO_ARGS[@]}" -L "$PWD/root/usr/share/ucode/*.uc" tests/test_syslog.uc "$TMPD/test_syslog_state.json")
	if [ -n "$UCODE_BUILD_DIR" ] && [ -f "$UCODE_BUILD_DIR/socket.so" ]; then
		if command -v curl >/dev/null 2>&1; then
			PYTHONDONTWRITEBYTECODE=1 python3 \
				"$ROOT/luci-app-rtl9617c-qos-v2/tests/test_audit_nas.py" \
				"$UCODE_BIN" "$UCODE_BUILD_DIR"
		fi
		PYTHONDONTWRITEBYTECODE=1 python3 \
			"$ROOT/luci-app-rtl9617c-qos-v2/tests/test_audit_syslog.py" \
			"$UCODE_BUILD_DIR"
	fi
	(cd "$ROOT/luci-app-rtl9617c-iptv-v2" && \
		"$UCODE_BIN" "${UCODE_SO_ARGS[@]}" -L "$PWD/root/usr/share/ucode/*.uc" tests/test_iptv_v2.uc)
	(cd "$ROOT/luci-app-rtl9617c-multiwan" && \
		"$UCODE_BIN" "${UCODE_SO_ARGS[@]}" -L "$PWD/root/usr/share/ucode/*.uc" tests/test_multiwan.uc)

	mkdir -p "$TMPD/ucode-stubs"
	printf 'export function cursor() { return null; }\n' > "$TMPD/ucode-stubs/uci.uc"
	printf 'export function connect() { return null; }\nexport function create() { return null; }\nexport function error() { return ""; }\nexport const AF_INET = 2;\nexport const AF_INET6 = 10;\nexport const SOCK_DGRAM = 2;\n' > "$TMPD/ucode-stubs/socket.uc"

	# Isolate ucode -L search paths per package (nearest parent Makefile, supporting
	# nested multi-package submodules like rtl9617c-fxs/rtl9617c-fxs/) so accidental
	# cross-package imports fail CI instead of being masked globally.
	uc_count=0
	while IFS= read -r -d '' f; do
		rel="${f#"$ROOT"/}"
		pkg_root=""
		dir="$(dirname "$f")"
		while [ "$dir" != "$ROOT" ] && [ "$dir" != "/" ]; do
			if [ -f "$dir/Makefile" ] && grep -qE 'BuildPackage|luci\.mk|rules\.mk' "$dir/Makefile"; then
				pkg_root="$dir"
				break
			fi
			dir="$(dirname "$dir")"
		done
		[ -n "$pkg_root" ] || pkg_root="$ROOT/${rel%%/*}"
		pkg_l_args=("${UCODE_SO_ARGS[@]}" -L "$TMPD/ucode-stubs/*.uc")
		[ -d "$pkg_root/root/usr/share/ucode" ] && pkg_l_args+=(-L "$pkg_root/root/usr/share/ucode/*.uc")
		[ -d "$pkg_root/files/usr/share/ucode" ] && pkg_l_args+=(-L "$pkg_root/files/usr/share/ucode/*.uc")
		if [[ "$f" == */usr/share/ucode/*.uc ]]; then
			"$UCODE_BIN" "${pkg_l_args[@]}" -cmodule -o "$TMPD/uc.out" "$f"
			uc_count=$((uc_count + 1))
		elif [[ "$f" == *.uc ]] || [[ "$f" == */rpcd/ucode/* ]] || head -n 1 "$f" | grep -q '^#!.*ucode'; then
			"$UCODE_BIN" "${pkg_l_args[@]}" -c -o "$TMPD/uc.out" "$f"
			uc_count=$((uc_count + 1))
		fi
	done < <(find "$ROOT" -type f ! -path '*/.git/*' ! -path '*/target/*' -print0 | sort -z)
	if [ "$uc_count" -lt 20 ]; then
		echo "FAIL: expected >= 20 ucode files, only checked $uc_count" >&2
		exit 1
	fi
	echo "ucode files syntax-checked with per-package -L isolation: $uc_count (0 errors)"

	# Guard against forward calls to top-level ucode function declarations (ucode does not hoist functions)
	ROOT="$ROOT" python3 - <<'PY'
import os, re, sys
root = os.environ["ROOT"]
issues = []
checked = 0
for dirpath, dirnames, filenames in os.walk(root):
    dirnames[:] = [d for d in dirnames if d not in (".git", "target")]
    for fn in sorted(filenames):
        p = os.path.join(dirpath, fn)
        is_uc = fn.endswith(".uc") or "/rpcd/ucode/" in p
        if not is_uc:
            try:
                first = open(p, "rb").readline(80)
                is_uc = first.startswith(b"#!") and b"ucode" in first
            except OSError:
                continue
        if not is_uc:
            continue
        checked += 1
        lines = open(p, encoding="utf-8", errors="replace").readlines()
        defs = {}
        for i, l in enumerate(lines, 1):
            m = re.match(r"^(?:export\s+)?function\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(", l)
            if m:
                defs[m.group(1)] = i
        for i, l in enumerate(lines, 1):
            s = l.strip()
            if s.startswith("//") or s.startswith("*") or s.startswith("/*"):
                continue
            code = re.sub(r"'[^']*'|\"[^\"]*\"|`[^`]*`", "''", l)
            for name, dl in defs.items():
                if i < dl and re.search(rf"(?<![.\w]){name}\s*\(", code):
                    issues.append(f"{os.path.relpath(p, root)}:{i}: forward call to {name}() defined on line {dl}")
if issues:
    print("FAIL: ucode top-level forward function reference(s) found:", file=sys.stderr)
    for it in issues:
        print("  " + it, file=sys.stderr)
    sys.exit(1)
print(f"ucode top-level function declaration order guard: {checked} files checked (0 forward calls)")
PY
else
	echo "ERROR: ucode not found (set UCODE_BIN=/path/to/ucode or pass --build-ucode)" >&2
	exit 1
fi

echo "=== [4/6] Shell scripts (sh -n / bash -n), uci-defaults /bin/sh gate & LuCI JS syntax (node --check) ==="
sh_count=0
bash_count=0
while IFS= read -r -d '' f; do
	shebang="$(head -n 1 "$f")"
	if printf '%s\n' "$shebang" | grep -Eq '^#![[:space:]]*(/(usr/)?bin/(env[[:space:]]+)?)bash([[:space:]]|$)'; then
		bash -n "$f"
		bash_count=$((bash_count + 1))
	elif printf '%s\n' "$shebang" | grep -Eq '^#![[:space:]]*(/(usr/)?bin/(env[[:space:]]+)?)(sh|ash|dash)([[:space:]]|$)'; then
		sh -n "$f"
		sh_count=$((sh_count + 1))
	elif [[ "$shebang" != '#!'* ]] && { [[ "$f" == *.sh ]] || [[ "$f" == *.init ]] || [[ "$f" == */init.d/* ]] || [[ "$f" == */hotplug.d/* ]] || [[ "$f" == */udhcpc.user.d/* ]]; }; then
		sh -n "$f"
		sh_count=$((sh_count + 1))
	fi
done < <(find "$ROOT" -type f \
	! -path '*/.git/*' ! -path '*/target/*' \
	\( -name '*.sh' -o -name '*.init' -o -path '*/init.d/*' -o -path '*/hotplug.d/*' -o -path '*/udhcpc.user.d/*' -o -path '*/uci-defaults/*' -o -path '*/usr/libexec/*' -o -path '*/usr/sbin/*' -o -path '*/usr/bin/*' \) \
	-print0)

# OpenWrt's /etc/init.d/boot executes /etc/uci-defaults/* via `( . "./$file" )`
# inside /bin/sh, so non-POSIX/ucode files fail silently and never get removed.
uci_def_count=0
while IFS= read -r -d '' f; do
	if ! head -n 1 "$f" | grep -q '^#!/bin/sh'; then
		echo "FAIL: uci-defaults script must start with #!/bin/sh: ${f#"$ROOT"/}" >&2
		exit 1
	fi
	sh -n "$f"
	uci_def_count=$((uci_def_count + 1))
done < <(find "$ROOT" -type f -path '*/uci-defaults/*' ! -path '*/.git/*' ! -path '*/target/*' -print0)

ROOT="$ROOT" python3 - <<'PY'
import glob, os, re, sys

root = os.environ["ROOT"]
errors = []
checked = 0
for mk in sorted(glob.glob(os.path.join(root, "**", "Makefile"), recursive=True)):
    if "/.git/" in mk or "/target/" in mk:
        continue
    raw_lines = open(mk, encoding="utf-8", errors="replace").read().splitlines()
    logical = []
    buf = ""
    start_ln = 1
    for idx, line in enumerate(raw_lines, 1):
        if not buf:
            start_ln = idx
        if line.rstrip().endswith("\\"):
            buf += line.rstrip()[:-1] + " "
        else:
            logical.append((start_ln, buf + line))
            buf = ""
    if buf:
        logical.append((start_ln, buf))

    mk_dir = os.path.dirname(mk)
    rel_mk = os.path.relpath(mk, root)
    for ln, stmt in logical:
        # Preserve '#' inside recipe lines (starts with tab) while stripping Make comments.
        code = stmt if stmt.startswith("\t") else stmt.split("#", 1)[0]
        if "/etc/uci-defaults" not in code:
            continue
        if re.search(r"\.uc(?:[\"'\s]|$)", code):
            errors.append(f"{rel_mk}:{ln}: installs a .uc file into /etc/uci-defaults/: {code.strip()}")
            continue
        m = re.search(
            r"(?:\$\((?:INSTALL_BIN|INSTALL_DATA|INSTALL_CONF|CP)\)|\$\{(?:INSTALL_BIN|INSTALL_DATA|INSTALL_CONF|CP)\}|install(?:\s+-[a-zA-Z0-9]+)*|cp(?:\s+-[a-zA-Z]+)*)\s+[\"']?(\S+?)[\"']?\s+\S*/etc/uci-defaults(?:/|\s|$)",
            code,
        )
        if m:
            src_tok = m.group(1)
            cand = src_tok
            for prefix in ("$(PKG_BUILD_DIR)/", "$(CURDIR)/", "./"):
                if cand.startswith(prefix):
                    cand = cand[len(prefix):]
            if not cand.startswith("$") and not cand.startswith("/"):
                full_pat = os.path.join(mk_dir, cand)
                paths = sorted(glob.glob(full_pat)) if any(ch in cand for ch in "*?[") else ([full_pat] if os.path.isfile(full_pat) else [])
                for src_path in paths:
                    if not os.path.isfile(src_path):
                        continue
                    checked += 1
                    first = open(src_path, encoding="utf-8", errors="replace").readline()
                    if not first.startswith("#!/bin/sh"):
                        errors.append(f"{rel_mk}:{ln}: uci-defaults source {os.path.relpath(src_path, mk_dir)} does not start with #!/bin/sh")
if checked < 2:
    errors.append(f"expected >= 2 Makefile uci-defaults source checks, only matched {checked}")
if errors:
    print("FAIL: Makefile uci-defaults /bin/sh gate:", file=sys.stderr)
    for e in errors:
        print("  " + e, file=sys.stderr)
    sys.exit(1)
print(f"Makefile uci-defaults /bin/sh gate: {checked} source installs verified (0 errors)")
PY
echo "Shell scripts checked: sh=$sh_count, bash=$bash_count, uci-defaults=$uci_def_count (0 errors)"

if command -v node >/dev/null 2>&1; then
	js_count=0
	while IFS= read -r -d '' js; do
		node --check "$js"
		js_count=$((js_count + 1))
	done < <(find "$ROOT" -type f -name '*.js' ! -path '*/.git/*' ! -path '*/target/*' -print0)
	echo "JS files checked with node --check: $js_count (0 errors)"
	(cd "$ROOT/luci-app-rtl9617c-qos-v2" && node tests/test_syslog_ui.js)
elif [ "${CI:-}" = "true" ]; then
	echo "FAIL: node is required in CI to validate JS syntax" >&2
	exit 1
else
	echo "node not installed on host; skipping node --check (required in CI)"
fi

echo "=== [5/6] PO translations (msgfmt -c), JSON validity, LuCI CSS dark-mode guard & full 7-app JS-to-PO parity ==="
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

# 2. Verify all 7 LuCI CSS files + rtl9617c-cpu.js dark-mode media queries & brace balance
css_files = [
    "rtl9617c-fxs/luci-app-rtl9617c-fxs/htdocs/luci-static/resources/rtl9617c-fxs/fxs.css",
    "luci-app-rtl9617c-pe/htdocs/luci-static/resources/rtl9617c-pe/pe.css",
    "luci-app-rtl9617c-pon/htdocs/luci-static/resources/rtl9617c/status.css",
    "luci-app-rtl9617c-qos-v2/htdocs/luci-static/resources/rtl9617c-qos-v2/common.css",
    "luci-app-rtl9617c-qos/htdocs/luci-static/resources/rtl9617c-qos/common.css",
    "luci-app-fttr/htdocs/luci-static/resources/fttr/common.css",
    "luci-app-rtl9617c-iptv-v2/htdocs/luci-static/resources/rtl9617c-iptv-v2/iptv-v2.css",
    "luci-app-rtl9617c-multiwan/htdocs/luci-static/resources/rtl9617c-multiwan/common.css",
]
for rel in css_files:
    p = os.path.join(root, rel)
    s = open(p, encoding="utf-8").read()
    assert s.count("{") == s.count("}"), f"Unbalanced braces in {rel}"
    assert 'not([data-argon-mode="light"])' not in s, f"Regressed dark-mode selector in {rel}"
    assert 'html[data-vt-look-theme]:not([data-darkmode="false"])' in s, f"Missing Vantage guard in {rel}"
cpu_js = open(os.path.join(root, "luci-app-rtl9617c-pon/htdocs/luci-static/resources/view/system/rtl9617c-cpu.js"), encoding="utf-8").read()
assert 'not([data-argon-mode="light"])' not in cpu_js, "Regressed dark-mode selector in rtl9617c-cpu.js"
assert 'html[data-vt-look-theme]:not([data-darkmode="false"])' in cpu_js, "Missing Vantage guard in rtl9617c-cpu.js"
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
    entries, dups, empty, fuzzy = {}, [], [], []
    cur_id = cur_str = mode = None
    cur_fuzzy = False
    pending_fuzzy = False
    with open(path, encoding="utf-8") as f:
        for raw in f:
            line = raw.strip()
            if line.startswith('#,'):
                flags = [tok.strip() for tok in line[2:].split(',')]
                if 'fuzzy' in flags:
                    pending_fuzzy = True
                continue
            if not line:
                continue
            if line.startswith('#~'):
                pending_fuzzy = False
                continue
            if line.startswith('#'):
                continue
            if line.startswith('msgid '):
                if cur_id is not None and cur_id != "":
                    if cur_id in entries:
                        dups.append(cur_id)
                    entries[cur_id] = cur_str
                    if cur_str == "":
                        empty.append(cur_id)
                    if cur_fuzzy:
                        fuzzy.append(cur_id)
                cur_id = unescape_c_str(line[6:].strip()[1:-1])
                cur_str = ""
                cur_fuzzy = pending_fuzzy
                pending_fuzzy = False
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
            if cur_fuzzy:
                fuzzy.append(cur_id)
    return entries, dups, empty, fuzzy

str_re = re.compile(r"(?<![A-Za-z0-9_$])_\(\s*('(?:\\.|[^'\\])*'|\"(?:\\.|[^\"\\])*\")")
luci_apps = [
    "luci-app-rtl9617c-pon",
    "luci-app-rtl9617c-qos",
    "luci-app-rtl9617c-qos-v2",
    "luci-app-rtl9617c-pe",
    "luci-app-fttr",
    "rtl9617c-fxs/luci-app-rtl9617c-fxs",
    "luci-app-rtl9617c-iptv-v2",
    "luci-app-rtl9617c-multiwan",
]
total_js_keys = 0
total_menu_titles = 0
for app_rel in luci_apps:
    app_dir = os.path.join(root, app_rel)
    js_keys = set()
    for js_path in glob.glob(os.path.join(app_dir, "htdocs", "**", "*.js"), recursive=True):
        txt = open(js_path, encoding="utf-8").read()
        for m in str_re.finditer(txt):
            js_keys.add(unescape_c_str(m.group(1)[1:-1]))
    menu_titles = set()
    for mp in glob.glob(os.path.join(app_dir, "**", "menu.d", "*.json"), recursive=True):
        menu_data = json.load(open(mp, encoding="utf-8"))
        for v in menu_data.values():
            if isinstance(v, dict) and "title" in v:
                menu_titles.add(v["title"])
    po_files = glob.glob(os.path.join(app_dir, "po", "zh_Hans", "*.po"))
    assert po_files, f"No zh_Hans PO file found in {app_rel}"
    for po_path in po_files:
        entries, dups, empty, fuzzy = parse_po(po_path)
        missing = sorted(k for k in (js_keys | menu_titles) if k not in entries)
        assert not missing, f"{app_rel}: missing zh_Hans PO keys/menu titles: {missing[:20]}"
        assert not dups, f"{app_rel}: duplicate PO msgids: {dups[:10]}"
        assert not empty, f"{app_rel}: empty PO msgstrs: {empty[:10]}"
        assert not fuzzy, f"{app_rel}: fuzzy PO entries: {fuzzy[:10]}"
    total_js_keys += len(js_keys)
    total_menu_titles += len(menu_titles)
print(f"LuCI JS+menu-to-PO parity across {len(luci_apps)} apps: {total_js_keys} JS keys + {total_menu_titles} menu titles, 0 missing/dups/empty/fuzzy")

# 4. Guard against LuCI E() raw boolean attrs (checked: false / selected: false / disabled: false set HTML truthy attributes)
bad_bool = []
for guard_app in ("luci-app-rtl9617c-iptv-v2", "luci-app-rtl9617c-multiwan"):
    for js_path in glob.glob(os.path.join(root, guard_app, "htdocs", "**", "*.js"), recursive=True):
        for lineno, line in enumerate(open(js_path, encoding="utf-8"), 1):
            m = re.search(r"['\"](checked|selected|disabled)['\"]\s*:\s*([^,}]+)", line)
            if m:
                expr = m.group(2).strip()
                if ": null" not in expr and expr not in ("null", "'checked'", "'selected'", "'disabled'"):
                    bad_bool.append(f"{os.path.relpath(js_path, root)}:{lineno}: {m.group(0)}")
assert not bad_bool, f"Raw boolean attr passed to LuCI E(): {bad_bool}"
print("LuCI E() boolean-attribute guard (iptv-v2 + multiwan): PASS")

# 5. OpenWrt buildroot & LuCI packaging compatibility gate:
#    - Every package Makefile must contain a scan.mk call signature.
#    - Manual (non-luci.mk) luci-i18n-* packages must set HIDDEN:=1, DEFAULT:=LUCI_LANG_*,
#      non-'+' DEPENDS:=luci-app-*, and install /etc/uci-defaults/luci-i18n-*.
#    - Manual (non-luci.mk) LuCI app packages must define /postinst to flush LuCI cache & reload rpcd.
scan_re = re.compile(r"call (?:Build/DefaultTargets|BuildPackage|BuildContainer|BuildCompose|KernelPackage)")
ow_errs = []
ow_checked = 0
for mk in sorted(glob.glob(os.path.join(root, "**", "Makefile"), recursive=True)):
    if "/.git/" in mk or "/target/" in mk:
        continue
    txt = open(mk, encoding="utf-8", errors="replace").read()
    if "rules.mk" not in txt:
        continue
    ow_checked += 1
    rel_mk = os.path.relpath(mk, root)
    if not scan_re.search(txt):
        ow_errs.append(f"{rel_mk}: missing OpenWrt scan.mk signature (call BuildPackage/KernelPackage)")
    has_luci_mk = "luci.mk" in txt
    if "define Package/luci-i18n-" in txt:
        if "HIDDEN:=1" not in txt:
            ow_errs.append(f"{rel_mk}: manual luci-i18n-* missing HIDDEN:=1")
        if "DEFAULT:=LUCI_LANG_" not in txt:
            ow_errs.append(f"{rel_mk}: manual luci-i18n-* missing DEFAULT:=LUCI_LANG_*")
        if re.search(r"define Package/luci-i18n-[\s\S]*?DEPENDS:=\+luci-app-", txt):
            ow_errs.append(f"{rel_mk}: manual luci-i18n-* must use DEPENDS:=luci-app-* without leading '+'")
        if "luci.languages." not in txt:
            ow_errs.append(f"{rel_mk}: manual luci-i18n-* missing /etc/uci-defaults luci.languages registration")
    if (not has_luci_mk) and ("CATEGORY:=LuCI" in txt) and ("/postinst" not in txt):
        ow_errs.append(f"{rel_mk}: manual LuCI app package missing /postinst (cache flush + rpcd reload)")
assert not ow_errs, "OpenWrt compatibility gate failed:\n  " + "\n  ".join(ow_errs)
print(f"OpenWrt Makefile/LuCI compatibility gate across {ow_checked} package Makefiles: PASS")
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
