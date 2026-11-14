/// 模块：app / pages / remote
/// 职责：远程访问设置页。
///   - PC 端：开关服务、查看令牌与本机地址、改端口。
///   - 手机端：填写服务器地址/端口/令牌、测试连接。
/// 依赖：RemoteConfig、RemoteServer、RemoteClient、AppDatabase。
/// 约束：
///   1. 地址不写死，用户可填校园网、局域网或穿透后的域名。
///   2. 手机端切换远程/本地需要重启 App 生效（factory 在启动时确定）。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/database/app_database.dart';
import '../../core/database/database_factory_setup.dart';
import '../../core/remote/remote_client.dart';
import '../../core/remote/remote_config.dart';
import '../../core/remote/remote_server.dart';

/// 远程访问设置页。
class RemotePage extends StatefulWidget {
  const RemotePage({super.key});

  @override
  State<RemotePage> createState() => _RemotePageState();
}

class _RemotePageState extends State<RemotePage> {
  RemoteConfig _cfg = RemoteConfig.initial;

  final TextEditingController _hostCtrl = TextEditingController();
  final TextEditingController _portCtrl = TextEditingController();
  final TextEditingController _tokenCtrl = TextEditingController();

  bool _loading = true;
  bool _busy = false;
  String? _message;
  List<String> _addresses = const [];

  /// 当前是否桌面端（决定页面形态）。
  bool get _isDesktop =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _hostCtrl.dispose();
    _portCtrl.dispose();
    _tokenCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final cfg = await RemoteConfig.load();
    if (!mounted) return;
    setState(() {
      _cfg = cfg;
      _hostCtrl.text = cfg.host;
      _portCtrl.text = cfg.port.toString();
      _tokenCtrl.text = cfg.token;
      _loading = false;
    });
    if (_isDesktop) await _refreshAddresses();
  }

  /// 枚举本机 IPv4 地址，拼成 host:port，方便照着填到手机里。
  Future<void> _refreshAddresses() async {
    try {
      final list = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      if (!mounted) return;
      setState(() {
        _addresses = [
          for (final iface in list)
            for (final addr in iface.addresses) '${addr.address}:${_cfg.port}',
        ];
      });
    } catch (_) {
      // 枚举失败不影响页面使用。
    }
  }

  Future<void> _copy(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已复制$label')),
    );
  }

  int? _parsePort(String raw) {
    final v = int.tryParse(raw.trim());
    if (v == null || v <= 0 || v > 65535) return null;
    return v;
  }

  /// 保存 PC 端服务设置（开关 / 端口）。
  Future<void> _saveServer({bool? enabled}) async {
    final port = _parsePort(_portCtrl.text);
    if (port == null) {
      setState(() => _message = '端口必须是 1-65535 的整数');
      return;
    }

    final next = _cfg.copyWith(
      serverEnabled: enabled ?? _cfg.serverEnabled,
      port: port,
    );

    setState(() => _busy = true);
    try {
      await next.save();
      _cfg = next;

      final db = AppDatabase.current;
      if (next.serverEnabled && db != null) {
        await RemoteServer.instance.start(
          db: db.raw,
          port: next.port,
          token: next.token,
        );
      } else {
        await RemoteServer.instance.stop();
      }
      if (!mounted) return;
      setState(() {
        _message = next.serverEnabled
            ? '服务已启动，端口 ${next.port}'
            : '服务已停止';
      });
      await _refreshAddresses();
    } catch (e) {
      if (!mounted) return;
      setState(() => _message = '启动失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 保存手机端连接设置。
  Future<void> _saveClient({bool? enabled}) async {
    final port = _parsePort(_portCtrl.text);
    if (port == null) {
      setState(() => _message = '端口必须是 1-65535 的整数');
      return;
    }
    final host = _hostCtrl.text.trim();
    final token = _tokenCtrl.text.trim();
    if (host.isEmpty) {
      setState(() => _message = '请填写服务器地址');
      return;
    }
    if (token.isEmpty) {
      setState(() => _message = '请填写令牌（在 PC 端本页可看到）');
      return;
    }

    final next = _cfg.copyWith(
      enabled: enabled ?? _cfg.enabled,
      host: host,
      port: port,
      token: token,
    );
    await next.save();
    if (!mounted) return;
    setState(() {
      _cfg = next;
      _message = '已保存。切换模式需要重启 App 才会生效。';
    });
  }

  /// 测试连接（不落盘）。
  Future<void> _test() async {
    final port = _parsePort(_portCtrl.text);
    if (port == null) {
      setState(() => _message = '端口必须是 1-65535 的整数');
      return;
    }
    final host = _hostCtrl.text.trim();
    if (host.isEmpty) {
      setState(() => _message = '请填写服务器地址');
      return;
    }

    setState(() {
      _busy = true;
      _message = '正在连接 $host:$port ...';
    });
    final client = RemoteClient(
      baseUrl: 'http://$host:$port',
      token: _tokenCtrl.text.trim(),
    );
    try {
      final res = await client.ping();
      if (!mounted) return;
      setState(() {
        _message = '连接成功（服务端协议 v${res['protocol'] ?? '?'}）';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _message = '连接失败：$e');
    } finally {
      client.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('远程访问')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_isDesktop) ..._desktopChildren() else ..._mobileChildren(),
              ],
            ),
    );
  }

  // ============ PC 端 ============

  List<Widget> _desktopChildren() {
    return [
      Card(
        child: Column(
          children: [
            SwitchListTile(
              secondary: const Icon(Icons.dns_outlined),
              title: const Text('启用远程服务'),
              subtitle: const Text('开启后手机可通过网络访问本机数据'),
              value: _cfg.serverEnabled,
              onChanged: _busy ? null : (v) => _saveServer(enabled: v),
            ),
            const Divider(height: 1),
            ListTile(
              leading: Icon(
                RemoteServer.instance.isRunning
                    ? Icons.check_circle
                    : Icons.pause_circle_outline,
                color: RemoteServer.instance.isRunning
                    ? Colors.green
                    : Colors.grey,
              ),
              title: Text(
                RemoteServer.instance.isRunning ? '服务运行中' : '服务未启动',
              ),
              subtitle: Text('端口 ${_cfg.port}'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.vpn_key_outlined, size: 20),
                  const SizedBox(width: 8),
                  const Text('访问令牌', style: TextStyle(fontWeight: FontWeight.bold)),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => _copy(_cfg.token, '令牌'),
                    icon: const Icon(Icons.copy, size: 16),
                    label: const Text('复制'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              SelectableText(
                _cfg.token,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
              ),
              const SizedBox(height: 8),
              Text(
                '手机端需要填写同一个令牌。令牌泄露等于数据泄露，不要发到群里。',
                style: TextStyle(fontSize: 12, color: Colors.orange.shade700),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('本机地址', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (_addresses.isEmpty)
                const Text('未检测到可用网卡地址')
              else
                ..._addresses.map(
                  (a) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.lan_outlined, size: 18),
                    title: SelectableText(a,
                        style: const TextStyle(fontFamily: 'monospace')),
                    trailing: IconButton(
                      icon: const Icon(Icons.copy, size: 16),
                      onPressed: () => _copy(a, '地址'),
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              Text(
                '手机与电脑不在同一网络时，请填穿透后的地址（如 Tailscale 的 100.x 地址或域名）。',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _portCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: '端口',
                    helperText: '默认 8787，改完点右侧保存',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: _busy ? null : () => _saveServer(),
                child: const Text('保存'),
              ),
            ],
          ),
        ),
      ),
      if (_message != null) _messageLine(),
    ];
  }

  // ============ 手机端 ============

  List<Widget> _mobileChildren() {
    final active = RemoteRuntime.active;
    return [
      Card(
        child: ListTile(
          leading: Icon(
            active ? Icons.cloud_done : Icons.smartphone,
            color: active ? Colors.green : Colors.grey,
          ),
          title: Text(active ? '当前：远程模式' : '当前：本地模式'),
          subtitle: Text(
            active
                ? '正在读写电脑上的数据'
                : (RemoteRuntime.lastError == null
                    ? '数据存在本机'
                    : '上次连接失败：${RemoteRuntime.lastError}'),
          ),
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: Column(
          children: [
            SwitchListTile(
              secondary: const Icon(Icons.cloud_outlined),
              title: const Text('使用电脑上的数据'),
              subtitle: const Text('开启后需要重启 App 生效'),
              value: _cfg.enabled,
              onChanged: (v) => _saveClient(enabled: v),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              TextField(
                controller: _hostCtrl,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: '服务器地址',
                  hintText: '192.168.1.10 或 tailscale 地址',
                  helperText: '不要带 http:// 和端口',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _portCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: '端口',
                  hintText: '8787',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _tokenCtrl,
                decoration: const InputDecoration(
                  labelText: '访问令牌',
                  helperText: '在电脑端「设置 → 远程访问」里复制',
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _test,
                      icon: const Icon(Icons.wifi_tethering, size: 18),
                      label: const Text('测试连接'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _busy ? null : () => _saveClient(),
                      child: const Text('保存'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      if (_message != null) _messageLine(),
    ];
  }

  Widget _messageLine() {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        _message!,
        style: TextStyle(
          fontSize: 13,
          color: _message!.contains('失败') || _message!.contains('必须')
              ? Colors.red
              : Colors.green.shade700,
        ),
      ),
    );
  }
}
