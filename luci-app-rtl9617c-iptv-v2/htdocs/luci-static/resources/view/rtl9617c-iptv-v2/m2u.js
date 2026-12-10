'use strict';
'require view';
'require dom';
'require poll';
'require ui';
'require rtl9617c-iptv-v2.common as iptv';

return view.extend({
	handleSave: null,
	handleSaveApply: null,
	handleReset: null,

	load: function() {
		iptv.ensureCss();
		return Promise.all([
			iptv.callStatus(),
			iptv.callGetNeighbors()
		]);
	},

	render: function(loaded) {
		var state = (loaded && loaded[0]) || {};
		var nbData = (loaded && loaded[1]) || {};
		var neighbors = nbData.neighbors || [];
		var portMap = (nbData.port_map && Object.keys(nbData.port_map).length)
			? nbData.port_map
			: ((state.hw && state.hw.port_map) || {});
		var lanMac = nbData.lan_mac || (state.config && state.config.env && state.config.env.lan_mac) || '';

		var cfgForm = Object.assign({}, (state.config && state.config.hw_m2u) || {});
		var newRule = {
			name: '',
			enabled: true,
			group_ip: '',
			group_port: '5140',
			dst_ip: '',
			dst_port: '5140',
			dst_mac: '',
			src_mac: lanMac,
			out_ldpid: 25,
			strip_rtp: true,
			vid: 0,
			out_vid: 0
		};
		var busy = false;

		var topHost = E('div');
		var cfgHost = E('div');
		var addHost = E('div');
		var tblHost = E('div');

		function renderTop() {
			var pe = state.pe || {};
			var hw = state.hw || {};
			var bk = state.backends || {};
			var mode = (state.config && state.config.uplink && state.config.uplink.mode) || 'off';
			var banners = [];

			if (pe.wfo_managed) {
				banners.push(E('div', { 'class': 'ri-banner is-warn' }, [
					E('div', { 'class': 'ri-banner-body' }, [
						E('div', { 'class': 'ri-banner-title' }, _('PE0/PE1 Currently Owned by Wireless WFO')),
						E('div', {}, _('This wireless ONT runs pe-radio.bin on PE0/PE1 to accelerate Wi-Fi 6/7. PE 0-CPU M2U is available on wired ONTs (e.g. PT1500) or after switching PE mode to Wired Offload in the PE Dashboard.'))
					])
				]));
			} else if (!pe.driver_loaded) {
				banners.push(E('div', { 'class': 'ri-banner is-warn' }, [
					E('div', { 'class': 'ri-banner-body' }, [
						E('div', { 'class': 'ri-banner-title' }, _('rtl9617c-pe Driver Not Loaded')),
						E('div', {}, _('Install rtl9617c-pe-offload (v3.2.0+) to enable Taroko PE0/PE1 0% ARM CPU hardware M2U offload.'))
					])
				]));
			} else if (mode !== 'l3_fusion') {
				banners.push(E('div', { 'class': 'ri-banner is-info' }, [
					E('div', { 'class': 'ri-banner-body' }, [
						E('div', { 'class': 'ri-banner-title' }, _('Switch Uplink to "All-in-One L3 Fusion" to Activate')),
						E('div', {}, _('You can pre-configure PE M2U rules below; they activate automatically once Overview & Topology mode is set to All-in-One L3 Fusion.'))
					])
				]));
			}

			var cores = pe.cores || [];
			var cards = cores.map(function(c) {
				var cls = c.m2u_active ? 'is-good' : (c.mode === 'wifi_wfo' ? 'is-warn' : '');
				var badge = c.m2u_active ? _('M2U Online · 0% CPU') : (c.mode === 'wifi_wfo' ? _('Wi-Fi WFO') : (c.state || _('Off')));
				return E('div', { 'class': 'ri-kpi ' + cls }, [
					E('div', { 'class': 'ri-kpi-head' }, [
						E('span', { 'class': 'ri-kpi-label' }, 'Taroko PE' + c.core + ' (800 MHz)'),
						E('span', { 'class': 'ri-pill ' + cls }, badge)
					]),
					E('div', { 'class': 'ri-kpi-value' }, iptv.fmtCount(c.m2u_packets || 0) + ' pkts'),
					E('div', { 'class': 'ri-kpi-sub' },
						iptv.fmtBytes(c.m2u_bytes || 0) + ' · ' +
						_('Drops') + ': ' + (c.m2u_drops || 0) + ' · ' +
						_('PE Util') + ': ' + ((Number(c.util_permille || 0)) / 10).toFixed(1) + '%')
				]);
			});

			cards.push(E('div', { 'class': 'ri-kpi ' + ((hw.m2u_cls_rules && hw.m2u_cls_rules.length) ? 'is-info' : '') }, [
				E('div', { 'class': 'ri-kpi-head' }, [
					E('span', { 'class': 'ri-kpi-label' }, _('L3FE CLS TCAM (Slots 80-95)')),
					E('span', { 'class': 'ri-pill is-info' }, (hw.m2u_cls_rules ? hw.m2u_cls_rules.length : 0) + ' / 16')
				]),
				E('div', { 'class': 'ri-kpi-value' }, (hw.m2u_cls_rules ? hw.m2u_cls_rules.length : 0) + ' ' + _('Active Steers')),
				E('div', { 'class': 'ri-kpi-sub' }, _('Hardware redirects UDP multicast straight to PE0/PE1'))
			]));

			var jRun = bk.m2u_joiner && bk.m2u_joiner.running;
			cards.push(E('div', { 'class': 'ri-kpi ' + (jRun ? 'is-good' : '') }, [
				E('div', { 'class': 'ri-kpi-head' }, [
					E('span', { 'class': 'ri-kpi-label' }, _('IGMP Membership Keeper')),
					E('span', { 'class': 'ri-pill ' + (jRun ? 'is-good' : '') }, jRun ? _('Subscribed') : _('Idle'))
				]),
				E('div', { 'class': 'ri-kpi-value' }, jRun ? '0.0% CPU' : _('Stopped')),
				E('div', { 'class': 'ri-kpi-sub' }, _('Keeps upstream OLT streaming while CLS bypasses ARM'))
			]));

			dom.content(topHost, banners.concat([ E('div', { 'class': 'ri-kpi-grid' }, cards) ]));
		}

		function renderCfg() {
			var pe = state.pe || {};
			var saveBtn = E('button', {
				'type': 'button',
				'class': 'ri-btn ri-btn-primary',
				'disabled': (busy || pe.wfo_managed) ? 'disabled' : null,
				'click': function() {
					busy = true;
					renderCfg();
					iptv.callSaveM2uConfig(cfgForm).then(function(res) {
						busy = false;
						if (res && res.ok) {
							ui.addNotification(null, E('p', _('PE 0-CPU M2U engine settings saved and applied.')), 'info');
							return iptv.callStatus().then(function(st) {
								state = st;
								Object.assign(cfgForm, (st.config && st.config.hw_m2u) || {});
								renderTop();
								renderCfg();
								renderTables();
							});
						} else {
							ui.addNotification(null, E('p', (res && res.error) || _('Failed to save M2U settings.')), 'danger');
							renderCfg();
						}
					}, function(err) {
						busy = false;
						ui.addNotification(null, E('p', String(err && err.message || err)), 'danger');
						renderCfg();
					});
				}
			}, busy ? _('Applying...') : _('Apply Engine Settings'));

			dom.content(cfgHost, [
				E('div', { 'class': 'ri-card' }, [
					E('div', { 'class': 'ri-card-head' }, [
						E('div', {}, [
							E('h3', { 'class': 'ri-card-title' }, _('Taroko PE 0-CPU Hardware M2U Engine')),
							E('p', { 'class': 'ri-card-desc' }, _('1-to-N multicast-to-unicast packet rewrite on 800 MHz Taroko MIPS-I PE with RFC 1624 checksum update and optional 12-byte RTP header strip.'))
						])
					]),
					E('div', { 'class': 'ri-check-row' }, [
						E('label', { 'class': 'ri-check-label' }, [
							E('input', {
								'type': 'checkbox',
								'checked': cfgForm.enabled ? 'checked' : null,
								'disabled': pe.wfo_managed ? 'disabled' : null,
								'change': function(ev) { cfgForm.enabled = ev.target.checked; }
							}),
							E('span', {}, _('Enable PE 0-CPU Hardware M2U Offload'))
						]),
						E('label', { 'class': 'ri-check-label' }, [
							E('input', {
								'type': 'checkbox',
								'checked': cfgForm.auto_cls !== false ? 'checked' : null,
								'change': function(ev) { cfgForm.auto_cls = ev.target.checked; }
							}),
							E('span', {}, _('Auto-Program L3FE CLS TCAM (WAN Slots 80-95)'))
						]),
						E('label', { 'class': 'ri-check-label' }, [
							E('input', {
								'type': 'checkbox',
								'checked': cfgForm.auto_joiner !== false ? 'checked' : null,
								'change': function(ev) { cfgForm.auto_joiner = ev.target.checked; }
							}),
							E('span', {}, _('Auto IGMP Uplink Joiner'))
						])
					]),
					E('div', { 'class': 'ri-form-grid' }, [
						E('div', { 'class': 'ri-field' }, [
							E('label', {}, _('Target Packet Engine Core')),
							E('select', {
								'change': function(ev) { cfgForm.pe_core = Number(ev.target.value); }
							}, [
								E('option', { 'value': '1', 'selected': Number(cfgForm.pe_core) !== 0 ? 'selected' : null }, _('PE1 (Recommended — leaves PE0 free for FQ-CoDel)')),
								E('option', { 'value': '0', 'selected': Number(cfgForm.pe_core) === 0 ? 'selected' : null }, _('PE0 (LDPID 0x14)'))
							])
						]),
						E('div', { 'class': 'ri-field' }, [
							E('label', {}, _('IGMP Joiner Refresh Interval (sec)')),
							E('input', {
								'type': 'number', 'min': '0', 'max': '3600',
								'value': String(cfgForm.rejoin_interval != null ? cfgForm.rejoin_interval : 60),
								'input': function(ev) { cfgForm.rejoin_interval = Number(ev.target.value) || 0; }
							}),
							E('span', { 'class': 'ri-help' }, _('Periodic IGMP membership refresh (0 = kernel query-driven only).'))
						])
					]),
					E('div', { 'class': 'ri-footer' }, [
						E('span', { 'class': 'ri-help' }, _('Preserves existing PE features (FQ-CoDel, SRv6, Direct-RX) on the selected core.')),
						E('div', { 'class': 'ri-actions' }, [ saveBtn ])
					])
				])
			]);
		}

		function renderAddForm() {
			var channels = (state.config && state.config.channels) || [];

			var nbOpts = [ E('option', { 'value': '' }, _('-- Pick Active LAN Device (Auto-fills IP, MAC & LDPID) --')) ];
			neighbors.forEach(function(n, idx) {
				var lbl = (n.hostname ? (n.hostname + ' · ') : '') + n.ip + ' · ' + n.mac + ' (' + (n.port || 'br-lan') + ' -> ' + iptv.ldpidLabel(n.ldpid, portMap) + ')';
				nbOpts.push(E('option', { 'value': String(idx) }, lbl));
			});

			var chOpts = [ E('option', { 'value': '' }, _('-- Or Pick Saved Channel --')) ];
			channels.forEach(function(c, idx) {
				chOpts.push(E('option', { 'value': String(idx) }, c.name + ' (' + c.group_ip + ':' + c.group_port + ')'));
			});

			dom.content(addHost, [
				E('div', { 'class': 'ri-card' }, [
					E('div', { 'class': 'ri-card-head' }, [
						E('div', {}, [
							E('h3', { 'class': 'ri-card-title' }, _('Add Hardware M2U Fan-Out Rule (Max 16)')),
							E('p', { 'class': 'ri-card-desc' }, _('Multiple rules sharing the same Multicast Group IP:Port automatically fan out 1-to-N in PE hardware using a single CLS TCAM slot.'))
						]),
						E('button', {
							'type': 'button',
							'class': 'ri-btn ri-btn-sm ri-btn-ghost',
							'click': function() {
								iptv.callGetNeighbors().then(function(nb) {
									neighbors = (nb && nb.neighbors) || [];
									if (nb && nb.lan_mac && !newRule.src_mac)
										newRule.src_mac = nb.lan_mac;
									renderAddForm();
									ui.addNotification(null, E('p', _('Refreshed LAN ARP & bridge FDB table.')), 'info');
								});
							}
						}, _('Refresh LAN Devices'))
					]),
					E('div', { 'class': 'ri-form-grid' }, [
						E('div', { 'class': 'ri-field' }, [
							E('label', {}, _('Quick-Fill LAN Receiver')),
							E('select', {
								'change': function(ev) {
									var v = ev.target.value;
									if (v === '') return;
									var nb = neighbors[Number(v)];
									if (!nb) return;
									newRule.dst_ip = nb.ip;
									newRule.dst_mac = nb.mac;
									newRule.out_ldpid = nb.ldpid;
									if (!newRule.name && nb.hostname)
										newRule.name = nb.hostname;
									if (!newRule.src_mac && lanMac)
										newRule.src_mac = lanMac;
									renderAddForm();
								}
							}, nbOpts)
						]),
						E('div', { 'class': 'ri-field' }, [
							E('label', {}, _('Quick-Fill Channel')),
							E('select', {
								'change': function(ev) {
									var v = ev.target.value;
									if (v === '') return;
									var c = channels[Number(v)];
									if (!c) return;
									newRule.group_ip = c.group_ip;
									newRule.group_port = String(c.group_port);
									newRule.dst_port = String(c.group_port);
									newRule.strip_rtp = (c.proto !== 'udp');
									if (!newRule.name)
										newRule.name = c.name;
									renderAddForm();
								}
							}, chOpts)
						]),
						E('div', { 'class': 'ri-field' }, [
							E('label', {}, _('Rule Label')),
							E('input', {
								'type': 'text',
								'value': newRule.name,
								'placeholder': _('e.g. LivingRoom-4K'),
								'input': function(ev) { newRule.name = ev.target.value; }
							})
						])
					]),
					E('div', { 'class': 'ri-form-grid' }, [
						E('div', { 'class': 'ri-field' }, [
							E('label', {}, _('Source Multicast IP (224.0.0.0/4)')),
							E('input', {
								'type': 'text',
								'value': newRule.group_ip,
								'placeholder': '239.45.3.209',
								'input': function(ev) { newRule.group_ip = ev.target.value; }
							})
						]),
						E('div', { 'class': 'ri-field' }, [
							E('label', {}, _('Source Multicast UDP Port')),
							E('input', {
								'type': 'number', 'min': '1', 'max': '65535',
								'value': String(newRule.group_port || ''),
								'placeholder': '5140',
								'input': function(ev) { newRule.group_port = ev.target.value; }
							})
						]),
						E('div', { 'class': 'ri-field' }, [
							E('label', {}, _('Target LAN Unicast IP')),
							E('input', {
								'type': 'text',
								'value': newRule.dst_ip,
								'placeholder': '192.168.1.50',
								'input': function(ev) { newRule.dst_ip = ev.target.value; }
							})
						]),
						E('div', { 'class': 'ri-field' }, [
							E('label', {}, _('Target Unicast UDP Port')),
							E('input', {
								'type': 'number', 'min': '1', 'max': '65535',
								'value': String(newRule.dst_port || ''),
								'placeholder': '5140',
								'input': function(ev) { newRule.dst_port = ev.target.value; }
							})
						]),
						E('div', { 'class': 'ri-field' }, [
							E('label', {}, _('Target Client MAC')),
							E('input', {
								'type': 'text',
								'value': newRule.dst_mac,
								'placeholder': 'aa:bb:cc:dd:ee:ff',
								'input': function(ev) { newRule.dst_mac = ev.target.value; }
							})
						]),
						E('div', { 'class': 'ri-field' }, [
							E('label', {}, _('Egress Hardware Port (LDPID)')),
							E('select', {
								'change': function(ev) { newRule.out_ldpid = Number(ev.target.value); }
							}, (function() {
								var opts = [
									E('option', { 'value': '25', 'selected': Number(newRule.out_ldpid) === 25 ? 'selected' : null }, _('Auto L3FE Re-inject (LDPID 25 / 0x19)'))
								];
								var pKeys = Object.keys(portMap).sort();
								if (pKeys.length) {
									pKeys.forEach(function(pk) {
										var lid = Number(portMap[pk]);
										opts.push(E('option', {
											'value': String(lid),
											'selected': Number(newRule.out_ldpid) === lid ? 'selected' : null
										}, pk.toUpperCase() + ' Direct Wire (LDPID ' + lid + ')'));
									});
								} else {
									[0, 1, 2, 3, 6].forEach(function(lid) {
										opts.push(E('option', {
											'value': String(lid),
											'selected': Number(newRule.out_ldpid) === lid ? 'selected' : null
										}, (lid === 6 ? '2.5G LAN' : ('LAN' + (lid + 1))) + ' Direct Wire (LDPID ' + lid + ')'));
									});
								}
								return opts;
							})()),
							E('span', { 'class': 'ri-help' }, _('Direct LAN port bypasses L2FE completely (reads real hardware LDPID from board DT, e.g. PT1500 2.5G LAN1 = LDPID 6).'))
						])
					]),
					E('div', { 'class': 'ri-check-row' }, [
						E('label', { 'class': 'ri-check-label' }, [
							E('input', {
								'type': 'checkbox',
								'checked': newRule.strip_rtp ? 'checked' : null,
								'change': function(ev) { newRule.strip_rtp = ev.target.checked; }
							}),
							E('span', {}, _('Strip 12-byte RTP Header in PE (outputs pure MPEG-TS over UDP for VLC/PotPlayer/FFmpeg)'))
						])
					]),
					E('div', { 'class': 'ri-footer' }, [
						E('span', { 'class': 'ri-help' }, _('Player endpoint') + ': ' + (newRule.strip_rtp ? 'VLC udp://@:' : 'VLC rtp://@:') + (newRule.dst_port || '5140') + ' · ' + (newRule.strip_rtp ? 'PotPlayer udp://0.0.0.0:' : 'PotPlayer rtp://0.0.0.0:') + (newRule.dst_port || '5140')),
						E('button', {
							'type': 'button',
							'class': 'ri-btn ri-btn-primary',
							'click': function() {
								var payload = Object.assign({}, newRule, {
									src_mac: newRule.src_mac || lanMac
								});
								iptv.callSaveM2uRule(payload).then(function(res) {
									if (res && res.ok) {
										ui.addNotification(null, E('p', _('Hardware M2U rule saved and programmed to PE.')), 'info');
										newRule.name = '';
										newRule.dst_ip = '';
										newRule.dst_mac = '';
										return iptv.callStatus().then(function(st) {
											state = st;
											renderTop();
											renderAddForm();
											renderTables();
										});
									} else {
										ui.addNotification(null, E('p', (res && res.error) || _('Failed to save M2U rule.')), 'danger');
									}
								}, function(err) {
									ui.addNotification(null, E('p', String(err && err.message || err)), 'danger');
								});
							}
						}, _('Add & Program Rule'))
					])
				])
			]);
		}

		function renderTables() {
			var cfgRules = (state.config && state.config.hw_m2u && state.config.hw_m2u.rules) || [];
			var pe = state.pe || {};
			var targetCore = Number((state.config && state.config.hw_m2u && state.config.hw_m2u.pe_core) != null ? state.config.hw_m2u.pe_core : 1);
			var hwRules = (pe.cores && pe.cores[targetCore] && pe.cores[targetCore].m2u_rules) || [];

			function findHwStats(r) {
				for (var i = 0; i < hwRules.length; i++) {
					var h = hwRules[i];
					if (h.group_ip === r.group_ip && Number(h.group_port) === Number(r.group_port) &&
					    h.dst_ip === r.dst_ip && Number(h.dst_port) === Number(r.dst_port))
						return h;
				}
				return null;
			}

			var ruleRows = cfgRules.length ? cfgRules.map(function(r) {
				var hs = findHwStats(r);
				return E('tr', {}, [
					E('td', {}, [
						E('strong', {}, r.name || (r.group_ip + ' -> ' + r.dst_ip)),
						E('div', { 'class': 'ri-help' }, r.strip_rtp ? _('RTP Strip ON (MPEG-TS)') : _('Raw RTP/UDP'))
					]),
					E('td', { 'class': 'ri-mono' }, r.group_ip + ':' + r.group_port),
					E('td', { 'class': 'ri-mono' }, [
						E('div', {}, r.dst_ip + ':' + r.dst_port),
						E('div', { 'class': 'ri-help' }, r.dst_mac + ' · ' + iptv.ldpidLabel(r.out_ldpid, portMap))
					]),
					E('td', {}, hs
						? E('span', { 'class': 'ri-pill is-good' }, 'PE' + targetCore + ' #' + hs.idx)
						: E('span', { 'class': 'ri-pill' }, r.enabled ? _('Pending') : _('Disabled'))),
					E('td', { 'class': 'ri-mono' }, hs ? (iptv.fmtCount(hs.packets) + ' / ' + iptv.fmtBytes(hs.bytes)) : '--'),
					E('td', {}, E('div', { 'class': 'ri-actions' }, [
						E('button', {
							'type': 'button',
							'class': 'ri-btn ri-btn-sm ri-btn-danger',
							'click': function() {
								iptv.callDeleteM2uRule(r.id).then(function() {
									return iptv.callStatus().then(function(st) {
										state = st;
										renderTop();
										renderTables();
									});
								});
							}
						}, _('Delete'))
					]))
				]);
			}) : [ E('tr', {}, [ E('td', { 'colspan': '6', 'class': 'ri-empty' }, _('No PE 0-CPU M2U rules configured yet.')) ]) ];

			var clsRules = (state.hw && state.hw.m2u_cls_rules) || [];
			var clsRows = clsRules.length ? clsRules.map(function(c) {
				return E('tr', {}, [
					E('td', { 'class': 'ri-mono' }, 'wan #' + c.slot + ' (hw ' + c.hw_row + ')'),
					E('td', { 'class': 'ri-mono' }, (c.dst || '-') + (c.dport ? (':' + c.dport) : '')),
					E('td', { 'class': 'ri-mono' }, c.vid ? ('VLAN ' + c.vid) : _('Any')),
					E('td', { 'class': 'ri-mono' }, 'redirect -> ldpid=' + (c.ldpid || '-'))
				]);
			}) : [ E('tr', {}, [ E('td', { 'colspan': '4', 'class': 'ri-empty' }, _('No L3FE CLS TCAM M2U redirect slots active in WAN 80-95.')) ]) ];

			dom.content(tblHost, [
				E('div', { 'class': 'ri-card' }, [
					E('div', { 'class': 'ri-card-head' }, [
						E('div', {}, [
							E('h3', { 'class': 'ri-card-title' }, _('Active PE 0-CPU Hardware M2U Rules')),
							E('p', { 'class': 'ri-card-desc' }, _('Per-rule live hardware counters read directly from Taroko PE coherent shared memory.'))
						])
					]),
					E('div', { 'class': 'ri-table-wrap', 'style': 'margin-bottom:16px' }, [
						E('table', { 'class': 'ri-table' }, [
							E('thead', {}, [
								E('tr', {}, [
									E('th', {}, _('Rule')),
									E('th', {}, _('Multicast Source')),
									E('th', {}, _('Unicast Target')),
									E('th', {}, _('HW Slot')),
									E('th', {}, _('PE Packets / Bytes')),
									E('th', {}, _('Actions'))
								])
							]),
							E('tbody', {}, ruleRows)
						])
					]),
					E('h3', { 'class': 'ri-card-title', 'style': 'margin-bottom:10px' }, _('L3FE CLS TCAM Hardware Redirect Slots (WAN 80-95)')),
					E('div', { 'class': 'ri-table-wrap' }, [
						E('table', { 'class': 'ri-table' }, [
							E('thead', {}, [
								E('tr', {}, [
									E('th', {}, _('CLS Slot')),
									E('th', {}, _('Match Dst / Port')),
									E('th', {}, _('VLAN')),
									E('th', {}, _('HW Action'))
								])
							]),
							E('tbody', {}, clsRows)
						])
					])
				])
			]);
		}

		renderTop();
		renderCfg();
		renderAddForm();
		renderTables();

		poll.add(function() {
			return iptv.callStatus().then(function(st) {
				if (st && st.config) {
					state = st;
					renderTop();
					renderTables();
				}
			}).catch(function() {});
		}, 4);

		return E('div', { 'class': 'rtliptv' }, [
			E('div', { 'class': 'ri-header' }, [
				E('div', {}, [
					E('div', { 'class': 'ri-eyebrow' }, 'RTL9617C · IPTV v2 · Scheme B'),
					E('h2', {}, _('Taroko PE 0% CPU Hardware M2U')),
					E('p', { 'class': 'ri-subtitle' }, _('True 0% ARM CPU multicast-to-unicast offload: L3FE CLS TCAM -> L3QM Direct-RX -> 800 MHz Taroko PE0/PE1 1-to-N rewrite -> DMA LSO wire TX.'))
				])
			]),
			topHost,
			cfgHost,
			addHost,
			tblHost
		]);
	}
});
