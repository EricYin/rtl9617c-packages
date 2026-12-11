// SPDX-License-Identifier: GPL-2.0-or-later
// Core ucode engine for RTL9617C IPTV v2 Fusion (L2/L3 HW + HTTP Unicast + PE 0-CPU M2U).
'use strict';

import { access, lsdir, popen, readfile, stat, writefile } from 'fs';

export const FE_DEBUG_DIR       = '/sys/kernel/debug/4f4300000.ethernet';
export const PE_SYS_ROOT        = '/sys/kernel/rtl9617c_pe';
export const MCAST_HW_PARAM     = '/sys/module/rtl9617c_ni/parameters/mcast_hw';
export const STATE_DIR          = '/var/run/rtl9617c-iptv-v2';
export const MSD_STATUS_FILE    = '/var/run/rtl9617c-iptv-msd/status.json';
export const MSD_FCC_PORT_RANGE = '32000-52063';
export const M2U_CLS_SLOT_BASE  = 80;
export const M2U_CLS_SLOT_COUNT = 16; /* wan slots 80..95; never touches 0..15 or QoS 111 */
export const M2U_RULE_MAX       = 16;
export const PE_FEAT_M2U_BIT    = 5;
export const PE_FEAT_M2U_MASK   = (1 << PE_FEAT_M2U_BIT);

const PROTO_MAP = {
	'1': 'ICMP', '2': 'IGMP', '6': 'TCP', '17': 'UDP',
	'47': 'GRE', '50': 'ESP', '58': 'ICMPv6', '103': 'PIM'
};

export function as_list(v) {
	if (type(v) == 'array')
		return v;
	if (type(v) == 'string' && v != '')
		return [v];
	return [];
}

function read_trim(path) {
	let s = readfile(path);
	return s != null ? trim(s) : null;
}

function write_line(path, val) {
	let n = writefile(path, sprintf('%s\n', val));
	return n != null && n > 0;
}

export function is_proc_running(name) {
	let dirs = lsdir('/proc') || [];
	for (let d in dirs) {
		if (!match(d, /^[0-9]+$/))
			continue;
		let comm = read_trim('/proc/' + d + '/comm');
		if (comm == name)
			return true;
		let cmdline = readfile('/proc/' + d + '/cmdline');
		if (cmdline && index(cmdline, '/' + name + '\0') >= 0)
			return true;
	}
	return false;
}

export function present_lan_ports() {
	let ports = [];
	for (let p in ['lan1', 'lan2', 'lan3', 'lan4']) {
		if (access('/sys/class/net/' + p, 'r'))
			push(ports, p);
	}
	return ports;
}

export function parse_wan_vid(dev) {
	let m = match('' + (dev || ''), /^pon0\.([0-9]+)$/);
	return m ? +m[1] : null;
}

export function valid_vid(val) {
	let s = trim('' + (val ?? ''));
	if (!match(s, /^[0-9]+$/))
		return null;
	let n = +s;
	return (n >= 1 && n <= 4094) ? n : null;
}

export function valid_pcp(val) {
	let s = trim('' + (val ?? ''));
	if (s == '')
		return '';
	if (!match(s, /^[0-7]$/))
		return null;
	return s;
}

export function valid_query_interval(val) {
	let s = trim('' + (val ?? ''));
	if (s == '')
		return '';
	if (!match(s, /^[0-9]+$/))
		return null;
	let n = +s;
	return (n >= 11 && n <= 31744) ? ('' + n) : null;
}

export function valid_ipv4(val) {
	let s = trim('' + (val ?? ''));
	let m = match(s, /^([0-9]+)\.([0-9]+)\.([0-9]+)\.([0-9]+)$/);
	if (!m)
		return null;
	let octs = [];
	for (let i = 1; i <= 4; i++) {
		if (length(m[i]) > 3 || (length(m[i]) > 1 && substr(m[i], 0, 1) == '0'))
			return null;
		let v = +m[i];
		if (v < 0 || v > 255)
			return null;
		push(octs, v);
	}
	return octs;
}

export function valid_mcast_ipv4(val) {
	let octs = valid_ipv4(val);
	if (!octs)
		return false;
	return octs[0] >= 224 && octs[0] <= 239;
}

export function valid_unicast_ipv4(val) {
	let octs = valid_ipv4(val);
	if (!octs)
		return false;
	if (octs[0] == 0 || octs[0] >= 224)
		return false;
	if (octs[0] == 255 && octs[1] == 255 && octs[2] == 255 && octs[3] == 255)
		return false;
	return true;
}

export function valid_ipv4_cidr(val) {
	let s = trim('' + (val ?? ''));
	let m = match(s, /^([0-9.]+)\/([0-9]+)$/);
	if (!m)
		return false;
	if (!valid_ipv4(m[1]))
		return false;
	let plen = +m[2];
	return plen >= 1 && plen <= 32;
}

export function valid_port(val, allow_zero) {
	let s = trim('' + (val ?? ''));
	if (!match(s, /^[0-9]{1,5}$/))
		return null;
	let n = +s;
	let lo = allow_zero ? 0 : 1;
	return (n >= lo && n <= 65535) ? n : null;
}

export function valid_port_range(val) {
	let s = trim('' + (val ?? ''));
	if (s == '')
		return '';
	let m = match(s, /^([0-9]{1,5})(-([0-9]{1,5}))?$/);
	if (!m)
		return null;
	let a = +m[1];
	let b = m[3] != null ? +m[3] : a;
	if (a < 1024 || b > 65535 || a > b)
		return null;
	return m[3] != null ? sprintf('%d-%d', a, b) : sprintf('%d', a);
}

export function valid_mac(val) {
	let s = lc(trim('' + (val ?? '')));
	if (!match(s, /^[0-9a-f]{2}:[0-9a-f]{2}:[0-9a-f]{2}:[0-9a-f]{2}:[0-9a-f]{2}:[0-9a-f]{2}$/))
		return null;
	if (s == '00:00:00:00:00:00')
		return null;
	return s;
}

export function valid_http_path(val, fallback) {
	let s = trim('' + (val ?? ''));
	if (s == '')
		return fallback || '';
	if (!match(s, /^\/[A-Za-z0-9_./-]{0,63}$/))
		return null;
	return s;
}

export function valid_token(val) {
	let s = trim('' + (val ?? ''));
	if (s == '')
		return '';
	if (length(s) > 128 || !match(s, /^[A-Za-z0-9_.-]+$/))
		return null;
	return s;
}

export function valid_m3u_url(val) {
	let s = trim('' + (val ?? ''));
	if (s == '')
		return '';
	if (length(s) > 512)
		return null;
	if (!match(s, /^(https?|file):\/\/[^\s"'<>`]+$/))
		return null;
	return s;
}

export function clamp_int(v, lo, hi, def) {
	let s = trim('' + (v ?? ''));
	if (!match(s, /^-?[0-9]+$/))
		return def;
	let n = +s;
	if (n < lo)
		return lo;
	if (n > hi)
		return hi;
	return n;
}

/* ==================== RFC 1321 MD5 & DHCP Option 60 / 61 / 121 Helpers ==================== */

const MD5_S = [
	7, 12, 17, 22,  7, 12, 17, 22,  7, 12, 17, 22,  7, 12, 17, 22,
	5,  9, 14, 20,  5,  9, 14, 20,  5,  9, 14, 20,  5,  9, 14, 20,
	4, 11, 16, 23,  4, 11, 16, 23,  4, 11, 16, 23,  4, 11, 16, 23,
	6, 10, 15, 21,  6, 10, 15, 21,  6, 10, 15, 21,  6, 10, 15, 21
];

const MD5_K = [
	0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee, 0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
	0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be, 0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
	0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa, 0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
	0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed, 0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
	0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c, 0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
	0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05, 0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
	0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039, 0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
	0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1, 0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391
];

function u32(x) {
	return x & 0xffffffff;
}

function rol32(x, c) {
	let v = u32(x);
	return u32((v << c) | (v >> (32 - c)));
}

export function md5_hex(str) {
	let s = '' + (str ?? '');
	let n = length(s);
	let bytes = [];
	for (let i = 0; i < n; i++)
		push(bytes, ord(s, i) & 0xff);
	let bit_len = n * 8;
	push(bytes, 0x80);
	while ((length(bytes) % 64) != 56)
		push(bytes, 0);
	let lo = u32(bit_len);
	let hi = u32(int(bit_len / 4294967296));
	for (let i = 0; i < 4; i++)
		push(bytes, (lo >> (i * 8)) & 0xff);
	for (let i = 0; i < 4; i++)
		push(bytes, (hi >> (i * 8)) & 0xff);

	let a0 = 0x67452301;
	let b0 = 0xefcdab89;
	let c0 = 0x98badcfe;
	let d0 = 0x10325476;

	for (let off = 0; off < length(bytes); off += 64) {
		let M = [];
		for (let j = 0; j < 16; j++) {
			let base = off + j * 4;
			push(M, u32(bytes[base] | (bytes[base + 1] << 8) | (bytes[base + 2] << 16) | (bytes[base + 3] << 24)));
		}
		let A = a0, B = b0, C = c0, D = d0;
		for (let i = 0; i < 64; i++) {
			let F, g;
			if (i < 16) {
				F = u32((B & C) | ((~B & 0xffffffff) & D));
				g = i;
			} else if (i < 32) {
				F = u32((D & B) | ((~D & 0xffffffff) & C));
				g = (5 * i + 1) % 16;
			} else if (i < 48) {
				F = u32(B ^ C ^ D);
				g = (3 * i + 5) % 16;
			} else {
				F = u32(C ^ (B | (~D & 0xffffffff)));
				g = (7 * i) % 16;
			}
			F = u32(F + A + MD5_K[i] + M[g]);
			A = D;
			D = C;
			C = B;
			B = u32(B + rol32(F, MD5_S[i]));
		}
		a0 = u32(a0 + A);
		b0 = u32(b0 + B);
		c0 = u32(c0 + C);
		d0 = u32(d0 + D);
	}

	let out = '';
	for (let w in [a0, b0, c0, d0]) {
		for (let i = 0; i < 4; i++)
			out += sprintf('%02x', (w >> (i * 8)) & 0xff);
	}
	return out;
}

export function ascii_to_hex(s) {
	let str = '' + (s ?? '');
	let out = '';
	for (let i = 0; i < length(str); i++)
		out += sprintf('%02x', ord(str, i) & 0xff);
	return out;
}

export function normalize_hex(raw) {
	let s = trim('' + (raw ?? ''));
	if (s == '')
		return '';
	/* Strip optional 0x3c: / 3c: / 60: prefix and whitespace/colons */
	s = replace(s, /^(0[xX]3[cC]|3[cC]|60):/, '');
	s = replace(s, /[ \t:_-]+/g, '');
	if (s == '' || (length(s) % 2) != 0 || length(s) > 510)
		return null;
	if (!match(s, /^[0-9a-fA-F]+$/))
		return null;
	return lc(s);
}

export function valid_reqopts(raw) {
	let s = trim('' + (raw ?? ''));
	if (s == '')
		return '';
	let out = [];
	for (let tok in split(replace(s, /,/g, ' '), /[ \t]+/)) {
		if (tok == '')
			continue;
		if (!match(tok, /^[0-9]{1,3}$/))
			return null;
		let n = +tok;
		if (n < 1 || n > 254)
			return null;
		if (index(out, '' + n) < 0)
			push(out, '' + n);
	}
	return join(' ', out);
}

export function valid_ip_port(raw) {
	let s = trim('' + (raw ?? ''));
	if (s == '')
		return '';
	let m = match(s, /^([0-9.]+):([0-9]{1,5})$/);
	if (!m)
		return null;
	if (!valid_unicast_ipv4(m[1]))
		return null;
	let p = valid_port(m[2], false);
	if (p == null)
		return null;
	return sprintf('%s:%d', m[1], p);
}

export function build_option60_hex(up, eff_mac, now_ts) {
	let auth_type = '' + (up.auth_type || 'none');
	if (auth_type == 'none' || auth_type == '')
		return { ok: true, hex: '', mode: 'none' };

	if (auth_type == 'ascii') {
		let vid = trim('' + (up.l3_vendorid ?? ''));
		return { ok: true, hex: vid != '' ? ascii_to_hex(vid) : '', mode: 'ascii', text: vid };
	}

	if (auth_type == 'hex') {
		let h = normalize_hex(up.opt60_hex);
		if (h == null || h == '')
			return { ok: false, error: 'Option 60 hex payload must be even-length hex bytes (e.g. 435443...)' };
		return { ok: true, hex: h, mode: 'hex' };
	}

	if (auth_type == 'auth') {
		let algo = '' + (up.auth_algo || 'plain');
		let vendor = trim('' + (up.auth_vendor ?? 'CTCIPTV'));
		let user = '' + (up.auth_user ?? '');
		let pass = '' + (up.auth_pass ?? '');
		let tpl = trim('' + (up.auth_template ?? ''));
		let mac_up = uc(trim('' + (eff_mac || '')));
		let mac_raw = replace(lc(mac_up), /[:-]/g, '');
		let ts = '' + (now_ts != null ? now_ts : time());

		let md5_p = md5_hex(pass);
		let md5_up = md5_hex(user + pass);
		let md5_colon = md5_hex(user + ':' + pass);

		if (algo == 'tlv_md5') {
			let v_hex = vendor != '' ? ascii_to_hex(vendor) : '';
			let u_hex = ascii_to_hex(user);
			let u_len = length(u_hex) / 2;
			if (u_len > 255) u_len = 255;
			return {
				ok: true,
				hex: sprintf('%s01%02x%s0210%s', v_hex, u_len, substr(u_hex, 0, u_len * 2), md5_up),
				mode: 'tlv_md5'
			};
		}
		if (algo == 'tlv_plain') {
			let v_hex = vendor != '' ? ascii_to_hex(vendor) : '';
			let u_hex = ascii_to_hex(user);
			let p_hex = ascii_to_hex(pass);
			let u_len = length(u_hex) / 2;
			let p_len = length(p_hex) / 2;
			if (u_len > 255) u_len = 255;
			if (p_len > 255) p_len = 255;
			return {
				ok: true,
				hex: sprintf('%s01%02x%s02%02x%s', v_hex, u_len, substr(u_hex, 0, u_len * 2), p_len, substr(p_hex, 0, p_len * 2)),
				mode: 'tlv_plain'
			};
		}

		let eff_pass = pass;
		if (algo == 'md5_pass') {
			if (index(tpl, '{md5') < 0 && index(tpl, '{pass}') < 0)
				tpl = '{vendor}|{user}|{md5_pass}';
			eff_pass = md5_p;
		} else if (algo == 'md5_user_pass') {
			if (index(tpl, '{md5') < 0 && index(tpl, '{pass}') < 0)
				tpl = '{vendor}|{user}|{md5_user_pass}';
			eff_pass = md5_up;
		} else if (tpl == '') {
			tpl = '{vendor}|{user}|{pass}';
		}

		let rendered = tpl;
		rendered = replace(rendered, '{vendor}', vendor);
		rendered = replace(rendered, '{user}', user);
		rendered = replace(rendered, '{pass}', eff_pass);
		rendered = replace(rendered, '{md5_pass}', md5_p);
		rendered = replace(rendered, '{md5_user_pass}', md5_up);
		rendered = replace(rendered, '{md5_colon}', md5_colon);
		rendered = replace(rendered, '{md5}', md5_up);
		rendered = replace(rendered, '{mac}', mac_up);
		rendered = replace(rendered, '{mac_raw}', mac_raw);
		rendered = replace(rendered, '{ts}', ts);
		return { ok: true, hex: ascii_to_hex(rendered), mode: algo, text: rendered };
	}

	return { ok: false, error: 'Unsupported Option 60 auth_type: ' + auth_type };
}

export function build_clientid_hex(clientid, clone_mac, eff_mac) {
	let raw = trim('' + (clientid ?? ''));
	if (raw != '') {
		let h = normalize_hex(raw);
		return h != null ? h : ascii_to_hex(raw);
	}
	if (clone_mac) {
		let m = valid_mac(eff_mac);
		if (m)
			return '01' + replace(m, /:/g, '');
	}
	return '';
}

export function parse_lease_and_opt121_raw(lease_raw, opt121_raw) {
	let lease = {};
	if (lease_raw) {
		for (let line in split(lease_raw, '\n')) {
			let kv = match(trim(line), /^([a-z0-9_]+)=(.*)$/);
			if (kv)
				lease[kv[1]] = kv[2];
		}
	}
	let routes = [];
	if (opt121_raw) {
		for (let line in split(opt121_raw, '\n')) {
			let parts = split(trim(line), /[ \t]+/);
			if (length(parts) >= 2 && index(parts[0], '/') > 0)
				push(routes, { dest: parts[0], gw: parts[1] });
		}
	}
	return { lease: lease, routes: routes };
}

export function parse_msd_status_raw(raw) {
	if (!raw || trim(raw) == '')
		return null;
	try {
		let obj = json(raw);
		return type(obj) == 'object' ? obj : null;
	} catch (e) {
		return null;
	}
}

export function parse_mcast_hw_raw(raw) {
	let mce_ready = false, mce_in = 0, mce_out = 0, mce_zero_drop = 0, mce_err = '0x00000000';
	let mdb_groups = [];
	let port_map = {};
	if (!raw)
		return {
			mce_ready: false, mce_in: 0, mce_out: 0, mce_zero_drop: 0,
			mce_err: '0x00000000', mdb_groups: [], port_map: {}
		};

	for (let line in split(raw, '\n')) {
		let l = trim(line);
		if (match(l, /^ready=1\b/))
			mce_ready = true;
		let mh = match(l, /^mce_hw:\s+in=([0-9]+)\s+out=([0-9]+)\s+zero_drop=([0-9]+)\s+err=(\S+)/);
		if (mh) {
			mce_in = +mh[1];
			mce_out = +mh[2];
			mce_zero_drop = +mh[3];
			mce_err = mh[4];
		}
		let mg = match(l, /^group\s+(\S+)\s+vid=([0-9]+)\s+mcgid=([0-9]+)\s+mce=([0-9]+)\s+host=([0-9]+)(\s+non_hw=([0-9]+))?\s+ports=(\S+)/);
		if (mg) {
			push(mdb_groups, {
				addr: mg[1],
				vid: +mg[2],
				mcgid: +mg[3],
				mce: +mg[4],
				host: +mg[5] != 0,
				non_hw: mg[7] != null ? +mg[7] : 0,
				ports: mg[8]
			});
		}
		let pm = match(l, /^port_map:\s*(.+)$/);
		if (pm) {
			for (let tok in split(pm[1], /\s+/)) {
				let kv = match(tok, /^([A-Za-z0-9_.-]+)=([0-9]+)$/);
				if (kv)
					port_map[kv[1]] = +kv[2];
			}
		}
	}
	return {
		mce_ready: mce_ready,
		mce_in: mce_in,
		mce_out: mce_out,
		mce_zero_drop: mce_zero_drop,
		mce_err: mce_err,
		mdb_groups: mdb_groups,
		port_map: port_map
	};
}

export function parse_mcast_l3_raw(raw) {
	let out = {
		l3_available: false,
		l3_routes: 0,
		l3_learned: 0,
		l3_updates: 0,
		l3_rejects: 0,
		l3_flows: []
	};
	if (raw == null)
		return out;
	out.l3_available = true;
	for (let line in split(raw, '\n')) {
		let l = trim(line);
		let lh = match(l, /^enabled=[0-9]+\s+mcast_hw=[0-9]+\s+routes=([0-9]+)\s+learned=([0-9]+)\s+updates=([0-9]+)\s+rejects=([0-9]+)/);
		if (lh) {
			out.l3_routes = +lh[1];
			out.l3_learned = +lh[2];
			out.l3_updates = +lh[3];
			out.l3_rejects = +lh[4];
		}
		let lf = match(l, /^flow\s+(v[46])\s+(\S+)\s+->\s+(\S+)\s+proto=([0-9]+)\s+in=(\S+)\s+out=(\S+)\s+smac=(\S+)\s+hash=([0-9]+)\s+counter=[0-9]+\([0-9]+\)\s+mcgid=([0-9]+)\s+mce=([0-9]+)\s+pkts=([0-9]+)\s+bytes=([0-9]+)\s+ports=(\S+)/);
		if (lf) {
			push(out.l3_flows, {
				family: lf[1],
				src: lf[2],
				dst: lf[3],
				proto: PROTO_MAP[lf[4]] || lf[4],
				in_dev: lf[5],
				out_dev: lf[6],
				smac: lf[7],
				hash: +lf[8],
				mcgid: +lf[9],
				mce: +lf[10],
				pkts: +lf[11],
				bytes: +lf[12],
				ports: lf[13]
			});
		}
	}
	return out;
}

export function parse_m2u_rules_raw(raw) {
	let rules = [];
	if (!raw)
		return rules;
	for (let line in split(raw, '\n')) {
		let l = trim(line);
		let m = match(l, /^rule\[([0-9]+)\]\s+group=([0-9.]+):([0-9]+)\s+dst=([0-9.]+):([0-9]+)\s+dmac=([0-9a-fA-F:]+)\s+smac=([0-9a-fA-F:]+)\s+ldpid=([0-9]+)\s+strip_rtp=([01])\s+vid=([0-9]+)\s+out_vid=([0-9]+)\s+pkts=([0-9]+)\s+bytes=([0-9]+)\s+drops=([0-9]+)/);
		if (m) {
			push(rules, {
				idx: +m[1],
				group_ip: m[2],
				group_port: +m[3],
				dst_ip: m[4],
				dst_port: +m[5],
				dst_mac: lc(m[6]),
				src_mac: lc(m[7]),
				out_ldpid: +m[8],
				strip_rtp: m[9] == '1',
				vid: +m[10],
				out_vid: +m[11],
				packets: +m[12],
				bytes: +m[13],
				drops: +m[14]
			});
		}
	}
	return rules;
}

export function parse_cls_raw(raw) {
	let rules = [];
	let summary = { wan_used: 0, wan_max: 112, lan_used: 0, lan_max: 112 };
	if (!raw)
		return { summary: summary, rules: rules };
	for (let line in split(raw, '\n')) {
		let l = trim(line);
		let h = match(l, /^wan_rows=([0-9]+)\/([0-9]+)\s+lan_rows=([0-9]+)\/([0-9]+)/);
		if (h) {
			summary.wan_used = +h[1];
			summary.wan_max = +h[2];
			summary.lan_used = +h[3];
			summary.lan_max = +h[4];
			continue;
		}
		let rm = match(l, /^rule\s+profile=(wan|lan)\s+slot=([0-9]+)\s+hw_row=([0-9]+)\s+(.*)$/);
		if (rm) {
			let entry = {
				profile: rm[1],
				slot: +rm[2],
				hw_row: +rm[3],
				raw: l
			};
			for (let tok in split(rm[4], /\s+/)) {
				let kv = match(tok, /^([a-z0-9_]+)=(.+)$/);
				if (kv)
					entry[kv[1]] = kv[2];
			}
			push(rules, entry);
		}
	}
	return { summary: summary, rules: rules };
}

export function validate_m2u_rule(rule, default_smac) {
	if (type(rule) != 'object')
		return { ok: false, error: 'Invalid M2U rule object' };
	let group_ip = trim('' + (rule.group_ip ?? ''));
	if (!valid_mcast_ipv4(group_ip))
		return { ok: false, error: 'Multicast group IP must be valid IPv4 in 224.0.0.0/4' };
	let group_port = valid_port(rule.group_port, false);
	if (group_port == null)
		return { ok: false, error: 'Multicast UDP port must be 1-65535' };
	let dst_ip = trim('' + (rule.dst_ip ?? ''));
	if (!valid_unicast_ipv4(dst_ip))
		return { ok: false, error: 'Target unicast IP must be a valid LAN unicast IPv4 address' };
	let dst_port = rule.dst_port != null && trim('' + rule.dst_port) != ''
		? valid_port(rule.dst_port, false)
		: group_port;
	if (dst_port == null)
		return { ok: false, error: 'Target unicast UDP port must be 1-65535' };
	let dst_mac = valid_mac(rule.dst_mac);
	if (!dst_mac)
		return { ok: false, error: 'Target client MAC address must be valid (xx:xx:xx:xx:xx:xx)' };
	let src_mac = valid_mac(rule.src_mac || default_smac || '');
	if (!src_mac)
		return { ok: false, error: 'Router source MAC address is unavailable or invalid' };
	let out_ldpid = clamp_int(rule.out_ldpid ?? 25, 0, 63, 25);
	let strip_rtp = !!rule.strip_rtp;
	let vid = rule.vid != null && trim('' + rule.vid) != '' && trim('' + rule.vid) != '0'
		? valid_vid(rule.vid)
		: 0;
	if (vid == null)
		return { ok: false, error: 'Ingress VLAN filter must be 0 or 1-4094' };
	let out_vid = rule.out_vid != null && trim('' + rule.out_vid) != '' && trim('' + rule.out_vid) != '0'
		? valid_vid(rule.out_vid)
		: 0;
	if (out_vid == null)
		return { ok: false, error: 'Egress VLAN tag must be 0 or 1-4094' };
	let name = trim('' + (rule.name ?? ''));
	if (length(name) > 48)
		name = substr(name, 0, 48);

	return {
		ok: true,
		rule: {
			name: name,
			enabled: rule.enabled != null ? !!rule.enabled : true,
			group_ip: group_ip,
			group_port: group_port,
			dst_ip: dst_ip,
			dst_port: dst_port,
			dst_mac: dst_mac,
			src_mac: src_mac,
			out_ldpid: out_ldpid,
			strip_rtp: strip_rtp,
			vid: vid,
			out_vid: out_vid
		}
	};
}

export function build_m2u_cmd(idx, rule) {
	return sprintf('add %d %s %d %s %d %s %s %d %d %d %d',
		idx,
		rule.group_ip,
		rule.group_port,
		rule.dst_ip,
		rule.dst_port,
		rule.dst_mac,
		rule.src_mac,
		rule.out_ldpid,
		rule.strip_rtp ? 1 : 0,
		rule.vid || 0,
		rule.out_vid || 0);
}

export function build_cls_cmd(slot, group_ip, group_port, vid, pe_core) {
	let pe_tok = (pe_core == 0) ? 'pe0' : 'pe1';
	let parts = [
		'add',
		'profile=wan',
		sprintf('slot=%d', slot),
		'pri=14',
		'rslt=1',
		sprintf('dst=%s/32', group_ip),
		'proto=udp',
		sprintf('dport=%d', group_port),
		'mc=1'
	];
	if (vid && vid >= 1 && vid <= 4094)
		push(parts, sprintf('vid=%d', vid));
	push(parts, 'action=redirect');
	push(parts, 'ldpid=' + pe_tok);
	push(parts, 'deepq=0');
	return join(' ', parts);
}

export function build_proxy_url(host, port, proto, group_ip, group_port, backend, token, fcc_srv) {
	let h = trim('' + (host || '192.168.1.1'));
	let p = valid_port(port, false) || 5140;
	let scheme = (proto == 'udp') ? 'udp' : 'rtp';
	let path_prefix = (backend == 'msd_lite') ? '/udp' : ('/' + scheme);
	let base = sprintf('http://%s:%d%s/%s:%d', h, p, path_prefix, group_ip, group_port);
	let qs = [];
	let fcc = valid_ip_port(fcc_srv || '');
	if (fcc && fcc != '' && (backend == 'rtl9617c_msd' || backend == 'rtp2httpd'))
		push(qs, 'fcc=' + fcc);
	let tok = valid_token(token);
	if (tok && tok != '' && (backend == 'rtp2httpd' || backend == 'rtl9617c_msd'))
		push(qs, (backend == 'rtl9617c_msd' ? 'token=' : 'r2h-token=') + tok);
	if (length(qs) > 0)
		base += '?' + join('&', qs);
	return base;
}

export function generate_m3u(channels, opts) {
	let o = opts || {};
	let mode = o.mode || 'http'; /* 'http' or 'mcast' */
	let host = o.host || '192.168.1.1';
	let port = o.port || 5140;
	let backend = o.backend || 'rtl9617c_msd';
	let token = o.token || '';
	let default_fcc = o.default_fcc || '';
	let lines = ['#EXTM3U'];
	for (let ch in (channels || [])) {
		if (!ch || !valid_mcast_ipv4(ch.group_ip) || !valid_port(ch.group_port, false))
			continue;
		let grp = trim('' + (ch.category || 'IPTV'));
		let title = trim('' + (ch.name || (ch.group_ip + ':' + ch.group_port)));
		let proto = (ch.proto == 'udp') ? 'udp' : 'rtp';
		push(lines, sprintf('#EXTINF:-1 group-title="%s",%s',
			replace(grp, /["\r\n]/g, ''),
			replace(title, /[\r\n]/g, '')));
		if (mode == 'mcast') {
			push(lines, sprintf('%s://%s:%d', proto, ch.group_ip, +ch.group_port));
		} else {
			push(lines, build_proxy_url(host, port, proto, ch.group_ip, +ch.group_port, backend, token, default_fcc));
		}
	}
	return join('\n', lines) + '\n';
}

export function parse_neighbors_raw(arp_raw, leases_raw, fdb_raw, port_map, brctl_raw, port_no_map) {
	let by_mac = {};
	let lease_name = {};
	if (leases_raw) {
		for (let line in split(leases_raw, '\n')) {
			let parts = split(trim(line), /\s+/);
			if (length(parts) >= 4) {
				let mac = valid_mac(parts[1]);
				let name = parts[3] && parts[3] != '*' ? parts[3] : '';
				if (mac && name != '')
					lease_name[mac] = name;
			}
		}
	}
	let mac_port = {};
	if (fdb_raw) {
		for (let line in split(fdb_raw, '\n')) {
			let fm = match(trim(line), /^([0-9a-fA-F:]{17})\s+dev\s+([A-Za-z0-9_.-]+)/);
			if (fm) {
				let mac = valid_mac(fm[1]);
				let dev = fm[2];
				if (mac && dev != 'br-lan' && !match(line, /\bpermanent\b/))
					mac_port[mac] = dev;
			}
		}
	}
	if (brctl_raw && port_no_map) {
		for (let line in split(brctl_raw, '\n')) {
			let bm = match(trim(line), /^([0-9]+)\s+([0-9a-fA-F:]{17})\s+(yes|no)\b/);
			if (bm && bm[3] == 'no') {
				let pno = +bm[1];
				let mac = valid_mac(bm[2]);
				let dev = port_no_map['' + pno];
				if (mac && dev && !(mac in mac_port))
					mac_port[mac] = dev;
			}
		}
	}
	let out = [];
	if (arp_raw) {
		let lines = split(arp_raw, '\n');
		for (let i = 1; i < length(lines); i++) {
			let parts = split(trim(lines[i]), /\s+/);
			if (length(parts) < 6)
				continue;
			let ip = parts[0];
			let flags = parts[2];
			let mac = valid_mac(parts[3]);
			let dev = parts[5];
			if (!valid_unicast_ipv4(ip) || !mac || flags == '0x0')
				continue;
			if (dev != 'br-lan' && !match(dev, /^lan[1-4]$/))
				continue;
			let phys = mac_port[mac] || (dev != 'br-lan' ? dev : '');
			let ldpid = 25; /* default L3FE re-inject */
			if (phys != '' && port_map && port_map[phys] != null) {
				ldpid = +port_map[phys];
			} else if (match(phys, /^lan([1-4])$/)) {
				let pm = match(phys, /^lan([1-4])$/);
				ldpid = +pm[1] - 1;
			}
			if (!(mac in by_mac)) {
				by_mac[mac] = true;
				push(out, {
					ip: ip,
					mac: mac,
					hostname: lease_name[mac] || '',
					dev: dev,
					port: phys,
					ldpid: ldpid
				});
			}
		}
	}
	return out;
}

function find_bridge_section(u, br_name) {
	let found = null;
	u.foreach('network', 'device', function(s) {
		if (s.type == 'bridge' && s.name == br_name)
			found = s['.name'];
	});
	return found;
}

export function read_dt_port_map() {
	let pm = {};
	for (let p in present_lan_ports()) {
		let raw = readfile('/sys/class/net/' + p + '/of_node/reg');
		if (raw && length(raw) >= 4) {
			let ldpid = (ord(raw, 0) << 24) | (ord(raw, 1) << 16) | (ord(raw, 2) << 8) | ord(raw, 3);
			if (ldpid >= 0 && ldpid <= 63)
				pm[p] = ldpid;
		}
	}
	return pm;
}

export function get_lan_ipv4(u) {
	let raw = u ? (u.get('network', 'lan', 'ipaddr') || '') : '';
	if (type(raw) == 'array')
		raw = raw[0] || '';
	let m = match('' + raw, /^([0-9]+\.[0-9]+\.[0-9]+\.[0-9]+)/);
	return m ? m[1] : '192.168.1.1';
}

export function get_lan_mac() {
	let m = read_trim('/sys/class/net/br-lan/address');
	return valid_mac(m) || '';
}

export function detect_pe_status() {
	let pe_dir = stat(PE_SYS_ROOT);
	let wfo_dir0 = stat('/sys/devices/platform/rtl9617c-pe-radio.0');
	let wfo_dir1 = stat('/sys/devices/platform/rtl9617c-pe-radio.1');
	let wfo_managed = !!(wfo_dir0 || wfo_dir1);
	let cores = [];
	let any_m2u_ready = false;

	for (let c = 0; c < 2; c++) {
		let base = sprintf('%s/pe%d', PE_SYS_ROOT, c);
		let raw = readfile(base + '/stats') || '';
		let st = {
			core: c,
			state: 'unavailable',
			mode: wfo_managed ? 'wifi_wfo' : 'off',
			feature_mask: 0,
			abi_version: 0,
			rx_ready: 0,
			dma_vp_ready: 0,
			util_permille: 0,
			m2u_supported: false,
			m2u_active: false,
			m2u_packets: 0,
			m2u_bytes: 0,
			m2u_drops: 0,
			m2u_util_permille: 0,
			m2u_rules: []
		};
		if (raw != '') {
			for (let line in split(raw, '\n')) {
				let kv = match(trim(line), /^([a-z0-9_]+)=(.*)$/);
				if (!kv)
					continue;
				let k = kv[1], v = kv[2];
				if (k == 'state' || k == 'mode')
					st[k] = v;
				else if (k == 'feature_mask')
					st.feature_mask = hex(v);
				else if (k == 'abi_version' || k == 'rx_ready' || k == 'dma_vp_ready' || k == 'util_permille')
					st[k] = int(v);
				else if (k == 'feat5') {
					let p = split(v, ' ');
					if (length(p) >= 7) {
						st.m2u_util_permille = int(p[0]);
						st.m2u_packets = int(p[2]);
						st.m2u_bytes = int(p[3]);
						st.m2u_drops = int(p[6]);
					}
				}
			}
		}
		if (wfo_managed) {
			st.mode = 'wifi_wfo';
			st.state = 'wfo';
		}
		if (access(base + '/m2u_rule', 'r')) {
			st.m2u_supported = true;
			st.m2u_rules = parse_m2u_rules_raw(readfile(base + '/m2u_rule') || '');
		}
		st.m2u_active = (st.state == 'running' && st.mode == 'offload' &&
				 (st.feature_mask & PE_FEAT_M2U_MASK) != 0 &&
				 st.rx_ready == 1 && st.dma_vp_ready == 1);
		if (st.m2u_supported && !wfo_managed && st.mode != 'wifi_wfo')
			any_m2u_ready = true;
		push(cores, st);
	}

	return {
		driver_loaded: !!(pe_dir && pe_dir.type == 'directory'),
		wfo_managed: wfo_managed,
		m2u_available: any_m2u_ready,
		cores: cores
	};
}

export function detect_backends() {
	let has_rtl_msd = !!access('/usr/sbin/rtl9617c-iptv-msd', 'x');
	let has_r2h = !!access('/usr/bin/rtp2httpd', 'x');
	let has_msd = !!access('/usr/bin/msd_lite', 'x');
	let has_udpxy = !!access('/usr/bin/udpxy', 'x');
	let has_omc = !!access('/usr/sbin/omcproxy', 'x');
	let has_joiner = !!access('/usr/sbin/rtl9617c-iptv-m2u-joiner', 'x');

	return {
		rtl9617c_msd: { installed: has_rtl_msd, running: has_rtl_msd && is_proc_running('rtl9617c-iptv-msd') },
		rtp2httpd:    { installed: has_r2h, running: has_r2h && is_proc_running('rtp2httpd') },
		msd_lite:     { installed: has_msd, running: has_msd && is_proc_running('msd_lite') },
		udpxy:        { installed: has_udpxy, running: has_udpxy && is_proc_running('udpxy') },
		omcproxy:     { installed: has_omc, running: has_omc && is_proc_running('omcproxy') },
		m2u_joiner:   { installed: has_joiner, running: has_joiner && is_proc_running('rtl9617c-iptv-m2u-joiner') }
	};
}

export function load_config(u) {
	let up = u.get_all('rtl9617c_iptv_v2', 'uplink') || {};
	let px = u.get_all('rtl9617c_iptv_v2', 'http_proxy') || {};
	let m2 = u.get_all('rtl9617c_iptv_v2', 'hw_m2u') || {};
	let v1 = u.get_all('pon', 'iptv') || {};

	let rules = [];
	u.foreach('rtl9617c_iptv_v2', 'm2u_rule', function(s) {
		push(rules, {
			id: s['.name'],
			name: s.name || '',
			enabled: s.enabled != '0',
			group_ip: s.group_ip || '',
			group_port: int(s.group_port || 0),
			dst_ip: s.dst_ip || '',
			dst_port: int(s.dst_port || s.group_port || 0),
			dst_mac: s.dst_mac || '',
			src_mac: s.src_mac || '',
			out_ldpid: s.out_ldpid != null ? int(s.out_ldpid) : 25,
			strip_rtp: s.strip_rtp == '1',
			vid: int(s.vid || 0),
			out_vid: int(s.out_vid || 0)
		});
	});

	let channels = [];
	u.foreach('rtl9617c_iptv_v2', 'channel', function(s) {
		push(channels, {
			id: s['.name'],
			name: s.name || '',
			category: s.category || 'IPTV',
			proto: s.proto == 'udp' ? 'udp' : 'rtp',
			group_ip: s.group_ip || '',
			group_port: int(s.group_port || 0)
		});
	});

	let wan_dev = u.get('network', 'wan', 'device') || '';
	let wan_proto = u.get('network', 'wan', 'proto') || '';
	let br_sec = find_bridge_section(u, 'br-lan');
	let br_ports = br_sec ? as_list(u.get('network', br_sec, 'ports')) : [];

	return {
		uplink: {
			mode: up.mode || 'off',
			upstream_tagged: up.upstream_tagged != '0',
			upstream_vid: up.upstream_vid != null ? '' + up.upstream_vid : '',
			upstream_pcp: up.upstream_pcp != null ? '' + up.upstream_pcp : '',
			mcast_vid: up.mcast_vid != null ? '' + up.mcast_vid : '',
			mcast_pcp: up.mcast_pcp != null ? '' + up.mcast_pcp : '',
			mcast_ipaddr: up.mcast_ipaddr != null ? '' + up.mcast_ipaddr : '',
			macaddr: up.macaddr != null ? '' + up.macaddr : '',
			lan_ports: as_list(up.lan_ports),
			downstream_vid: up.downstream_vid != null ? '' + up.downstream_vid : '',
			downstream_pcp: up.downstream_pcp != null ? '' + up.downstream_pcp : '',
			igmp_snooping: up.igmp_snooping != '0',
			multicast_querier: up.multicast_querier != '0',
			mcast_hw: up.mcast_hw != '0',
			l3_omcproxy: up.l3_omcproxy != '0',
			l3_proto: up.l3_proto || 'static',
			l3_ipaddr: up.l3_ipaddr || '10.254.254.2/30',
			l3_gateway: up.l3_gateway || '',
			auth_type: up.auth_type || ((up.l3_vendorid && up.l3_vendorid != '') ? 'ascii' : 'none'),
			l3_vendorid: up.l3_vendorid || '',
			opt60_hex: up.opt60_hex || '',
			auth_algo: up.auth_algo || 'plain',
			auth_vendor: up.auth_vendor || 'CTCIPTV',
			auth_user: up.auth_user || '',
			auth_pass: '',
			auth_pass_set: length(up.auth_pass || '') > 0,
			auth_template: up.auth_template || '{vendor}|{user}|{pass}',
			l3_hostname: up.l3_hostname || '',
			clientid: up.clientid || '',
			clientid_clone_mac: up.clientid_clone_mac == '1',
			reqopts: up.reqopts != null ? '' + up.reqopts : '1 3 6 15 28 33 121 249',
			strict_reqopts: up.strict_reqopts == '1',
			ip4table: clamp_int(up.ip4table ?? 108, 1, 252, 108),
			sync_opt121_main: up.sync_opt121_main != '0',
			l3_username: up.l3_username || '',
			l3_password: '',
			l3_password_set: length(up.l3_password || '') > 0,
			l3_query_interval: up.l3_query_interval != null ? '' + up.l3_query_interval : '30'
		},
		http_proxy: {
			enabled: px.enabled == '1',
			backend: px.backend || 'rtl9617c_msd',
			port: int(px.port || 5140),
			bind_lan_only: px.bind_lan_only != '0',
			profile: px.profile || '4k_stable',
			ring_buffer_kb: int(px.ring_buffer_kb || 4096),
			precache_kb: int(px.precache_kb || 512),
			drop_slow_clients: px.drop_slow_clients != '0',
			igmp_version: int(px.igmp_version || 0),
			default_fcc: px.default_fcc || '',
			fcc_timeout_ms: int(px.fcc_timeout_ms || 4000),
			bind_cpu: int(px.bind_cpu || 0),
			workers: int(px.workers || 2),
			maxclients: int(px.maxclients || 32),
			zerocopy_on_send: px.zerocopy_on_send != '0',
			udp_rcvbuf_size: int(px.udp_rcvbuf_size || 1048576),
			mcast_rejoin_interval: int(px.mcast_rejoin_interval || 30),
			fcc_enabled: px.fcc_enabled != '0',
			fcc_listen_port_range: px.fcc_listen_port_range || '40000-40100',
			rtsp_enabled: px.rtsp_enabled != '0',
			rtsp_user_agent: px.rtsp_user_agent || 'Lavf/60.16.100',
			r2h_token: px.r2h_token || '',
			player_page_path: px.player_page_path || '/player',
			status_page_path: px.status_page_path || '/status',
			external_m3u: px.external_m3u || '',
			external_m3u_update_interval: int(px.external_m3u_update_interval || 7200),
			use_relative_path_in_m3u: px.use_relative_path_in_m3u == '1'
		},
		hw_m2u: {
			enabled: m2.enabled == '1',
			pe_core: m2.pe_core == '0' ? 0 : 1,
			rejoin_interval: int(m2.rejoin_interval || 60),
			auto_cls: m2.auto_cls != '0',
			auto_joiner: m2.auto_joiner != '0',
			rules: rules
		},
		channels: channels,
		env: {
			wan_device: wan_dev,
			wan_proto: wan_proto,
			wan_vid: parse_wan_vid(wan_dev),
			lan_ip: get_lan_ipv4(u),
			lan_mac: get_lan_mac(),
			br_lan_ports: br_ports,
			available_lan_ports: present_lan_ports(),
			wan_mcast_drop: u.get('rtl9617c_qos_v2', 'global', 'wan_mcast_drop') == '1',
			v1_present: !!(v1 && v1.mode && v1.mode != 'off'),
			v1_mode: v1 ? (v1.mode || 'off') : 'off'
		}
	};
}

export function get_status(u) {
	let cfg = load_config(u);
	let hw_raw = read_trim(MCAST_HW_PARAM);
	let mcast_hw_live = hw_raw == 'Y' || hw_raw == '1';
	let mcast_hw = parse_mcast_hw_raw(readfile(FE_DEBUG_DIR + '/mcast') || '');
	let dt_pm = read_dt_port_map();
	for (let k in dt_pm) {
		if (mcast_hw.port_map[k] == null)
			mcast_hw.port_map[k] = dt_pm[k];
	}
	let mcast_l3 = parse_mcast_l3_raw(readfile(FE_DEBUG_DIR + '/mcast_l3'));
	let cls_parsed = parse_cls_raw(readfile(FE_DEBUG_DIR + '/cls') || '');
	let m2u_cls = filter(cls_parsed.rules, (r) => r.profile == 'wan' && r.slot >= M2U_CLS_SLOT_BASE && r.slot < M2U_CLS_SLOT_BASE + M2U_CLS_SLOT_COUNT);
	let pe = detect_pe_status();
	let backends = detect_backends();

	let up_dev = cfg.uplink.upstream_tagged && valid_vid(cfg.uplink.upstream_vid)
		? ('pon0.' + valid_vid(cfg.uplink.upstream_vid))
		: 'pon0';
	let mcast_dev = valid_vid(cfg.uplink.mcast_vid)
		? ('pon0.' + valid_vid(cfg.uplink.mcast_vid))
		: null;

	let lease_opt121 = parse_lease_and_opt121_raw(
		readfile(STATE_DIR + '/lease.env') || '',
		readfile(STATE_DIR + '/opt121.routes') || ''
	);
	let msd_status = parse_msd_status_raw(readfile(MSD_STATUS_FILE) || '');
	let active_opt60 = '';
	let raw_sopts = as_list(u.get('network', 'iptv', 'sendopts'));
	for (let s in raw_sopts) {
		let m = match('' + s, /^(0[xX]3[cC]|3[cC]|60):([0-9a-fA-F]+)$/);
		if (m) {
			active_opt60 = lc(m[2]);
			break;
		}
	}
	if (active_opt60 == '' && cfg.uplink.auth_type == 'ascii' && cfg.uplink.l3_vendorid != '')
		active_opt60 = ascii_to_hex(cfg.uplink.l3_vendorid);

	return {
		config: cfg,
		backends: backends,
		pe: pe,
		msd_status: msd_status,
		dhcp_state: {
			lease: lease_opt121.lease,
			opt121_routes: lease_opt121.routes,
			active_opt60_hex: active_opt60
		},
		hw: {
			mcast_hw: mcast_hw_live,
			mce_ready: mcast_hw.mce_ready,
			mce_in: mcast_hw.mce_in,
			mce_out: mcast_hw.mce_out,
			mce_zero_drop: mcast_hw.mce_zero_drop,
			mce_err: mcast_hw.mce_err,
			mdb_groups: mcast_hw.mdb_groups,
			port_map: mcast_hw.port_map,
			l3_available: mcast_l3.l3_available,
			l3_routes: mcast_l3.l3_routes,
			l3_learned: mcast_l3.l3_learned,
			l3_updates: mcast_l3.l3_updates,
			l3_rejects: mcast_l3.l3_rejects,
			l3_flows: mcast_l3.l3_flows,
			cls_summary: cls_parsed.summary,
			m2u_cls_rules: m2u_cls
		},
		runtime: {
			up_dev: up_dev,
			mcast_dev: mcast_dev,
			up_operstate: read_trim('/sys/class/net/' + up_dev + '/operstate') || 'absent',
			mcast_operstate: mcast_dev ? (read_trim('/sys/class/net/' + mcast_dev + '/operstate') || 'absent') : null
		}
	};
}

export function get_neighbors() {
	let arp_raw = readfile('/proc/net/arp') || '';
	let leases_raw = readfile('/tmp/dhcp.leases') || '';
	let fdb_raw = '';
	let p = popen('bridge fdb show br br-lan 2>/dev/null', 'r');
	if (p) {
		fdb_raw = p.read('all') || '';
		p.close();
	}
	let brctl_raw = '';
	let port_no_map = {};
	let pb = popen('brctl showmacs br-lan 2>/dev/null', 'r');
	if (pb) {
		brctl_raw = pb.read('all') || '';
		pb.close();
	}
	for (let dev in (lsdir('/sys/class/net/br-lan/brif') || [])) {
		let pno_s = read_trim('/sys/class/net/br-lan/brif/' + dev + '/port_no');
		if (pno_s)
			port_no_map['' + hex(pno_s)] = dev;
	}
	let mcast_hw = parse_mcast_hw_raw(readfile(FE_DEBUG_DIR + '/mcast') || '');
	let dt_pm = read_dt_port_map();
	for (let k in dt_pm) {
		if (mcast_hw.port_map[k] == null)
			mcast_hw.port_map[k] = dt_pm[k];
	}
	return {
		lan_mac: get_lan_mac(),
		port_map: mcast_hw.port_map,
		neighbors: parse_neighbors_raw(arp_raw, leases_raw, fdb_raw, mcast_hw.port_map, brctl_raw, port_no_map)
	};
}

export function clear_m2u_cls_slots() {
	let cls_path = FE_DEBUG_DIR + '/cls';
	if (!access(cls_path, 'w'))
		return 0;
	let parsed = parse_cls_raw(readfile(cls_path) || '');
	let cleared = 0;
	for (let r in parsed.rules) {
		if (r.profile == 'wan' && r.slot >= M2U_CLS_SLOT_BASE && r.slot < M2U_CLS_SLOT_BASE + M2U_CLS_SLOT_COUNT) {
			if (write_line(cls_path, sprintf('del wan %d', r.slot)))
				cleared++;
		}
	}
	return cleared;
}

export function apply_pe_m2u_runtime(u) {
	let cfg = load_config(u);
	let warnings = [];
	let mode = cfg.uplink.mode;
	let m2 = cfg.hw_m2u;
	let pe = detect_pe_status();
	let active_rules = [];
	let cls_programmed = 0;
	let join_groups = [];

	clear_m2u_cls_slots();
	for (let c = 0; c < 2; c++) {
		let p = sprintf('%s/pe%d/m2u_rule', PE_SYS_ROOT, c);
		if (access(p, 'w'))
			write_line(p, 'flush');
	}

	if (mode != 'l3_fusion' || !m2.enabled)
		return { ok: true, active: false, rules_programmed: 0, cls_programmed: 0, join_groups: [], warnings: warnings };

	if (!pe.driver_loaded) {
		push(warnings, 'rtl9617c-pe kernel driver is not loaded; PE 0-CPU M2U skipped.');
		return { ok: true, active: false, rules_programmed: 0, cls_programmed: 0, join_groups: [], warnings: warnings };
	}
	if (pe.wfo_managed) {
		push(warnings, 'PE0/PE1 are currently owned by Wi-Fi WFO (pe-radio.bin); PE 0-CPU M2U cannot run simultaneously.');
		return { ok: true, active: false, rules_programmed: 0, cls_programmed: 0, join_groups: [], warnings: warnings };
	}

	let core = m2.pe_core == 0 ? 0 : 1;
	let core_base = sprintf('%s/pe%d', PE_SYS_ROOT, core);
	if (!access(core_base + '/m2u_rule', 'w')) {
		push(warnings, 'PE driver does not expose m2u_rule sysfs; upgrade rtl9617c-pe-offload to v3.2.0+.');
		return { ok: true, active: false, rules_programmed: 0, cls_programmed: 0, join_groups: [], warnings: warnings };
	}

	let lan_mac = get_lan_mac();
	let enabled_rules = [];
	for (let raw_r in m2.rules) {
		if (!raw_r.enabled)
			continue;
		let vr = validate_m2u_rule(raw_r, lan_mac);
		if (!vr.ok) {
			push(warnings, sprintf('Skipped invalid M2U rule (%s): %s', raw_r.name || raw_r.group_ip || '?', vr.error));
			continue;
		}
		if (length(enabled_rules) >= M2U_RULE_MAX) {
			push(warnings, sprintf('Maximum %d PE M2U hardware rules reached; extra rules ignored.', M2U_RULE_MAX));
			break;
		}
		push(enabled_rules, vr.rule);
	}

	if (length(enabled_rules) == 0)
		return { ok: true, active: false, rules_programmed: 0, cls_programmed: 0, join_groups: [], warnings: warnings };

	/* Ensure target PE core is running in offload mode with RTL_PE_FEAT_M2U (bit 5) enabled. */
	let cur_st = pe.cores[core];
	let want_mask = (cur_st.feature_mask | PE_FEAT_M2U_MASK);
	if (cur_st.mode != 'offload')
		write_line(core_base + '/mode', 'offload');
	write_line(core_base + '/feature_mask', sprintf('0x%x', want_mask));
	if (cur_st.state != 'running')
		write_line(core_base + '/enable', '1');

	/* Sync persistent /etc/config/rtl9617c_pe feature 'm2u' if file exists */
	if (access('/etc/config/rtl9617c_pe', 'r')) {
		u.set('rtl9617c_pe', 'm2u', 'feature');
		u.set('rtl9617c_pe', 'm2u', 'enabled', '1');
		u.set('rtl9617c_pe', 'm2u', 'pe', '' + core);
		u.commit('rtl9617c_pe');
	}

	/* Program PE M2U hardware table (0..15) */
	let m2u_sys = core_base + '/m2u_rule';
	let idx = 0;
	let uniq_cls = {};
	let uniq_grp = {};
	let default_in_vid = valid_vid(cfg.uplink.mcast_vid) || (cfg.uplink.upstream_tagged ? valid_vid(cfg.uplink.upstream_vid) : 0) || 0;

	for (let r in enabled_rules) {
		let cmd = build_m2u_cmd(idx, r);
		if (write_line(m2u_sys, cmd)) {
			push(active_rules, r);
			let cls_vid = r.vid > 0 ? r.vid : default_in_vid;
			let ckey = sprintf('%s:%d:%d', r.group_ip, r.group_port, cls_vid);
			if (!(ckey in uniq_cls))
				uniq_cls[ckey] = { group_ip: r.group_ip, group_port: r.group_port, vid: cls_vid };
			if (!(r.group_ip in uniq_grp)) {
				uniq_grp[r.group_ip] = true;
				push(join_groups, r.group_ip);
			}
			idx++;
		} else {
			push(warnings, sprintf('Failed to write PE M2U rule[%d] for %s:%d', idx, r.group_ip, r.group_port));
		}
	}

	/* Program deduplicated L3FE CLS TCAM redirect rules into wan slots 80..95 */
	let cls_path = FE_DEBUG_DIR + '/cls';
	if (m2.auto_cls && access(cls_path, 'w')) {
		let slot = M2U_CLS_SLOT_BASE;
		for (let k in uniq_cls) {
			if (slot >= M2U_CLS_SLOT_BASE + M2U_CLS_SLOT_COUNT)
				break;
			let item = uniq_cls[k];
			let cmd = build_cls_cmd(slot, item.group_ip, item.group_port, item.vid, core);
			if (write_line(cls_path, cmd)) {
				cls_programmed++;
				slot++;
			} else {
				push(warnings, sprintf('Failed to program L3FE CLS slot %d for %s:%d', slot, item.group_ip, item.group_port));
			}
		}
	}

	return {
		ok: true,
		active: length(active_rules) > 0,
		pe_core: core,
		rules_programmed: length(active_rules),
		cls_programmed: cls_programmed,
		join_groups: join_groups,
		warnings: warnings
	};
}

/* OpenWrt's omcproxy ships enabled by default with anonymous wan/wan6 -> lan
 * proxy entries. When pulled in as an IPTV v2 dependency while IPTV is off,
 * those entries hijack pppoe-wan + br-lan into allmulticast mode, restart
 * omcproxy on every wan/wan6 ifupdate, and log 125s MLD source warnings on PPP.
 * Match only unmodified stock placeholders so custom user proxies stay intact. */
export function is_stock_omcproxy_section(s) {
	if (!s || !s['.anonymous'])
		return false;
	if (s.uplink != 'wan' && s.uplink != 'wan6')
		return false;
	let dl = as_list(s.downlink);
	if (length(dl) != 1 || dl[0] != 'lan')
		return false;
	if (s.scope != null && s.scope != '' && s.scope != 'global')
		return false;
	if (s.igmp_uplink || s.query_interval || s.fast_leave || s.robustness ||
	    s.query_response_interval || s.last_member_query_interval || s.altnet)
		return false;
	return true;
}

export function prune_stock_omcproxy(u) {
	let stale = [];
	let total = 0;
	u.foreach('omcproxy', 'proxy', function(s) {
		total++;
		if (is_stock_omcproxy_section(s))
			push(stale, s['.name']);
	});
	for (let sname in stale)
		u.delete('omcproxy', sname);
	return { removed: length(stale), remaining: total - length(stale) };
}

export function apply_uplink_and_proxy(u, payload) {
	if (type(payload) != 'object')
		return { ok: false, error: 'Invalid configuration payload' };

	let up = payload.uplink || {};
	let px = payload.http_proxy;
	let m2 = payload.hw_m2u;

	let mode = '' + (up.mode ?? 'off');
	if (index(['off', 'dedicated', 'single_line', 'l3_fusion'], mode) < 0)
		return { ok: false, error: 'Unsupported IPTV v2 mode: ' + mode };

	let wan_dev = u.get('network', 'wan', 'device') || '';
	let wan_proto = u.get('network', 'wan', 'proto') || '';
	let wan_vid = parse_wan_vid(wan_dev);
	let avail_lan = present_lan_ports();
	let br_sec = find_bridge_section(u, 'br-lan');
	let prev_moved = as_list(u.get('pon', 'iptv', 'moved_lan_ports'));
	if (length(prev_moved) == 0)
		prev_moved = as_list(u.get('rtl9617c_iptv_v2', 'uplink', 'moved_lan_ports'));

	let up_tagged = (mode == 'off' && up.upstream_tagged == null) ? true : !!up.upstream_tagged;
	let up_vid = up_tagged ? valid_vid(up.upstream_vid) : null;
	let up_pcp = valid_pcp(up.upstream_pcp);
	if (up_pcp == null)
		return { ok: false, error: 'Upstream 802.1p priority must be 0-7 or empty' };

	let mcast_vid_raw = trim('' + (up.mcast_vid ?? ''));
	let mcast_vid = null;
	if (mode != 'off' && mcast_vid_raw != '') {
		mcast_vid = valid_vid(mcast_vid_raw);
		if (mcast_vid == null)
			return { ok: false, error: 'Separate Multicast VLAN ID must be 1-4094 or empty' };
		if (wan_vid != null && mcast_vid == wan_vid)
			return { ok: false, error: 'Separate Multicast VLAN (' + mcast_vid + ') conflicts with Internet WAN (' + wan_dev + ')' };
		if (up_tagged && up_vid != null && mcast_vid == up_vid)
			mcast_vid = null;
	}

	let mcast_pcp = valid_pcp(up.mcast_pcp);
	if (mcast_pcp == null)
		return { ok: false, error: 'Multicast VLAN 802.1p priority must be 0-7 or empty' };
	let mcast_ipaddr = trim('' + (up.mcast_ipaddr ?? ''));
	if (mode != 'off' && mcast_vid != null && mcast_ipaddr != '' && !valid_ipv4_cidr(mcast_ipaddr))
		return { ok: false, error: 'Multicast VLAN IPv4 address must use CIDR format (e.g. 10.254.254.2/30) or empty' };
	let clone_mac = trim('' + (up.macaddr ?? ''));
	if (clone_mac != '') {
		clone_mac = valid_mac(clone_mac);
		if (!clone_mac)
			return { ok: false, error: 'Cloned MAC address must be valid (xx:xx:xx:xx:xx:xx)' };
	}

	let down_vid = null;
	let down_pcp = valid_pcp(up.downstream_pcp);
	if (down_pcp == null)
		return { ok: false, error: 'Downstream 802.1p priority must be 0-7 or empty' };

	let lan_ports = [];
	for (let p in as_list(up.lan_ports)) {
		if (index(avail_lan, p) >= 0 && index(lan_ports, p) < 0)
			push(lan_ports, p);
	}
	sort(lan_ports);

	let igmp_snooping = up.igmp_snooping != null ? !!up.igmp_snooping : true;
	let mcast_querier = up.multicast_querier != null ? !!up.multicast_querier : true;
	let mcast_hw = up.mcast_hw != null ? !!up.mcast_hw : true;
	let l3_omcproxy = up.l3_omcproxy != null ? !!up.l3_omcproxy : true;
	let l3_proto = '' + (up.l3_proto ?? 'static');
	let l3_ipaddr = trim('' + (up.l3_ipaddr ?? '10.254.254.2/30'));
	let l3_gateway = trim('' + (up.l3_gateway ?? ''));
	if (l3_gateway != '' && !valid_unicast_ipv4(l3_gateway))
		return { ok: false, error: 'Static IPv4 gateway must be a valid unicast IPv4 address' };

	let auth_type = '' + (up.auth_type ?? ((trim('' + (up.l3_vendorid ?? '')) != '') ? 'ascii' : 'none'));
	if (index(['none', 'ascii', 'hex', 'auth'], auth_type) < 0)
		return { ok: false, error: 'Unsupported Option 60 auth type: ' + auth_type };
	let l3_vendorid = trim('' + (up.l3_vendorid ?? ''));
	let opt60_hex_raw = trim('' + (up.opt60_hex ?? ''));
	let auth_algo = '' + (up.auth_algo ?? 'plain');
	if (index(['plain', 'md5_pass', 'md5_user_pass', 'tlv_plain', 'tlv_md5'], auth_algo) < 0)
		return { ok: false, error: 'Unsupported Option 60 auth algorithm: ' + auth_algo };
	let auth_vendor = trim('' + (up.auth_vendor ?? 'CTCIPTV'));
	let auth_user = trim('' + (up.auth_user ?? ''));
	let existing_auth_pass = u.get('rtl9617c_iptv_v2', 'uplink', 'auth_pass') || '';
	let submitted_auth_pass = '' + (up.auth_pass ?? '');
	let clear_auth_pass = !!up.auth_pass_clear;
	let auth_pass = clear_auth_pass ? '' : (submitted_auth_pass != '' ? submitted_auth_pass : existing_auth_pass);
	let auth_template = trim('' + (up.auth_template ?? '{vendor}|{user}|{pass}'));
	let l3_hostname = trim('' + (up.l3_hostname ?? ''));
	let clientid = trim('' + (up.clientid ?? ''));
	let clientid_clone_mac = !!up.clientid_clone_mac;
	let reqopts = valid_reqopts(up.reqopts ?? '1 3 6 15 28 33 121 249');
	if (reqopts == null)
		return { ok: false, error: 'DHCP requested options must be space/comma-separated numbers (1-254)' };
	let strict_reqopts = !!up.strict_reqopts;
	let ip4table = clamp_int(up.ip4table ?? 108, 1, 252, 108);
	let sync_opt121_main = up.sync_opt121_main != null ? !!up.sync_opt121_main : true;

	let l3_username = trim('' + (up.l3_username ?? ''));
	let existing_pw = u.get('rtl9617c_iptv_v2', 'uplink', 'l3_password') || u.get('pon', 'iptv', 'l3_password') || '';
	let submitted_pw = '' + (up.l3_password ?? '');
	let clear_pw = !!up.l3_password_clear;
	let l3_password = clear_pw ? '' : (submitted_pw != '' ? submitted_pw : existing_pw);
	let l3_query_interval = valid_query_interval(up.l3_query_interval);

	let opt60_res = { ok: true, hex: '' };
	if (mode == 'l3_fusion' && l3_proto == 'dhcp' && (auth_type == 'hex' || auth_type == 'auth')) {
		let eff_mac = clone_mac != '' ? clone_mac : (read_trim('/sys/class/net/pon0/address') || get_lan_mac());
		opt60_res = build_option60_hex({
			auth_type: auth_type,
			l3_vendorid: l3_vendorid,
			opt60_hex: opt60_hex_raw,
			auth_algo: auth_algo,
			auth_vendor: auth_vendor,
			auth_user: auth_user,
			auth_pass: auth_pass,
			auth_template: auth_template
		}, eff_mac);
		if (!opt60_res.ok)
			return opt60_res;
	}

	let shared_wan_vlan = false;
	if (mode != 'off' && up_tagged) {
		if (up_vid == null)
			return { ok: false, error: 'Upstream IPTV VLAN ID must be 1-4094' };
		if (wan_vid != null && up_vid == wan_vid) {
			if (mode == 'l3_fusion' && wan_proto == 'pppoe')
				shared_wan_vlan = true;
			else
				return { ok: false, error: 'Upstream IPTV VLAN (' + up_vid + ') conflicts with Internet WAN (' + wan_dev + ')' };
		}
	}

	let cur_br_ports = br_sec ? as_list(u.get('network', br_sec, 'ports')) : [];
	let restored_ports = [];
	for (let p in cur_br_ports) {
		if (index(restored_ports, p) < 0)
			push(restored_ports, p);
	}
	for (let p in prev_moved) {
		if (index(avail_lan, p) >= 0 && index(restored_ports, p) < 0)
			push(restored_ports, p);
	}
	sort(restored_ports);

	if (mode == 'dedicated') {
		if (length(lan_ports) == 0)
			return { ok: false, error: 'Select at least one dedicated LAN port for IPTV' };
		let remaining_lan = filter(restored_ports, (p) => index(lan_ports, p) < 0);
		if (br_sec && length(remaining_lan) == 0)
			return { ok: false, error: 'At least one LAN port must remain in br-lan to prevent management lockout' };
	} else if (mode == 'single_line') {
		if (length(lan_ports) == 0)
			return { ok: false, error: 'Select at least one LAN port for single-line VLAN multiplexing' };
		down_vid = valid_vid(up.downstream_vid);
		if (down_vid == null)
			return { ok: false, error: 'Downstream single-line VLAN ID must be 1-4094' };
	} else if (mode == 'l3_fusion') {
		if (index(['static', 'dhcp', 'pppoe'], l3_proto) < 0)
			return { ok: false, error: 'Unsupported L3 upstream protocol: ' + l3_proto };
		if (l3_proto == 'static' && !valid_ipv4_cidr(l3_ipaddr))
			return { ok: false, error: 'Static IPv4 address must use CIDR format (e.g. 10.254.254.2/30)' };
		if (l3_proto == 'pppoe' && l3_username == '')
			return { ok: false, error: 'PPPoE username is required' };
		if (l3_query_interval == null)
			return { ok: false, error: 'Multicast rejoin / query interval must be 11-31744 seconds or empty' };
	}

	/* Validate optional HTTP proxy block before mutating anything */
	let cur_cfg = load_config(u);
	let eff_px = px != null ? px : cur_cfg.http_proxy;
	let px_enabled = (mode == 'l3_fusion') && !!eff_px.enabled;
	let px_backend = '' + (eff_px.backend || 'rtl9617c_msd');
	if (index(['rtl9617c_msd', 'rtp2httpd', 'msd_lite', 'udpxy'], px_backend) < 0)
		return { ok: false, error: 'Unsupported HTTP proxy backend: ' + px_backend };
	let px_port = valid_port(eff_px.port ?? 5140, false);
	if (px_port == null)
		return { ok: false, error: 'HTTP proxy listen port must be 1-65535' };
	let px_profile = '' + (eff_px.profile || '4k_stable');
	if (index(['4k_stable', 'fast_zap', 'custom'], px_profile) < 0)
		px_profile = '4k_stable';
	let default_fcc = valid_ip_port(eff_px.default_fcc ?? '');
	if (default_fcc == null)
		return { ok: false, error: 'Default FCC server must be IP:PORT (e.g. 10.1.2.3:8027) or empty' };
	let igmp_ver = clamp_int(eff_px.igmp_version ?? 0, 0, 3, 0);
	if (igmp_ver == 1)
		igmp_ver = 2;
	let fcc_range = valid_port_range(eff_px.fcc_listen_port_range ?? '40000-40100');
	if (fcc_range == null)
		return { ok: false, error: 'FCC UDP port range must be 1024-65535 (e.g. 40000-40100)' };
	let r2h_token = valid_token(eff_px.r2h_token ?? '');
	if (r2h_token == null)
		return { ok: false, error: 'Auth token may only contain letters, digits, _, ., -' };
	let player_path = valid_http_path(eff_px.player_page_path, '/player');
	if (player_path == null)
		return { ok: false, error: 'Player page path must start with /' };
	let status_path = valid_http_path(eff_px.status_page_path, '/status');
	if (status_path == null)
		return { ok: false, error: 'Status page path must start with /' };
	let ext_m3u = valid_m3u_url(eff_px.external_m3u ?? '');
	if (ext_m3u == null)
		return { ok: false, error: 'External M3U URL must start with http://, https://, or file://' };

	let warnings = [];
	let br_lan_changed = false;

	/* 1. Restore previously moved LAN ports and clean managed network/fw/omcproxy sections */
	if (br_sec && length(prev_moved) > 0) {
		u.set('network', br_sec, 'ports', restored_ports);
		br_lan_changed = true;
	}
	for (let sname in ['iptv_pon_vlan', 'iptv_mcast_vlan', 'iptv_lan1_vlan',
			   'iptv_lan2_vlan', 'iptv_lan3_vlan', 'iptv_lan4_vlan',
			   'iptv_bridge', 'iptv', 'iptv_mcast'])
		u.delete('network', sname);
	for (let sname in ['iptv_zone', 'iptv_igmp_in', 'iptv_mcast_in', 'iptv_mcast_fwd',
			   'iptv_mld_in', 'iptv_mcast6_fwd', 'iptv_fcc_in', 'iptv_fwd_lan'])
		u.delete('firewall', sname);

	let omc_cfg_exists = !!access('/etc/config/omcproxy', 'r');
	let omc_installed = !!access('/usr/sbin/omcproxy', 'x');
	let omc_has_proxies = false;
	if (omc_cfg_exists) {
		u.delete('omcproxy', 'iptv_proxy');
		let omc_pr = prune_stock_omcproxy(u);
		omc_has_proxies = (omc_pr.remaining > 0);
	}

	/* 2. Build network / firewall / omcproxy sections */
	let moved_now = [];
	let up_dev = up_tagged ? ('pon0.' + up_vid) : 'pon0';
	let mcast_dev = mcast_vid != null ? ('pon0.' + mcast_vid) : null;

	if (mode != 'off' && up_tagged && !shared_wan_vlan) {
		u.set('network', 'iptv_pon_vlan', 'device');
		u.set('network', 'iptv_pon_vlan', 'type', '8021q');
		u.set('network', 'iptv_pon_vlan', 'ifname', 'pon0');
		u.set('network', 'iptv_pon_vlan', 'vid', '' + up_vid);
		u.set('network', 'iptv_pon_vlan', 'name', up_dev);
		u.set('network', 'iptv_pon_vlan', 'rpfilter', '0');
		if (mode == 'l3_fusion' && clone_mac != '')
			u.set('network', 'iptv_pon_vlan', 'macaddr', clone_mac);
		if (up_pcp != '') {
			let qos_map = [];
			for (let qi = 0; qi <= 7; qi++)
				push(qos_map, qi + ':' + up_pcp);
			u.set('network', 'iptv_pon_vlan', 'egress_qos_mapping', qos_map);
		}
	} else if (shared_wan_vlan && clone_mac != '') {
		push(warnings, 'Sharing Internet WAN PPPoE VLAN ' + up_dev + '; skipped MAC clone to protect WAN.');
	}
	if (mode != 'off' && mcast_dev != null) {
		u.set('network', 'iptv_mcast_vlan', 'device');
		u.set('network', 'iptv_mcast_vlan', 'type', '8021q');
		u.set('network', 'iptv_mcast_vlan', 'ifname', 'pon0');
		u.set('network', 'iptv_mcast_vlan', 'vid', '' + mcast_vid);
		u.set('network', 'iptv_mcast_vlan', 'name', mcast_dev);
		u.set('network', 'iptv_mcast_vlan', 'rpfilter', '0');
		if (mcast_pcp != '') {
			let mq_map = [];
			for (let qi = 0; qi <= 7; qi++)
				push(mq_map, qi + ':' + mcast_pcp);
			u.set('network', 'iptv_mcast_vlan', 'egress_qos_mapping', mq_map);
		}
		if (mode == 'dedicated' || mode == 'single_line') {
			u.set('network', 'iptv_mcast_vlan', 'isolate', '1');
			u.set('network', 'iptv_mcast_vlan', 'learning', '0');
			u.set('network', 'iptv_mcast_vlan', 'unicast_flood', '0');
		}
	}

	if (mode == 'dedicated') {
		if (br_sec) {
			let kept = filter(restored_ports, (p) => index(lan_ports, p) < 0);
			u.set('network', br_sec, 'ports', kept);
			br_lan_changed = true;
		}
		moved_now = lan_ports;
		let br_iptv_ports = [up_dev];
		if (mcast_dev != null)
			push(br_iptv_ports, mcast_dev);
		for (let p in lan_ports)
			push(br_iptv_ports, p);

		u.set('network', 'iptv_bridge', 'device');
		u.set('network', 'iptv_bridge', 'name', 'br-iptv');
		u.set('network', 'iptv_bridge', 'type', 'bridge');
		u.set('network', 'iptv_bridge', 'vlan_filtering', '0');
		u.set('network', 'iptv_bridge', 'igmp_snooping', igmp_snooping ? '1' : '0');
		u.set('network', 'iptv_bridge', 'multicast_querier', (igmp_snooping && mcast_querier) ? '1' : '0');
		u.set('network', 'iptv_bridge', 'ports', br_iptv_ports);

		u.set('network', 'iptv', 'interface');
		u.set('network', 'iptv', 'proto', 'none');
		u.set('network', 'iptv', 'device', 'br-iptv');
		u.set('network', 'iptv', 'auto', '1');
	} else if (mode == 'single_line') {
		let br_iptv_ports = [up_dev];
		if (mcast_dev != null)
			push(br_iptv_ports, mcast_dev);
		for (let p in lan_ports) {
			let sname = 'iptv_' + p + '_vlan';
			let vdev = p + '.' + down_vid;
			u.set('network', sname, 'device');
			u.set('network', sname, 'type', '8021q');
			u.set('network', sname, 'ifname', p);
			u.set('network', sname, 'vid', '' + down_vid);
			u.set('network', sname, 'name', vdev);
			if (down_pcp != '')
				u.set('network', sname, 'egress_qos_mapping', ['0:' + down_pcp]);
			push(br_iptv_ports, vdev);
		}

		u.set('network', 'iptv_bridge', 'device');
		u.set('network', 'iptv_bridge', 'name', 'br-iptv');
		u.set('network', 'iptv_bridge', 'type', 'bridge');
		u.set('network', 'iptv_bridge', 'vlan_filtering', '0');
		u.set('network', 'iptv_bridge', 'igmp_snooping', igmp_snooping ? '1' : '0');
		u.set('network', 'iptv_bridge', 'multicast_querier', (igmp_snooping && mcast_querier) ? '1' : '0');
		u.set('network', 'iptv_bridge', 'ports', br_iptv_ports);

		u.set('network', 'iptv', 'interface');
		u.set('network', 'iptv', 'proto', 'none');
		u.set('network', 'iptv', 'device', 'br-iptv');
		u.set('network', 'iptv', 'auto', '1');
	} else if (mode == 'l3_fusion') {
		u.set('network', 'iptv', 'interface');
		u.set('network', 'iptv', 'device', up_dev);
		u.set('network', 'iptv', 'defaultroute', '0');
		u.set('network', 'iptv', 'peerdns', '0');
		u.set('network', 'iptv', 'ip4table', '' + ip4table);
		u.set('network', 'iptv', 'metric', '' + ip4table);
		u.set('network', 'iptv', 'auto', '1');

		if (l3_proto == 'static') {
			u.set('network', 'iptv', 'proto', 'static');
			u.set('network', 'iptv', 'ipaddr', [l3_ipaddr]);
			if (l3_gateway != '')
				u.set('network', 'iptv', 'gateway', l3_gateway);
		} else if (l3_proto == 'dhcp') {
			u.set('network', 'iptv', 'proto', 'dhcp');
			u.set('network', 'iptv', 'classlessroute', '1');
			if (auth_type == 'ascii' && l3_vendorid != '')
				u.set('network', 'iptv', 'vendorid', l3_vendorid);
			else if ((auth_type == 'hex' || auth_type == 'auth') && opt60_res.hex != '')
				u.set('network', 'iptv', 'sendopts', ['0x3c:' + opt60_res.hex]);
			if (l3_hostname != '')
				u.set('network', 'iptv', 'hostname', l3_hostname);
			let eff_mac = clone_mac != '' ? clone_mac : (read_trim('/sys/class/net/pon0/address') || get_lan_mac());
			let cid_hex = build_clientid_hex(clientid, clientid_clone_mac, eff_mac);
			if (cid_hex != '')
				u.set('network', 'iptv', 'clientid', cid_hex);
			if (reqopts != '')
				u.set('network', 'iptv', 'reqopts', reqopts);
			if (strict_reqopts)
				u.set('network', 'iptv', 'defaultreqopts', '0');
		} else if (l3_proto == 'pppoe') {
			u.set('network', 'iptv', 'proto', 'pppoe');
			u.set('network', 'iptv', 'username', l3_username);
			if (l3_password != '')
				u.set('network', 'iptv', 'password', l3_password);
			u.set('network', 'iptv', 'ipv6', '0');
		}

		let iptv_zone_nets = ['iptv'];
		if (mcast_dev != null) {
			u.set('network', 'iptv_mcast', 'interface');
			u.set('network', 'iptv_mcast', 'device', mcast_dev);
			u.set('network', 'iptv_mcast', 'defaultroute', '0');
			u.set('network', 'iptv_mcast', 'ip4table', '' + ip4table);
			u.set('network', 'iptv_mcast', 'auto', '1');
			if (mcast_ipaddr != '') {
				u.set('network', 'iptv_mcast', 'proto', 'static');
				u.set('network', 'iptv_mcast', 'ipaddr', [mcast_ipaddr]);
			} else {
				u.set('network', 'iptv_mcast', 'proto', 'none');
			}
			push(iptv_zone_nets, 'iptv_mcast');
		}

		if (br_sec) {
			let want_snoop = igmp_snooping ? '1' : '0';
			let cur_snoop = u.get('network', br_sec, 'igmp_snooping') || '0';
			let cur_querier = u.get('network', br_sec, 'multicast_querier') || '0';
			if (cur_snoop != want_snoop) {
				u.set('network', br_sec, 'igmp_snooping', want_snoop);
				br_lan_changed = true;
			}
			let want_querier = (l3_omcproxy && omc_installed) ? '0' : ((igmp_snooping && mcast_querier) ? '1' : '0');
			if (cur_querier != want_querier) {
				u.set('network', br_sec, 'multicast_querier', want_querier);
				br_lan_changed = true;
			}
		}

		let want_masq = (l3_proto == 'dhcp' && sync_opt121_main) || (l3_proto == 'pppoe');
		u.set('firewall', 'iptv_zone', 'zone');
		u.set('firewall', 'iptv_zone', 'name', 'iptv');
		u.set('firewall', 'iptv_zone', 'network', iptv_zone_nets);
		u.set('firewall', 'iptv_zone', 'input', 'REJECT');
		u.set('firewall', 'iptv_zone', 'output', 'ACCEPT');
		u.set('firewall', 'iptv_zone', 'forward', 'REJECT');
		u.set('firewall', 'iptv_zone', 'masq', want_masq ? '1' : '0');
		if (want_masq)
			u.set('firewall', 'iptv_zone', 'mtu_fix', '1');

		u.set('firewall', 'iptv_igmp_in', 'rule');
		u.set('firewall', 'iptv_igmp_in', 'name', 'Allow-IPTV-IGMP');
		u.set('firewall', 'iptv_igmp_in', 'src', 'iptv');
		u.set('firewall', 'iptv_igmp_in', 'family', 'ipv4');
		u.set('firewall', 'iptv_igmp_in', 'proto', 'igmp');
		u.set('firewall', 'iptv_igmp_in', 'target', 'ACCEPT');

		/* Allow local multicast input for router-hosted MSD / rtp2httpd / m2u-joiner */
		u.set('firewall', 'iptv_mcast_in', 'rule');
		u.set('firewall', 'iptv_mcast_in', 'name', 'Allow-IPTV-Multicast-Local');
		u.set('firewall', 'iptv_mcast_in', 'src', 'iptv');
		u.set('firewall', 'iptv_mcast_in', 'family', 'ipv4');
		u.set('firewall', 'iptv_mcast_in', 'proto', 'udp');
		u.set('firewall', 'iptv_mcast_in', 'dest_ip', '224.0.0.0/4');
		u.set('firewall', 'iptv_mcast_in', 'target', 'ACCEPT');

		u.set('firewall', 'iptv_mcast_fwd', 'rule');
		u.set('firewall', 'iptv_mcast_fwd', 'name', 'Allow-IPTV-Multicast');
		u.set('firewall', 'iptv_mcast_fwd', 'src', 'iptv');
		u.set('firewall', 'iptv_mcast_fwd', 'dest', 'lan');
		u.set('firewall', 'iptv_mcast_fwd', 'family', 'ipv4');
		u.set('firewall', 'iptv_mcast_fwd', 'proto', 'udp');
		u.set('firewall', 'iptv_mcast_fwd', 'dest_ip', '224.0.0.0/4');
		u.set('firewall', 'iptv_mcast_fwd', 'target', 'ACCEPT');

		if (want_masq) {
			/* Allow LAN clients/STBs to reach Option 121 IPTV EPG/auth/RTSP subnets */
			u.set('firewall', 'iptv_fwd_lan', 'forwarding');
			u.set('firewall', 'iptv_fwd_lan', 'src', 'lan');
			u.set('firewall', 'iptv_fwd_lan', 'dest', 'iptv');
		}

		u.set('firewall', 'iptv_mld_in', 'rule');
		u.set('firewall', 'iptv_mld_in', 'name', 'Allow-IPTV-MLD');
		u.set('firewall', 'iptv_mld_in', 'src', 'iptv');
		u.set('firewall', 'iptv_mld_in', 'family', 'ipv6');
		u.set('firewall', 'iptv_mld_in', 'proto', 'icmp');
		u.set('firewall', 'iptv_mld_in', 'src_ip', 'fe80::/10');
		u.set('firewall', 'iptv_mld_in', 'icmp_type', ['130/0', '131/0', '132/0', '143/0']);
		u.set('firewall', 'iptv_mld_in', 'target', 'ACCEPT');

		u.set('firewall', 'iptv_mcast6_fwd', 'rule');
		u.set('firewall', 'iptv_mcast6_fwd', 'name', 'Allow-IPTV-Multicast6');
		u.set('firewall', 'iptv_mcast6_fwd', 'src', 'iptv');
		u.set('firewall', 'iptv_mcast6_fwd', 'dest', 'lan');
		u.set('firewall', 'iptv_mcast6_fwd', 'family', 'ipv6');
		u.set('firewall', 'iptv_mcast6_fwd', 'proto', 'udp');
		u.set('firewall', 'iptv_mcast6_fwd', 'dest_ip', 'ff00::/8');
		u.set('firewall', 'iptv_mcast6_fwd', 'target', 'ACCEPT');

		/* Allow FCC unicast fast-channel-switch bursts from IPTV uplink into router proxy */
		if (px_enabled && eff_px.fcc_enabled) {
			let eff_fcc_range = (px_backend == 'rtl9617c_msd')
				? MSD_FCC_PORT_RANGE
				: (px_backend == 'rtp2httpd' ? fcc_range : '');
			if (eff_fcc_range != '') {
				u.set('firewall', 'iptv_fcc_in', 'rule');
				u.set('firewall', 'iptv_fcc_in', 'name', 'Allow-IPTV-FCC-UDP');
				u.set('firewall', 'iptv_fcc_in', 'src', 'iptv');
				u.set('firewall', 'iptv_fcc_in', 'family', 'ipv4');
				u.set('firewall', 'iptv_fcc_in', 'proto', 'udp');
				u.set('firewall', 'iptv_fcc_in', 'dest_port', eff_fcc_range);
				u.set('firewall', 'iptv_fcc_in', 'target', 'ACCEPT');
			}
		}

		if (l3_omcproxy) {
			if (omc_installed) {
				if (!omc_cfg_exists) {
					writefile('/etc/config/omcproxy', '');
					omc_cfg_exists = true;
				}

				u.set('omcproxy', 'iptv_proxy', 'proxy');
				u.set('omcproxy', 'iptv_proxy', 'scope', 'organization');
				if (mcast_dev != null) {
					u.set('omcproxy', 'iptv_proxy', 'uplink', 'iptv_mcast');
					u.set('omcproxy', 'iptv_proxy', 'igmp_uplink', 'iptv');
				} else {
					u.set('omcproxy', 'iptv_proxy', 'uplink', 'iptv');
					u.delete('omcproxy', 'iptv_proxy', 'igmp_uplink');
				}
				u.set('omcproxy', 'iptv_proxy', 'downlink', ['lan']);
				u.set('omcproxy', 'iptv_proxy', 'fast_leave', '1');
				if (l3_query_interval != '')
					u.set('omcproxy', 'iptv_proxy', 'query_interval', l3_query_interval);
				else
					u.delete('omcproxy', 'iptv_proxy', 'query_interval');
				omc_has_proxies = true;
			} else {
				push(warnings, 'omcproxy is not installed; L3 ASIC multicast proxy will remain inactive until omcproxy is installed.');
			}
		}
	}

	/* 3. Sync HTTP Unicast Proxy backend UCI (rtp2httpd / udpxy / msd_lite) */
	let r2h_cfg_changed = false;
	let r2h_installed = !!access('/usr/bin/rtp2httpd', 'x');
	let r2h_cfg_exists = !!access('/etc/config/rtp2httpd', 'r');
	if (r2h_cfg_exists || (px_enabled && px_backend == 'rtp2httpd' && r2h_installed)) {
		if (!r2h_cfg_exists && r2h_installed) {
			writefile('/etc/config/rtp2httpd', '');
			r2h_cfg_exists = true;
		}
		if (r2h_cfg_exists) {
			/* Disable stock default anonymous instance so it does not collide with iptv_v2 */
			u.foreach('rtp2httpd', 'instance', function(s) {
				if (s['.name'] != 'iptv_v2' && s.enabled == '1') {
					u.set('rtp2httpd', s['.name'], 'enabled', '0');
					r2h_cfg_changed = true;
				}
			});
			u.set('rtp2httpd', 'iptv_v2', 'instance');
			if (px_enabled && px_backend == 'rtp2httpd') {
				let lan_ip = get_lan_ipv4(u);
				let listen_addr = eff_px.bind_lan_only ? (lan_ip + ':' + px_port) : ('' + px_port);
				u.set('rtp2httpd', 'iptv_v2', 'enabled', '1');
				u.set('rtp2httpd', 'iptv_v2', 'listen', [listen_addr]);
				u.set('rtp2httpd', 'iptv_v2', 'upstream_interface', up_dev);
				u.set('rtp2httpd', 'iptv_v2', 'upstream_interface_multicast', mcast_dev || up_dev);
				u.set('rtp2httpd', 'iptv_v2', 'upstream_interface_fcc', up_dev);
				u.set('rtp2httpd', 'iptv_v2', 'upstream_interface_rtsp', up_dev);
				u.set('rtp2httpd', 'iptv_v2', 'workers', '' + clamp_int(eff_px.workers, 1, 8, 2));
				u.set('rtp2httpd', 'iptv_v2', 'maxclients', '' + clamp_int(eff_px.maxclients, 1, 500, 32));
				u.set('rtp2httpd', 'iptv_v2', 'zerocopy_on_send', eff_px.zerocopy_on_send ? '1' : '0');
				u.set('rtp2httpd', 'iptv_v2', 'udp_rcvbuf_size', '' + clamp_int(eff_px.udp_rcvbuf_size, 65536, 16777216, 1048576));
				u.set('rtp2httpd', 'iptv_v2', 'mcast_rejoin_interval', '' + clamp_int(eff_px.mcast_rejoin_interval, 0, 86400, 30));
				if (eff_px.fcc_enabled && fcc_range != '')
					u.set('rtp2httpd', 'iptv_v2', 'fcc_listen_port_range', fcc_range);
				else
					u.delete('rtp2httpd', 'iptv_v2', 'fcc_listen_port_range');
				if (eff_px.rtsp_enabled && trim('' + (eff_px.rtsp_user_agent ?? '')) != '')
					u.set('rtp2httpd', 'iptv_v2', 'rtsp_user_agent', trim('' + eff_px.rtsp_user_agent));
				else
					u.delete('rtp2httpd', 'iptv_v2', 'rtsp_user_agent');
				if (r2h_token != '')
					u.set('rtp2httpd', 'iptv_v2', 'r2h_token', r2h_token);
				else
					u.delete('rtp2httpd', 'iptv_v2', 'r2h_token');
				u.set('rtp2httpd', 'iptv_v2', 'player_page_path', player_path);
				u.set('rtp2httpd', 'iptv_v2', 'status_page_path', status_path);
				if (ext_m3u != '') {
					u.set('rtp2httpd', 'iptv_v2', 'external_m3u', ext_m3u);
					u.set('rtp2httpd', 'iptv_v2', 'external_m3u_update_interval', '' + clamp_int(eff_px.external_m3u_update_interval, 0, 86400, 7200));
					u.set('rtp2httpd', 'iptv_v2', 'use_relative_path_in_m3u', eff_px.use_relative_path_in_m3u ? '1' : '0');
				} else {
					u.delete('rtp2httpd', 'iptv_v2', 'external_m3u');
				}
			} else {
				u.set('rtp2httpd', 'iptv_v2', 'enabled', '0');
			}
			r2h_cfg_changed = true;
		}
	}
	if (px_enabled && px_backend == 'rtp2httpd' && !r2h_installed)
		push(warnings, 'rtp2httpd is not installed; install rtp2httpd to activate HTTP/TCP unicast proxying.');

	let udpxy_cfg_changed = false;
	if (access('/etc/config/udpxy', 'r')) {
		u.set('udpxy', 'iptv_v2', 'udpxy');
		if (px_enabled && px_backend == 'udpxy') {
			u.set('udpxy', 'iptv_v2', 'disabled', '0');
			u.set('udpxy', 'iptv_v2', 'respawn', '1');
			u.set('udpxy', 'iptv_v2', 'bind', eff_px.bind_lan_only ? 'br-lan' : '0.0.0.0');
			u.set('udpxy', 'iptv_v2', 'port', '' + px_port);
			u.set('udpxy', 'iptv_v2', 'source', mcast_dev || up_dev);
			u.set('udpxy', 'iptv_v2', 'max_clients', '' + clamp_int(eff_px.maxclients, 1, 500, 32));
		} else {
			u.set('udpxy', 'iptv_v2', 'disabled', '1');
		}
		udpxy_cfg_changed = true;
	} else if (px_enabled && px_backend == 'udpxy' && !access('/usr/bin/udpxy', 'x')) {
		push(warnings, 'udpxy is not installed; install udpxy or switch HTTP proxy backend to rtp2httpd.');
	}

	if (px_enabled && px_backend == 'msd_lite' && !access('/usr/bin/msd_lite', 'x'))
		push(warnings, 'msd_lite is not installed; install msd_lite or switch HTTP proxy backend to rtp2httpd.');

	/* 4. Persist IPTV v2 UCI state & mirror uplink summary into pon.iptv for v1 compatibility */
	u.set('rtl9617c_iptv_v2', 'uplink', 'uplink');
	u.set('rtl9617c_iptv_v2', 'uplink', 'mode', mode);
	u.set('rtl9617c_iptv_v2', 'uplink', 'upstream_tagged', up_tagged ? '1' : '0');
	if (up_vid != null) u.set('rtl9617c_iptv_v2', 'uplink', 'upstream_vid', '' + up_vid);
	else u.delete('rtl9617c_iptv_v2', 'uplink', 'upstream_vid');
	if (up_pcp != '') u.set('rtl9617c_iptv_v2', 'uplink', 'upstream_pcp', up_pcp);
	else u.delete('rtl9617c_iptv_v2', 'uplink', 'upstream_pcp');
	if (mcast_vid != null) u.set('rtl9617c_iptv_v2', 'uplink', 'mcast_vid', '' + mcast_vid);
	else u.delete('rtl9617c_iptv_v2', 'uplink', 'mcast_vid');
	if (mcast_pcp != '') u.set('rtl9617c_iptv_v2', 'uplink', 'mcast_pcp', mcast_pcp);
	else u.delete('rtl9617c_iptv_v2', 'uplink', 'mcast_pcp');
	if (mcast_ipaddr != '') u.set('rtl9617c_iptv_v2', 'uplink', 'mcast_ipaddr', mcast_ipaddr);
	else u.delete('rtl9617c_iptv_v2', 'uplink', 'mcast_ipaddr');
	if (clone_mac != '') u.set('rtl9617c_iptv_v2', 'uplink', 'macaddr', clone_mac);
	else u.delete('rtl9617c_iptv_v2', 'uplink', 'macaddr');
	if (length(lan_ports) > 0) u.set('rtl9617c_iptv_v2', 'uplink', 'lan_ports', lan_ports);
	else u.delete('rtl9617c_iptv_v2', 'uplink', 'lan_ports');
	if (length(moved_now) > 0) u.set('rtl9617c_iptv_v2', 'uplink', 'moved_lan_ports', moved_now);
	else u.delete('rtl9617c_iptv_v2', 'uplink', 'moved_lan_ports');
	if (down_vid != null) u.set('rtl9617c_iptv_v2', 'uplink', 'downstream_vid', '' + down_vid);
	else u.delete('rtl9617c_iptv_v2', 'uplink', 'downstream_vid');
	if (down_pcp != '') u.set('rtl9617c_iptv_v2', 'uplink', 'downstream_pcp', down_pcp);
	else u.delete('rtl9617c_iptv_v2', 'uplink', 'downstream_pcp');
	u.set('rtl9617c_iptv_v2', 'uplink', 'igmp_snooping', igmp_snooping ? '1' : '0');
	u.set('rtl9617c_iptv_v2', 'uplink', 'multicast_querier', mcast_querier ? '1' : '0');
	u.set('rtl9617c_iptv_v2', 'uplink', 'mcast_hw', mcast_hw ? '1' : '0');
	u.set('rtl9617c_iptv_v2', 'uplink', 'l3_omcproxy', l3_omcproxy ? '1' : '0');
	u.set('rtl9617c_iptv_v2', 'uplink', 'l3_proto', l3_proto);
	u.set('rtl9617c_iptv_v2', 'uplink', 'l3_ipaddr', l3_ipaddr);
	if (l3_gateway != '') u.set('rtl9617c_iptv_v2', 'uplink', 'l3_gateway', l3_gateway);
	else u.delete('rtl9617c_iptv_v2', 'uplink', 'l3_gateway');
	u.set('rtl9617c_iptv_v2', 'uplink', 'auth_type', auth_type);
	if (l3_vendorid != '') u.set('rtl9617c_iptv_v2', 'uplink', 'l3_vendorid', l3_vendorid);
	else u.delete('rtl9617c_iptv_v2', 'uplink', 'l3_vendorid');
	if (opt60_hex_raw != '') u.set('rtl9617c_iptv_v2', 'uplink', 'opt60_hex', opt60_hex_raw);
	else u.delete('rtl9617c_iptv_v2', 'uplink', 'opt60_hex');
	u.set('rtl9617c_iptv_v2', 'uplink', 'auth_algo', auth_algo);
	u.set('rtl9617c_iptv_v2', 'uplink', 'auth_vendor', auth_vendor);
	if (auth_user != '') u.set('rtl9617c_iptv_v2', 'uplink', 'auth_user', auth_user);
	else u.delete('rtl9617c_iptv_v2', 'uplink', 'auth_user');
	if (auth_pass != '') u.set('rtl9617c_iptv_v2', 'uplink', 'auth_pass', auth_pass);
	else u.delete('rtl9617c_iptv_v2', 'uplink', 'auth_pass');
	u.set('rtl9617c_iptv_v2', 'uplink', 'auth_template', auth_template || '{vendor}|{user}|{pass}');
	if (l3_hostname != '') u.set('rtl9617c_iptv_v2', 'uplink', 'l3_hostname', l3_hostname);
	else u.delete('rtl9617c_iptv_v2', 'uplink', 'l3_hostname');
	if (clientid != '') u.set('rtl9617c_iptv_v2', 'uplink', 'clientid', clientid);
	else u.delete('rtl9617c_iptv_v2', 'uplink', 'clientid');
	u.set('rtl9617c_iptv_v2', 'uplink', 'clientid_clone_mac', clientid_clone_mac ? '1' : '0');
	u.set('rtl9617c_iptv_v2', 'uplink', 'reqopts', reqopts);
	u.set('rtl9617c_iptv_v2', 'uplink', 'strict_reqopts', strict_reqopts ? '1' : '0');
	u.set('rtl9617c_iptv_v2', 'uplink', 'ip4table', '' + ip4table);
	u.set('rtl9617c_iptv_v2', 'uplink', 'sync_opt121_main', sync_opt121_main ? '1' : '0');
	if (l3_username != '') u.set('rtl9617c_iptv_v2', 'uplink', 'l3_username', l3_username);
	else u.delete('rtl9617c_iptv_v2', 'uplink', 'l3_username');
	if (l3_password != '') u.set('rtl9617c_iptv_v2', 'uplink', 'l3_password', l3_password);
	else u.delete('rtl9617c_iptv_v2', 'uplink', 'l3_password');
	if (l3_query_interval != '') u.set('rtl9617c_iptv_v2', 'uplink', 'l3_query_interval', l3_query_interval);
	else u.delete('rtl9617c_iptv_v2', 'uplink', 'l3_query_interval');

	if (px != null) {
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'http_proxy');
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'enabled', eff_px.enabled ? '1' : '0');
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'backend', px_backend);
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'port', '' + px_port);
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'bind_lan_only', eff_px.bind_lan_only ? '1' : '0');
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'profile', px_profile);
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'ring_buffer_kb', '' + clamp_int(eff_px.ring_buffer_kb, 256, 32768, 4096));
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'precache_kb', '' + clamp_int(eff_px.precache_kb, 0, 8192, 512));
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'drop_slow_clients', eff_px.drop_slow_clients != false ? '1' : '0');
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'igmp_version', '' + igmp_ver);
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'default_fcc', default_fcc);
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'fcc_timeout_ms', '' + clamp_int(eff_px.fcc_timeout_ms, 500, 15000, 4000));
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'bind_cpu', '' + clamp_int(eff_px.bind_cpu, 0, 15, 0));
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'workers', '' + clamp_int(eff_px.workers, 1, 8, 2));
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'maxclients', '' + clamp_int(eff_px.maxclients, 1, 128, 32));
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'zerocopy_on_send', eff_px.zerocopy_on_send ? '1' : '0');
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'udp_rcvbuf_size', '' + clamp_int(eff_px.udp_rcvbuf_size, 65536, 16777216, 1048576));
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'mcast_rejoin_interval', '' + clamp_int(eff_px.mcast_rejoin_interval, 0, 86400, 30));
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'fcc_enabled', eff_px.fcc_enabled ? '1' : '0');
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'fcc_listen_port_range', fcc_range);
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'rtsp_enabled', eff_px.rtsp_enabled ? '1' : '0');
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'rtsp_user_agent', trim('' + (eff_px.rtsp_user_agent ?? 'Lavf/60.16.100')));
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'r2h_token', r2h_token);
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'player_page_path', player_path);
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'status_page_path', status_path);
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'external_m3u', ext_m3u);
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'external_m3u_update_interval', '' + clamp_int(eff_px.external_m3u_update_interval, 0, 86400, 7200));
		u.set('rtl9617c_iptv_v2', 'http_proxy', 'use_relative_path_in_m3u', eff_px.use_relative_path_in_m3u ? '1' : '0');
	}

	if (m2 != null) {
		u.set('rtl9617c_iptv_v2', 'hw_m2u', 'hw_m2u');
		u.set('rtl9617c_iptv_v2', 'hw_m2u', 'enabled', m2.enabled ? '1' : '0');
		u.set('rtl9617c_iptv_v2', 'hw_m2u', 'pe_core', m2.pe_core == 0 ? '0' : '1');
		u.set('rtl9617c_iptv_v2', 'hw_m2u', 'rejoin_interval', '' + clamp_int(m2.rejoin_interval, 0, 3600, 60));
		u.set('rtl9617c_iptv_v2', 'hw_m2u', 'auto_cls', m2.auto_cls != false ? '1' : '0');
		u.set('rtl9617c_iptv_v2', 'hw_m2u', 'auto_joiner', m2.auto_joiner != false ? '1' : '0');
	}

	/* Mirror into pon.iptv if /etc/config/pon exists so v1 init script stays synchronized */
	let pon_exists = !!access('/etc/config/pon', 'r');
	if (pon_exists) {
		let v1_mode = (mode == 'l3_fusion') ? 'l3_proxy' : mode;
		u.set('pon', 'iptv', 'iptv');
		u.set('pon', 'iptv', 'mode', v1_mode);
		u.set('pon', 'iptv', 'upstream_tagged', up_tagged ? '1' : '0');
		if (up_vid != null) u.set('pon', 'iptv', 'upstream_vid', '' + up_vid);
		else u.delete('pon', 'iptv', 'upstream_vid');
		if (mcast_vid != null) u.set('pon', 'iptv', 'mcast_vid', '' + mcast_vid);
		else u.delete('pon', 'iptv', 'mcast_vid');
		if (length(moved_now) > 0) u.set('pon', 'iptv', 'moved_lan_ports', moved_now);
		else u.delete('pon', 'iptv', 'moved_lan_ports');
		u.set('pon', 'iptv', 'mcast_hw', mcast_hw ? '1' : '0');
		u.commit('pon');
	}

	/* 5. Hardware multicast engine & QoS v2 idle-drop CLS 111 guard */
	let qos_v2_changed = false;
	if (mode != 'off' && mcast_hw) {
		if (access(MCAST_HW_PARAM, 'w'))
			write_line(MCAST_HW_PARAM, '1');
		if (access('/etc/config/rtl9617c_qos_v2', 'r') && u.get('rtl9617c_qos_v2', 'global')) {
			u.set('rtl9617c_qos_v2', 'global', 'mcast_hw', '1');
			if (u.get('rtl9617c_qos_v2', 'global', 'wan_mcast_drop') == '1') {
				u.set('rtl9617c_qos_v2', 'global', 'wan_mcast_drop', '0');
				push(warnings, 'Disabled QoS v2 WAN idle multicast drop rule (CLS 111) so IPTV multicast streams can enter.');
			}
			qos_v2_changed = true;
		}
	}

	u.commit('network');
	u.commit('firewall');
	u.commit('rtl9617c_iptv_v2');
	if (omc_cfg_exists)
		u.commit('omcproxy');
	if (r2h_cfg_changed)
		u.commit('rtp2httpd');
	if (udpxy_cfg_changed)
		u.commit('udpxy');
	if (qos_v2_changed)
		u.commit('rtl9617c_qos_v2');

	return {
		ok: true,
		mode: mode,
		br_lan_changed: br_lan_changed,
		qos_v2_changed: qos_v2_changed,
		r2h_active: px_enabled && px_backend == 'rtp2httpd' && r2h_installed,
		omc_active: mode == 'l3_fusion' && l3_omcproxy && omc_installed,
		omc_has_proxies: omc_has_proxies,
		warnings: warnings
	};
}

export function import_from_v1(u) {
	if (!access('/etc/config/pon', 'r'))
		return { ok: false, error: 'IPTV v1 configuration (/etc/config/pon) not found' };
	let v1 = u.get_all('pon', 'iptv');
	if (!v1 || !v1.mode)
		return { ok: false, error: 'No IPTV v1 configuration present in pon.iptv' };

	let mode = (v1.mode == 'l3_proxy') ? 'l3_fusion' : v1.mode;
	if (index(['off', 'dedicated', 'single_line', 'l3_fusion'], mode) < 0)
		mode = 'off';

	u.set('rtl9617c_iptv_v2', 'uplink', 'uplink');
	u.set('rtl9617c_iptv_v2', 'uplink', 'mode', mode);
	for (let k in ['upstream_tagged', 'upstream_vid', 'upstream_pcp', 'mcast_vid',
		       'downstream_vid', 'downstream_pcp', 'igmp_snooping', 'multicast_querier',
		       'mcast_hw', 'l3_proto', 'l3_ipaddr', 'l3_vendorid', 'l3_hostname',
		       'l3_username', 'l3_password', 'l3_query_interval']) {
		if (v1[k] != null && v1[k] != '')
			u.set('rtl9617c_iptv_v2', 'uplink', k, v1[k]);
		else
			u.delete('rtl9617c_iptv_v2', 'uplink', k);
	}
	if (v1.lan_ports != null)
		u.set('rtl9617c_iptv_v2', 'uplink', 'lan_ports', as_list(v1.lan_ports));
	if (v1.moved_lan_ports != null)
		u.set('rtl9617c_iptv_v2', 'uplink', 'moved_lan_ports', as_list(v1.moved_lan_ports));
	u.set('rtl9617c_iptv_v2', 'uplink', 'l3_omcproxy', '1');
	u.commit('rtl9617c_iptv_v2');

	return { ok: true, imported_mode: mode };
}

function alloc_named_section(u, pkg, stype, prefix) {
	u.load(pkg);
	for (let i = 1; i <= 1024; i++) {
		let cand = prefix + i;
		if (!u.get(pkg, cand)) {
			u.set(pkg, cand, stype);
			return cand;
		}
	}
	return null;
}

export function save_m2u_rule(u, req_rule) {
	let vr = validate_m2u_rule(req_rule, get_lan_mac());
	if (!vr.ok)
		return vr;
	let r = vr.rule;
	u.load('rtl9617c_iptv_v2');
	let sid = req_rule.id && match('' + req_rule.id, /^[A-Za-z0-9_]+$/) ? ('' + req_rule.id) : null;
	if (!sid) {
		let cnt = 0;
		u.foreach('rtl9617c_iptv_v2', 'm2u_rule', function() { cnt++; });
		if (cnt >= M2U_RULE_MAX)
			return { ok: false, error: sprintf('Maximum %d PE M2U rules allowed', M2U_RULE_MAX) };
		sid = alloc_named_section(u, 'rtl9617c_iptv_v2', 'm2u_rule', 'm2u_');
		if (!sid)
			return { ok: false, error: 'Failed to allocate M2U rule ID' };
	} else {
		u.set('rtl9617c_iptv_v2', sid, 'm2u_rule');
	}
	u.set('rtl9617c_iptv_v2', sid, 'name', r.name);
	u.set('rtl9617c_iptv_v2', sid, 'enabled', r.enabled ? '1' : '0');
	u.set('rtl9617c_iptv_v2', sid, 'group_ip', r.group_ip);
	u.set('rtl9617c_iptv_v2', sid, 'group_port', '' + r.group_port);
	u.set('rtl9617c_iptv_v2', sid, 'dst_ip', r.dst_ip);
	u.set('rtl9617c_iptv_v2', sid, 'dst_port', '' + r.dst_port);
	u.set('rtl9617c_iptv_v2', sid, 'dst_mac', r.dst_mac);
	u.set('rtl9617c_iptv_v2', sid, 'src_mac', r.src_mac);
	u.set('rtl9617c_iptv_v2', sid, 'out_ldpid', '' + r.out_ldpid);
	u.set('rtl9617c_iptv_v2', sid, 'strip_rtp', r.strip_rtp ? '1' : '0');
	u.set('rtl9617c_iptv_v2', sid, 'vid', '' + r.vid);
	u.set('rtl9617c_iptv_v2', sid, 'out_vid', '' + r.out_vid);
	u.commit('rtl9617c_iptv_v2');
	return { ok: true, id: sid };
}

export function delete_m2u_rule(u, sid) {
	if (!sid || !match('' + sid, /^[A-Za-z0-9_]+$/))
		return { ok: false, error: 'Invalid rule ID' };
	u.load('rtl9617c_iptv_v2');
	if (!u.get('rtl9617c_iptv_v2', sid))
		return { ok: false, error: 'Rule not found' };
	u.delete('rtl9617c_iptv_v2', sid);
	u.commit('rtl9617c_iptv_v2');
	return { ok: true };
}

export function save_channel(u, ch) {
	if (type(ch) != 'object')
		return { ok: false, error: 'Invalid channel object' };
	let group_ip = trim('' + (ch.group_ip ?? ''));
	if (!valid_mcast_ipv4(group_ip))
		return { ok: false, error: 'Channel multicast IP must be in 224.0.0.0/4' };
	let group_port = valid_port(ch.group_port, false);
	if (group_port == null)
		return { ok: false, error: 'Channel UDP port must be 1-65535' };
	let name = trim('' + (ch.name ?? ''));
	if (name == '' || length(name) > 64)
		return { ok: false, error: 'Channel name is required (max 64 chars)' };
	let category = trim('' + (ch.category ?? 'IPTV'));
	if (length(category) > 32)
		category = substr(category, 0, 32);
	let proto = (ch.proto == 'udp') ? 'udp' : 'rtp';
	u.load('rtl9617c_iptv_v2');
	let sid = ch.id && match('' + ch.id, /^[A-Za-z0-9_]+$/) ? ('' + ch.id) : null;
	if (!sid) {
		sid = alloc_named_section(u, 'rtl9617c_iptv_v2', 'channel', 'ch_');
		if (!sid)
			return { ok: false, error: 'Failed to allocate channel ID' };
	} else {
		u.set('rtl9617c_iptv_v2', sid, 'channel');
	}
	u.set('rtl9617c_iptv_v2', sid, 'name', name);
	u.set('rtl9617c_iptv_v2', sid, 'category', category || 'IPTV');
	u.set('rtl9617c_iptv_v2', sid, 'proto', proto);
	u.set('rtl9617c_iptv_v2', sid, 'group_ip', group_ip);
	u.set('rtl9617c_iptv_v2', sid, 'group_port', '' + group_port);
	u.commit('rtl9617c_iptv_v2');
	return { ok: true, id: sid };
}

export function delete_channel(u, sid) {
	if (!sid || !match('' + sid, /^[A-Za-z0-9_]+$/))
		return { ok: false, error: 'Invalid channel ID' };
	u.load('rtl9617c_iptv_v2');
	if (!u.get('rtl9617c_iptv_v2', sid))
		return { ok: false, error: 'Channel not found' };
	u.delete('rtl9617c_iptv_v2', sid);
	u.commit('rtl9617c_iptv_v2');
	return { ok: true };
}
