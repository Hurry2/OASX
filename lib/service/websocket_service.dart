import 'dart:async';
import 'dart:io';

import 'package:get/get.dart';
import 'package:oasx/api/api_client.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

part 'websocket_client.dart';

class WebSocketService extends GetxService {
  final Map<String, WebSocketClient> _clients = {};
  final Map<String, Future<WebSocketClient>> _connectingClients = {};

  Future<WebSocketClient> connect({
    required String name,
    String? url,
    MessageListener? listener,
    bool force = false,
    bool replaceListeners = false,
  }) async {
    final existing = _clients[name];
    if (!force &&
        existing != null &&
        existing.status.value == WsStatus.connected) {
      if (replaceListeners) {
        existing._listeners.clear();
      }
      return existing._addListener(listener);
    }

    final inFlight = !force ? _connectingClients[name] : null;
    if (inFlight != null) {
      final client = await inFlight;
      if (replaceListeners) {
        client._listeners.clear();
      }
      return client._addListener(listener);
    }

    if (existing != null) {
      _clients.remove(name);
      await existing._close(
        WebSocketStatus.normalClosure,
        'replaced by new connection',
      );
    }

    url ??= _webSocketUrl(name);
    final client = WebSocketClient(name: name, url: url)._addListener(listener);
    _clients[name] = client;
    late final Future<WebSocketClient> connectFuture;
    connectFuture = () async {
      try {
        await client._connect();
        if (_clients[name] != client) {
          unawaited(
            client._close(
              WebSocketStatus.normalClosure,
              'closed during connect',
            ),
          );
        }
        return client;
      } finally {
        if (identical(_connectingClients[name], connectFuture)) {
          _connectingClients.remove(name);
        }
      }
    }();
    _connectingClients[name] = connectFuture;
    return connectFuture;
  }

  /// Builds the WebSocket endpoint for [name] from the configured backend base.
  ///
  /// The base address already carries a scheme (`http`/`https`), so it has to be
  /// rewritten instead of being prefixed with `ws://`.
  String _webSocketUrl(String name) {
    final base = Uri.parse(ApiClient().baseAddress);
    return base
        .replace(
          scheme: base.scheme == 'https' ? 'wss' : 'ws',
          path: '/ws/$name',
        )
        .toString();
  }

  Future<void> send(String name, String message) async {
    final client = _clients[name];
    if (client != null) {
      client.send(message);
    } else {
      printInfo(info: 'ws[$name] want to send, but not connected');
    }
  }

  Future<void> close(
    String name, {
    int code = WebSocketStatus.normalClosure,
    String reason = 'normal close',
    bool reconnect = false,
  }) async {
    _connectingClients.remove(name);
    final client = _clients.remove(name);
    if (client != null) {
      await client._close(code, reason, reconnect: reconnect);
    }
    printInfo(info: 'ws[$name] closed');
  }

  Future<void> closeAll() async {
    // 先取出快照并清空注册表，再逐个关闭。若直接遍历 _clients 边关边等：
    // 关闭期间可能有新的 connect（例如预览面板正按新地址重连）往表里写，
    // 会抛 ConcurrentModificationError 把调用方（切换后端地址前的状态重置）
    // 整条流程带断；而末尾再 clear 又会把那些新建的连接一起抹掉，连接还开着
    // 却再也关不掉。
    _connectingClients.clear();
    final clients = _clients.values.toList();
    _clients.clear();
    for (final client in clients) {
      await client._close(WebSocketStatus.normalClosure, 'global close');
    }
    printInfo(info: 'ws all closed');
  }

  void removeAllListeners(String name) {
    final client = _clients[name];
    if (client != null) {
      client._listeners.clear();
    }
    printInfo(info: 'ws[$name] listeners removed');
  }
}
