#!/usr/bin/ucode
// SPDX-License-Identifier: GPL-2.0-or-later
'use strict';

import * as iptv from 'rtl9617c.iptv_v2';

let passed = 0, failed = 0;

function assert_eq(name, actual, expected) {
	if (actual === expected) {
		passed++;
	} else {
		failed++;
		warn(`FAIL [${name}]: expected ${sprintf('%J', expected)}, got ${sprintf('%J', actual)}\n`);
	}
}

function assert_true(name, cond) {
	if (cond) {
		passed++;
	} else {
		failed++;
		warn(`FAIL [${name}]: condition false\n`);
	}
}

/* 1. VLAN / PCP / IP / Port / MAC / URL validators */
assert_eq('vid_valid_1', iptv.valid_vid('43'), 43);
assert_eq('vid_valid_max', iptv.valid_vid(4094), 4094);
assert_eq('vid_zero_bad', iptv.valid_vid(0), null);
assert_eq('vid_high_bad', iptv.valid_vid(4095), null);
assert_eq('vid_alpha_bad', iptv.valid_vid('43a'), null);

assert_eq('pcp_empty', iptv.valid_pcp(''), '');
assert_eq('pcp_4', iptv.valid_pcp('4'), '4');
assert_eq('pcp_8_bad', iptv.valid_pcp('8'), null);

assert_true('mcast_ip_ok', iptv.valid_mcast_ipv4('239.45.3.209'));
assert_true('mcast_ip_224', iptv.valid_mcast_ipv4('224.0.1.1'));
assert_true('mcast_ip_unicast_bad', !iptv.valid_mcast_ipv4('192.168.1.50'));
assert_true('mcast_ip_leading_zero_bad', !iptv.valid_mcast_ipv4('239.045.3.1'));

assert_true('unicast_ok', iptv.valid_unicast_ipv4('192.168.1.50'));
assert_true('unicast_mcast_bad', !iptv.valid_unicast_ipv4('239.1.1.1'));
assert_true('unicast_bcast_bad', !iptv.valid_unicast_ipv4('255.255.255.255'));
assert_true('unicast_zero_bad', !iptv.valid_unicast_ipv4('0.0.0.0'));

assert_true('cidr_ok', iptv.valid_ipv4_cidr('10.254.254.2/30'));
assert_true('cidr_bad_plen', !iptv.valid_ipv4_cidr('10.254.254.2/33'));
assert_true('cidr_bad_no_mask', !iptv.valid_ipv4_cidr('10.254.254.2'));

assert_eq('port_ok', iptv.valid_port('5140', false), 5140);
assert_eq('port_zero_disallow', iptv.valid_port('0', false), null);
assert_eq('port_zero_allow', iptv.valid_port('0', true), 0);
assert_eq('port_range_ok', iptv.valid_port_range('40000-40100'), '40000-40100');
assert_eq('port_range_inverted_bad', iptv.valid_port_range('40100-40000'), null);
assert_eq('port_range_priv_bad', iptv.valid_port_range('80-90'), null);

assert_eq('mac_norm', iptv.valid_mac('AA:BB:CC:DD:EE:FF'), 'aa:bb:cc:dd:ee:ff');
assert_eq('mac_zero_bad', iptv.valid_mac('00:00:00:00:00:00'), null);
assert_eq('mac_short_bad', iptv.valid_mac('aa:bb:cc'), null);

assert_eq('token_ok', iptv.valid_token('my_Token-1.2'), 'my_Token-1.2');
assert_eq('token_bad_shell', iptv.valid_token('abc;rm -rf /'), null);
assert_eq('path_ok', iptv.valid_http_path('/player', '/player'), '/player');
assert_eq('path_bad', iptv.valid_http_path('player', '/player'), null);
assert_eq('m3u_http_ok', iptv.valid_m3u_url('https://example.com/iptv.m3u'), 'https://example.com/iptv.m3u');
assert_eq('m3u_file_ok', iptv.valid_m3u_url('file:///etc/iptv.m3u'), 'file:///etc/iptv.m3u');
assert_eq('m3u_bad_scheme', iptv.valid_m3u_url('javascript:alert(1)'), null);

/* 2. M2U rule validation + command builders */
let vr = iptv.validate_m2u_rule({
	name: 'CCTV-4K',
	group_ip: '239.45.3.209',
	group_port: 5140,
	dst_ip: '192.168.1.50',
	dst_port: 6140,
	dst_mac: 'AA:BB:CC:DD:EE:01',
	out_ldpid: 1,
	strip_rtp: true,
	vid: 51,
	out_vid: 0
}, '10:20:30:40:50:60');
assert_true('m2u_rule_ok', vr.ok);
assert_eq('m2u_cmd', iptv.build_m2u_cmd(3, vr.rule),
	'add 3 239.45.3.209 5140 192.168.1.50 6140 aa:bb:cc:dd:ee:01 10:20:30:40:50:60 1 1 51 0');
assert_eq('cls_cmd_with_vid', iptv.build_cls_cmd(80, '239.45.3.209', 5140, 51, 1),
	'add profile=wan slot=80 pri=14 rslt=1 dst=239.45.3.209/32 proto=udp dport=5140 mc=1 vid=51 action=redirect ldpid=pe1 deepq=0');
assert_eq('cls_cmd_no_vid_pe0', iptv.build_cls_cmd(81, '239.45.3.209', 5140, 0, 0),
	'add profile=wan slot=81 pri=14 rslt=1 dst=239.45.3.209/32 proto=udp dport=5140 mc=1 action=redirect ldpid=pe0 deepq=0');

let vr_bad = iptv.validate_m2u_rule({
	group_ip: '192.168.1.1',
	group_port: 5140,
	dst_ip: '192.168.1.50',
	dst_mac: 'aa:bb:cc:dd:ee:01'
}, '10:20:30:40:50:60');
assert_true('m2u_reject_non_mcast_group', !vr_bad.ok);

/* 3. Sysfs / debugfs telemetry parsers */
let m2u_parsed = iptv.parse_m2u_rules_raw(
	'rule[0] group=239.45.3.209:5140 dst=192.168.1.50:5140 dmac=aa:bb:cc:dd:ee:01 smac=10:20:30:40:50:60 ldpid=1 strip_rtp=1 vid=51 out_vid=0 pkts=12345 bytes=16246020 drops=0\n'
);
assert_eq('parse_m2u_len', length(m2u_parsed), 1);
assert_eq('parse_m2u_pkts', m2u_parsed[0].packets, 12345);
assert_eq('parse_m2u_bytes', m2u_parsed[0].bytes, 16246020);
assert_eq('parse_m2u_strip', m2u_parsed[0].strip_rtp, true);

let cls_parsed = iptv.parse_cls_raw(
	'wan_rows=2/112 lan_rows=0/112 reserved_tunnel_rows=0..15,128..143\n' +
	'rule profile=wan slot=80 hw_row=96 type=v4 pri=14 rslt=1 dst=239.45.3.209/32 proto=17 dport=5140-5140 vid=51 action=redirect ldpid=21 deepq=0 continue=0\n' +
	'rule profile=wan slot=111 hw_row=127 type=v4 pri=1 rslt=1 dst=224.0.0.0/4 action=drop\n'
);
assert_eq('parse_cls_wan_used', cls_parsed.summary.wan_used, 2);
assert_eq('parse_cls_rules_cnt', length(cls_parsed.rules), 2);
assert_eq('parse_cls_slot0', cls_parsed.rules[0].slot, 80);
assert_eq('parse_cls_ldpid0', cls_parsed.rules[0].ldpid, '21');

let hw_parsed = iptv.parse_mcast_hw_raw(
	'ready=1 last: init\n' +
	'mce_hw: in=4000 out=8000 zero_drop=0 err=0x00000000 ctl=0x0\n' +
	'port_map: lan1=0 lan2=1 lan3=2 lan4=3\n' +
	'group 239.45.3.209 vid=51 mcgid=12 mce=4 host=0 non_hw=0 ports=lan1,lan2\n'
);
assert_true('parse_hw_ready', hw_parsed.mce_ready);
assert_eq('parse_hw_out', hw_parsed.mce_out, 8000);
assert_eq('parse_hw_portmap_lan2', hw_parsed.port_map.lan2, 1);
assert_eq('parse_hw_mdb_cnt', length(hw_parsed.mdb_groups), 1);

/* 4. Neighbor / ARP / FDB LDPID resolution */
let arp_raw =
	'IP address       HW type     Flags       HW address            Mask     Device\n' +
	'192.168.1.50     0x1         0x2         aa:bb:cc:dd:ee:01     *        br-lan\n' +
	'192.168.1.51     0x1         0x2         aa:bb:cc:dd:ee:02     *        br-lan\n' +
	'192.168.1.99     0x1         0x0         00:00:00:00:00:00     *        br-lan\n';
let leases_raw = '1799999999 aa:bb:cc:dd:ee:01 192.168.1.50 AppleTV-Living *\n';
let fdb_raw =
	'aa:bb:cc:dd:ee:01 dev lan2 master br-lan\n' +
	'aa:bb:cc:dd:ee:02 dev phy0-ap0 master br-lan\n';
let nbs = iptv.parse_neighbors_raw(arp_raw, leases_raw, fdb_raw, { lan1: 0, lan2: 1, lan3: 2, lan4: 3 });
assert_eq('nb_count', length(nbs), 2);
assert_eq('nb0_host', nbs[0].hostname, 'AppleTV-Living');
assert_eq('nb0_ldpid_wired', nbs[0].ldpid, 1);
assert_eq('nb1_ldpid_wifi_l3fe', nbs[1].ldpid, 25);

/* 4b. BusyBox brctl showmacs fallback when ip-bridge is absent */
let brctl_raw =
	'port no\tmac addr\t\tis local?\tageing timer\n' +
	'  2\t60:cf:84:8a:45:87\tno\t\t   0.01\n' +
	'  1\t70:37:8e:3f:6d:b0\tyes\t\t   0.00\n';
let arp_b =
	'IP address       HW type     Flags       HW address            Mask     Device\n' +
	'192.168.1.121    0x1         0x2         60:cf:84:8a:45:87     *        br-lan\n';
let nbs_b = iptv.parse_neighbors_raw(arp_b, '', '', {}, brctl_raw, { '1': 'lan1', '2': 'lan2' });
assert_eq('nb_brctl_port', nbs_b[0].port, 'lan2');
assert_eq('nb_brctl_ldpid', nbs_b[0].ldpid, 1);

/* 5. Proxy URL builder & M3U generator */
assert_eq('url_r2h_tok',
	iptv.build_proxy_url('192.168.2.254', 5140, 'rtp', '239.45.3.209', 5140, 'rtp2httpd', 'secret99'),
	'http://192.168.2.254:5140/rtp/239.45.3.209:5140?r2h-token=secret99');
assert_eq('url_rtl_msd_fcc_tok',
	iptv.build_proxy_url('192.168.2.254', 5140, 'rtp', '239.45.3.209', 5140, 'rtl9617c_msd', 'tok88', '10.1.2.3:8027'),
	'http://192.168.2.254:5140/rtp/239.45.3.209:5140?fcc=10.1.2.3:8027&token=tok88');
assert_eq('url_msd',
	iptv.build_proxy_url('192.168.2.254', 7088, 'rtp', '239.45.3.209', 5140, 'msd_lite', 'ignored'),
	'http://192.168.2.254:7088/udp/239.45.3.209:5140');

let m3u_http = iptv.generate_m3u([
	{ name: 'CCTV-1 4K', category: '4K', proto: 'rtp', group_ip: '239.45.3.209', group_port: 5140 }
], { mode: 'http', host: '192.168.2.254', port: 5140, backend: 'rtl9617c_msd', token: 'abc', default_fcc: '10.1.2.3:8027' });
assert_true('m3u_has_header', index(m3u_http, '#EXTM3U\n') == 0);
assert_true('m3u_has_fcc_tok_url', index(m3u_http, 'http://192.168.2.254:5140/rtp/239.45.3.209:5140?fcc=10.1.2.3:8027&token=abc') > 0);

let m3u_mc = iptv.generate_m3u([
	{ name: 'CCTV-1 4K', category: '4K', proto: 'rtp', group_ip: '239.45.3.209', group_port: 5140 }
], { mode: 'mcast' });
assert_true('m3u_mcast_url', index(m3u_mc, 'rtp://239.45.3.209:5140') > 0);

/* 6. RFC 1321 MD5, Option 60 / 61 / 121 & MSD status telemetry */
assert_eq('md5_empty', iptv.md5_hex(''), 'd41d8cd98f00b204e9800998ecf8427e');
assert_eq('md5_a', iptv.md5_hex('a'), '0cc175b9c0f1b6a831c399e269772661');
assert_eq('md5_abc', iptv.md5_hex('abc'), '900150983cd24fb0d6963f7d28e17f72');
assert_eq('md5_msg_digest', iptv.md5_hex('message digest'), 'f96b697d7cb7938d525a2f31aaf161d0');
assert_eq('md5_test1234', iptv.md5_hex('test1234'), '16d7a4fca7442dda3ad93c9a726597e4');

assert_eq('ascii_hex', iptv.ascii_to_hex('CTC'), '435443');
assert_eq('norm_hex_0x3c', iptv.normalize_hex('0x3c:43:54:43'), '435443');
assert_eq('norm_hex_60', iptv.normalize_hex('60:435443'), '435443');
assert_eq('norm_hex_odd_bad', iptv.normalize_hex('435'), null);
assert_eq('norm_hex_char_bad', iptv.normalize_hex('43zz'), null);

assert_eq('reqopts_ok', iptv.valid_reqopts('1, 3, 6 121 249 121'), '1 3 6 121 249');
assert_eq('reqopts_bad_range', iptv.valid_reqopts('1 255'), null);
assert_eq('reqopts_bad_text', iptv.valid_reqopts('1 foo'), null);

assert_eq('ip_port_ok', iptv.valid_ip_port('10.1.2.3:8027'), '10.1.2.3:8027');
assert_eq('ip_port_empty', iptv.valid_ip_port(''), '');
assert_eq('ip_port_bad_mcast', iptv.valid_ip_port('239.1.1.1:8027'), null);
assert_eq('ip_port_bad_port', iptv.valid_ip_port('10.1.2.3:70000'), null);

let o_none = iptv.build_option60_hex({ auth_type: 'none' }, 'aa:bb:cc:dd:ee:ff');
assert_true('opt60_none_ok', o_none.ok && o_none.hex == '');

let o_ascii = iptv.build_option60_hex({ auth_type: 'ascii', l3_vendorid: 'CTCIPTV' }, 'aa:bb:cc:dd:ee:ff');
assert_true('opt60_ascii_ok', o_ascii.ok && o_ascii.hex == '43544349505456');

let o_hex = iptv.build_option60_hex({ auth_type: 'hex', opt60_hex: '0x3c:435443' }, 'aa:bb:cc:dd:ee:ff');
assert_true('opt60_hex_ok', o_hex.ok && o_hex.hex == '435443');

let o_hex_bad = iptv.build_option60_hex({ auth_type: 'hex', opt60_hex: 'nothex' }, 'aa:bb:cc:dd:ee:ff');
assert_true('opt60_hex_bad', !o_hex_bad.ok);

let o_plain = iptv.build_option60_hex({
	auth_type: 'auth', auth_algo: 'plain', auth_vendor: 'CTCIPTV',
	auth_user: 'u1', auth_pass: 'p1', auth_template: '{vendor}|{user}|{pass}|{mac_raw}|{ts}'
}, 'AA:BB:CC:DD:EE:FF', 1700000000);
assert_true('opt60_plain_ok', o_plain.ok && o_plain.text == 'CTCIPTV|u1|p1|aabbccddeeff|1700000000');
assert_eq('opt60_plain_hex', o_plain.hex, iptv.ascii_to_hex('CTCIPTV|u1|p1|aabbccddeeff|1700000000'));

let o_md5p = iptv.build_option60_hex({
	auth_type: 'auth', auth_algo: 'md5_pass', auth_vendor: 'CU',
	auth_user: 'test', auth_pass: 'abc', auth_template: '{vendor}|{user}|{pass}'
}, 'aa:bb:cc:dd:ee:ff');
assert_eq('opt60_md5p_text', o_md5p.text, 'CU|test|900150983cd24fb0d6963f7d28e17f72');

let o_tlv_plain = iptv.build_option60_hex({
	auth_type: 'auth', auth_algo: 'tlv_plain', auth_vendor: 'CTC',
	auth_user: 'u1', auth_pass: 'p1'
}, 'aa:bb:cc:dd:ee:ff');
assert_eq('opt60_tlv_plain', o_tlv_plain.hex, '4354430102753102027031');

let o_tlv_md5 = iptv.build_option60_hex({
	auth_type: 'auth', auth_algo: 'tlv_md5', auth_vendor: 'CTCIPTV',
	auth_user: 'test', auth_pass: '1234'
}, 'aa:bb:cc:dd:ee:ff');
assert_eq('opt60_tlv_md5', o_tlv_md5.hex, '43544349505456010474657374021016d7a4fca7442dda3ad93c9a726597e4');

assert_eq('cid_mac_clone', iptv.build_clientid_hex('', true, 'AA:BB:CC:DD:EE:FF'), '01aabbccddeeff');
assert_eq('cid_explicit_hex', iptv.build_clientid_hex('01:11:22:33', true, 'aa:bb:cc:dd:ee:ff'), '01112233');
assert_eq('cid_ascii_fallback', iptv.build_clientid_hex('STB01', false, ''), '5354423031');

let lparse = iptv.parse_lease_and_opt121_raw(
	'action=bound\nip=10.20.30.40\nsubnet=255.255.255.0\nrouter=10.20.30.1\nip4table=108\nopt121_count=2\n',
	'10.100.0.0/16 10.20.30.1\n182.138.0.0/16 10.20.30.1\n'
);
assert_eq('lease_ip', lparse.lease.ip, '10.20.30.40');
assert_eq('lease_opt121_len', length(lparse.routes), 2);
assert_eq('lease_opt121_r0', lparse.routes[0].dest, '10.100.0.0/16');

let msd_st = iptv.parse_msd_status_raw('{"running":true,"pid":4321,"active_channels":1,"total_kbps":15200,"channels":[{"group":"239.45.3.209:5140","mode":"fcc_burst","clients":2,"kbps":15200,"bytes":1048576}],"clients":[]}');
assert_true('msd_st_ok', msd_st && msd_st.running === true && msd_st.total_kbps === 15200);
assert_eq('msd_st_ch0_mode', msd_st.channels[0].mode, 'fcc_burst');
assert_eq('msd_st_invalid', iptv.parse_msd_status_raw('{bad json'), null);

/* 7. Stock omcproxy placeholder detection & pruning */
assert_true('omc_stock_wan', iptv.is_stock_omcproxy_section({
	'.anonymous': true, '.name': 'cfg014d9f', scope: 'global', uplink: 'wan', downlink: ['lan']
}));
assert_true('omc_stock_wan6', iptv.is_stock_omcproxy_section({
	'.anonymous': true, '.name': 'cfg024d9f', scope: 'global', uplink: 'wan6', downlink: 'lan'
}));
assert_true('omc_keep_named', !iptv.is_stock_omcproxy_section({
	'.anonymous': false, '.name': 'iptv_proxy', scope: 'global', uplink: 'wan', downlink: ['lan']
}));
assert_true('omc_keep_custom_scope', !iptv.is_stock_omcproxy_section({
	'.anonymous': true, '.name': 'cfg034d9f', scope: 'organization', uplink: 'wan', downlink: ['lan']
}));
assert_true('omc_keep_custom_opt', !iptv.is_stock_omcproxy_section({
	'.anonymous': true, '.name': 'cfg044d9f', scope: 'global', uplink: 'wan', downlink: ['lan'], fast_leave: '1'
}));
assert_true('omc_keep_multi_dl', !iptv.is_stock_omcproxy_section({
	'.anonymous': true, '.name': 'cfg054d9f', scope: 'global', uplink: 'wan', downlink: ['lan', 'guest']
}));
assert_true('omc_keep_iptv_uplink', !iptv.is_stock_omcproxy_section({
	'.anonymous': true, '.name': 'cfg064d9f', scope: 'global', uplink: 'iptv', downlink: ['lan']
}));

function make_mock_uci(sections) {
	let deleted = [];
	return {
		deleted: deleted,
		foreach: function(pkg, stype, cb) {
			if (pkg == 'omcproxy' && stype == 'proxy')
				for (let s in sections)
					cb(s);
		},
		delete: function(pkg, sname) {
			if (pkg == 'omcproxy')
				push(deleted, sname);
		}
	};
}

let mock_stock_only = make_mock_uci([
	{ '.anonymous': true, '.name': 'cfg01', scope: 'global', uplink: 'wan', downlink: ['lan'] },
	{ '.anonymous': true, '.name': 'cfg02', scope: 'global', uplink: 'wan6', downlink: ['lan'] }
]);
let pr_stock = iptv.prune_stock_omcproxy(mock_stock_only);
assert_eq('omc_prune_stock_removed', pr_stock.removed, 2);
assert_eq('omc_prune_stock_remaining', pr_stock.remaining, 0);
assert_eq('omc_prune_stock_deleted_len', length(mock_stock_only.deleted), 2);

let mock_mixed = make_mock_uci([
	{ '.anonymous': true, '.name': 'cfg01', scope: 'global', uplink: 'wan', downlink: ['lan'] },
	{ '.anonymous': false, '.name': 'iptv_proxy', scope: 'organization', uplink: 'iptv', downlink: ['lan'] },
	{ '.anonymous': true, '.name': 'cfg03', scope: 'global', uplink: 'wan', downlink: ['lan'], query_interval: '30' }
]);
let pr_mixed = iptv.prune_stock_omcproxy(mock_mixed);
assert_eq('omc_prune_mixed_removed', pr_mixed.removed, 1);
assert_eq('omc_prune_mixed_remaining', pr_mixed.remaining, 2);
assert_eq('omc_prune_mixed_deleted_0', mock_mixed.deleted[0], 'cfg01');

if (failed > 0) {
	warn(sprintf('test_iptv_v2: %d passed, %d FAILED\n', passed, failed));
	exit(1);
}
printf('test_iptv_v2: %d/%d assertions PASSED\n', passed, passed);
exit(0);
