import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

import '../config/app_config.dart';

/// One live price pushed by the FYERS data socket.
class LiveTick {
  const LiveTick({
    required this.symbol,
    required this.lastPrice,
    this.change,
    this.changePercent,
    required this.receivedAt,
  });

  /// FYERS symbol, for example `NSE:NIFTY50-INDEX`.
  final String symbol;
  final double lastPrice;
  final double? change;
  final double? changePercent;
  final DateTime receivedAt;

  bool get isIndex => symbol.endsWith('-INDEX');
}

/// Streaming client for the FYERS Data Socket (HSM protocol, v1-5).
///
/// The socket is an undocumented binary protocol: the official SDKs are the only
/// public reference, so the framing here mirrors the FYERS Go SDK
/// (`websocket/data_ws.go`) byte for byte. Everything is read-only market data;
/// no order socket is used anywhere in this app.
///
/// Flow: decode the access token's `hsm_key` claim, convert FYERS symbols to
/// internal HSM topics through FYERS' symbol-token API, open the socket, send
/// auth + full-mode frames, subscribe, then decode binary data frames into
/// [LiveTick]s. On any failure the caller falls back to REST quotes.
class FyersDataSocket {
  FyersDataSocket({
    required Future<String?> Function() tokenProvider,
    required void Function(LiveTick tick) onTick,
    void Function(String message)? onLog,
    http.Client? client,
  })  : _tokenProvider = tokenProvider,
        _onTick = onTick,
        _onLog = onLog,
        _client = client ?? http.Client();

  final Future<String?> Function() _tokenProvider;
  final void Function(LiveTick tick) _onTick;
  final void Function(String message)? _onLog;
  final http.Client _client;

  static const String _socketUrl = 'wss://socket.fyers.in/hsm/v1-5/prod';
  static const String _symbolTokenUrl =
      'https://api-t1.fyers.in/data/symbol-token';
  static const String _indexMappingUrl =
      'https://public.fyers.in/sym_details/index_hsm_mapping.json';
  static const String _source = 'SwingScanner-1.0.0';

  /// Channel the SDKs use for market data.
  static const int _channel = 11;

  /// `index_val` field order from the SDK's map.json.
  static const List<String> _indexFields = <String>[
    'ltp',
    'prev_close_price',
    'exch_feed_time',
    'high_price',
    'low_price',
    'open_price',
    'type',
    'symbol',
  ];

  /// `data_val` field order, kept so equity symbols can be streamed later.
  static const List<String> _dataFields = <String>[
    'ltp',
    'vol_traded_today',
    'last_traded_time',
    'exch_feed_time',
    'bid_size',
    'ask_size',
    'bid_price',
    'ask_price',
    'last_traded_qty',
    'tot_buy_qty',
    'tot_sell_qty',
    'avg_trade_price',
    'OI',
    'low_price',
    'high_price',
    'Yhigh',
    'Ylow',
    'lower_ckt',
    'upper_ckt',
    'open_price',
    'prev_close_price',
    'type',
    'symbol',
  ];

  /// FYERS fytoken exchange-segment codes (`exch_seg_dict`).
  static const Map<String, String> _exchangeSegments = <String, String>{
    '1010': 'nse_cm',
    '1011': 'nse_fo',
    '1120': 'mcx_fo',
    '1210': 'bse_cm',
    '1012': 'cde_fo',
    '1211': 'bse_fo',
    '1212': 'bcs_fo',
    '1020': 'nse_com',
  };

  WebSocketChannel? _channelRef;
  StreamSubscription<dynamic>? _subscription;
  Timer? _pingTimer;
  Timer? _reconnectTimer;

  String _accessToken = '';
  bool _stopped = false;
  bool _connected = false;
  int _reconnectAttempts = 0;

  /// HSM topic -> FYERS symbol (for example `if|nse_cm|Nifty 50` -> `NSE:NIFTY50-INDEX`).
  final Map<String, String> _symbolDict = <String, String>{};

  /// Topic id -> HSM topic, learned from snapshot frames.
  final Map<int, String> _topicNames = <int, String>{};

  /// HSM topic -> latest raw field values.
  final Map<String, Map<String, dynamic>> _responses =
      <String, Map<String, dynamic>>{};

  /// The server asks for an acknowledgement every N data frames.
  int _ackCount = 0;
  int _updateCount = 0;

  bool get isConnected => _connected;

  void _log(String message) => _onLog?.call(message);

  /// Opens the socket and subscribes to [symbols].
  ///
  /// Returns true when the connection and subscription were established;
  /// false means the caller should keep using REST quotes.
  Future<bool> connect({required List<String> symbols}) async {
    _stopped = false;
    _reconnectAttempts = 0;
    if (_connected && _channelRef != null) return true;

    try {
      final String? stored = await _tokenProvider();
      if (stored == null || stored.isEmpty) {
        _log('no FYERS token available');
        return false;
      }
      _accessToken =
          stored.contains(':') ? stored : '${AppConfig.fyersClientId}:$stored';

      final List<String> parts = _accessToken.split(':');
      if (parts.length != 2) {
        _log('token must be APPID:TOKEN');
        return false;
      }
      final String jwt = parts[1];
      final Map<String, dynamic>? claims = _jwtClaims(jwt);
      if (claims == null || !claims.containsKey('hsm_key')) {
        _log('token has no hsm_key claim; socket unavailable');
        return false;
      }
      final int? expires = (claims['exp'] as num?)?.toInt();
      if (expires != null &&
          DateTime.fromMillisecondsSinceEpoch(expires * 1000)
              .isBefore(DateTime.now())) {
        _log('token expired');
        return false;
      }

      final Map<String, String> hsm = await _resolveSymbols(jwt, symbols);
      if (hsm.isEmpty) {
        _log('symbols could not be converted for the socket');
        return false;
      }
      _symbolDict
        ..clear()
        ..addAll(hsm);

      return await _open();
    } catch (error) {
      _log('connect failed: $error');
      _teardown();
      return false;
    }
  }

  Future<bool> _open() async {
    final WebSocketChannel socket =
        WebSocketChannel.connect(Uri.parse(_socketUrl));
    await socket.ready.timeout(const Duration(seconds: 20));
    _channelRef = socket;
    _connected = true;
    _topicNames.clear();
    _responses.clear();

    _subscription = socket.stream.listen(
      _handleFrame,
      onError: (Object error) => _onSocketLost('$error'),
      onDone: () => _onSocketLost('closed'),
      cancelOnError: false,
    );

    _send(_authFrame());
    _send(_modeFrame());
    _send(_subscribeFrame());

    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 30), (Timer _) {
      _sendText('ping');
    });
    _log('connected and subscribed to ${_symbolDict.length} symbols');
    return true;
  }

  void _onSocketLost(String reason) {
    if (!_connected && _channelRef == null) return;
    _connected = false;
    _teardown();
    _log('socket lost ($reason)');
    if (_stopped) return;
    if (_reconnectAttempts >= 5) {
      _log('giving up on the socket; REST quotes stay in charge');
      return;
    }
    _reconnectAttempts++;
    final Duration delay = Duration(seconds: 5 * _reconnectAttempts);
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, () {
      if (_stopped) return;
      unawaited(connect(symbols: _symbolDict.values.toList()));
    });
  }

  Future<void> dispose() async {
    _stopped = true;
    _teardown();
  }

  void _teardown() {
    _pingTimer?.cancel();
    _pingTimer = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _subscription?.cancel();
    _subscription = null;
    try {
      _channelRef?.sink.close();
    } catch (_) {
      // Already closed.
    }
    _channelRef = null;
    _connected = false;
  }

  // ---------------------------------------------------------------- frames in

  void _handleFrame(dynamic raw) {
    if (raw is String) return; // "ping" replies and other text frames
    if (raw is! List<int>) return;
    final Uint8List data =
        raw is Uint8List ? raw : Uint8List.fromList(<int>[...raw]);
    if (data.length < 3) return;

    final int frameType = data[2];
    if (frameType == 1) {
      _handleAuth(data);
    } else if (frameType == 4) {
      _log('subscribe acknowledged');
    } else if (frameType == 6) {
      _handleDataFeed(data);
    } else if (frameType == 12) {
      _log('full mode acknowledged');
    } else if (frameType == 51) {
      _handleCustomMessage(data);
    }
  }

  void _handleAuth(Uint8List data) {
    if (data.length < 7) return;
    int offset = 5;
    final int length = _u16(data, offset);
    offset += 2;
    if (offset + length > data.length) return;
    final String status =
        String.fromCharCodes(data.sublist(offset, offset + length));
    offset += length;
    if (status == 'K') {
      _log('authenticated');
    } else {
      _log('authentication rejected');
      _onSocketLost('auth rejected');
      return;
    }
    // Every _ackCount data frames the server expects an acknowledgement.
    if (offset + 7 <= data.length) {
      offset += 3;
      _ackCount = _u32(data, offset);
    }
  }

  void _handleCustomMessage(Uint8List data) {
    if (data.length < 4) return;
    int offset = 4;
    final int end = math.min(2 + _u16(data, 0), data.length);
    String? message;
    for (int i = 0; i < data[3] && offset + 3 <= end; i++) {
      final int fieldId = data[offset];
      final int length = _u16(data, offset + 1);
      offset += 3;
      if (offset + length > end) break;
      if (fieldId == 2) {
        message = String.fromCharCodes(data.sublist(offset, offset + length));
      }
      offset += length;
    }
    if (message != null && message.isNotEmpty) _log('socket message: $message');
  }

  void _handleDataFeed(Uint8List data) {
    if (data.length < 9) return;
    if (_ackCount > 0) {
      _updateCount++;
      final int messageNumber = _u32(data, 3);
      if (_updateCount >= _ackCount) {
        _send(_ackFrame(messageNumber));
        _updateCount = 0;
      }
    }

    final int scripCount = _u16(data, 7);
    int offset = 9;
    for (int i = 0; i < scripCount; i++) {
      if (offset >= data.length) break;
      final int recordType = data[offset++];
      if (recordType == 83) {
        offset = _readSnapshot(data, offset);
      } else if (recordType == 85) {
        offset = _readFull(data, offset);
      } else if (recordType == 76) {
        offset = _readLite(data, offset);
      } else {
        break;
      }
    }
  }

  /// 'S' record: carries the field layout, multiplier, precision and the topic
  /// name, so later 'U' records can be decoded by topic id.
  int _readSnapshot(Uint8List data, int offset) {
    if (offset + 3 > data.length) return data.length;
    final int topicId = _u16(data, offset);
    offset += 2;
    final int nameLength = data[offset++];
    if (offset + nameLength > data.length) return data.length;
    final String topic =
        String.fromCharCodes(data.sublist(offset, offset + nameLength));
    offset += nameLength;

    final bool isIndex = topic.startsWith('if');
    final bool isScrip = topic.startsWith('sf');
    if (!isIndex && !isScrip) return data.length; // depth is not subscribed

    final List<String> fields = isIndex ? _indexFields : _dataFields;
    _topicNames[topicId] = topic;
    final Map<String, dynamic> response =
        _responses.putIfAbsent(topic, () => <String, dynamic>{});

    if (offset >= data.length) return data.length;
    final int fieldCount = data[offset++];
    for (int i = 0; i < fieldCount; i++) {
      if (offset + 4 > data.length) break;
      final int value = _i32(data, offset);
      offset += 4;
      if (value != -2147483648 && i < fields.length) {
        response[fields[i]] = value;
      }
    }

    offset += 2;
    if (offset + 3 <= data.length) {
      response['multiplier'] = _u16(data, offset);
      offset += 2;
      response['precision'] = data[offset++];
    }
    for (final String key in <String>['exchange', 'exchange_token', 'symbol']) {
      if (offset + 1 > data.length) break;
      final int length = data[offset++];
      if (offset + length > data.length) break;
      response[key] =
          String.fromCharCodes(data.sublist(offset, offset + length));
      offset += length;
    }

    _emit(topic, isIndex: isIndex);
    return offset;
  }

  /// 'U' record: only the fields that changed.
  int _readFull(Uint8List data, int offset) {
    if (offset + 3 > data.length) return data.length;
    final int topicId = _u16(data, offset);
    offset += 2;
    final String? topic = _topicNames[topicId];
    final int fieldCount = data[offset++];
    if (topic == null) return offset + fieldCount * 4;

    final bool isIndex = topic.startsWith('if');
    final List<String> fields = isIndex ? _indexFields : _dataFields;
    final Map<String, dynamic> response = _responses[topic]!;
    bool changed = false;

    for (int i = 0; i < fieldCount; i++) {
      if (offset + 4 > data.length) return data.length;
      final int value = _i32(data, offset);
      offset += 4;
      if (value == -2147483648 || i >= fields.length) continue;
      if (response[fields[i]] != value) {
        response[fields[i]] = value;
        changed = true;
      }
    }
    if (changed) {
      response['multiplier'] ??= 100;
      response['precision'] ??= 2;
      _emit(topic, isIndex: isIndex);
    }
    return offset;
  }

  /// 'L' record: last traded price only (lite mode).
  int _readLite(Uint8List data, int offset) {
    if (offset + 3 > data.length) return data.length;
    final int topicId = _u16(data, offset);
    offset += 2;
    final String? topic = _topicNames[topicId];
    if (offset + 4 > data.length) return data.length;
    final int value = _i32(data, offset);
    offset += 4;
    if (topic == null || value == -2147483648) return offset;

    final bool isIndex = topic.startsWith('if');
    final Map<String, dynamic> response =
        _responses.putIfAbsent(topic, () => <String, dynamic>{});
    response['ltp'] = value;
    response['multiplier'] ??= 100;
    response['precision'] ??= 2;
    _emit(topic, isIndex: isIndex);
    return offset;
  }

  /// Converts raw integers into prices and hands the tick to the app.
  void _emit(String topic, {required bool isIndex}) {
    final Map<String, dynamic>? response = _responses[topic];
    final String? symbol = _symbolDict[topic];
    if (response == null || symbol == null) return;

    final int multiplier = (response['multiplier'] as int?) ?? 100;
    final int precision = (response['precision'] as int?) ?? 2;
    final double divisor = math.pow(10, precision).toDouble() * multiplier;

    double? price(String key) {
      final dynamic raw = response[key];
      if (raw is! num || raw == -2147483648) return null;
      return raw.toDouble() / divisor;
    }

    final double? ltp = price('ltp');
    if (ltp == null || ltp <= 0) return;
    final double? previousClose = price('prev_close_price');
    double? change;
    double? changePercent;
    if (previousClose != null && previousClose > 0) {
      change = ltp - previousClose;
      changePercent = change / previousClose * 100;
    }

    _onTick(LiveTick(
      symbol: symbol,
      lastPrice: ltp,
      change: change,
      changePercent: changePercent,
      receivedAt: DateTime.now(),
    ));
  }

  // --------------------------------------------------------------- frames out

  void _send(List<int> bytes) {
    try {
      _channelRef?.sink.add(bytes);
    } catch (error) {
      _log('send failed: $error');
    }
  }

  void _sendText(String text) {
    try {
      _channelRef?.sink.add(text);
    } catch (_) {
      // Connection already gone; the close handler reconnects.
    }
  }

  /// [len:2][type=1][fields=4] (1) session id, (2) '1', (3) 1, (4) client name.
  List<int> _authFrame() {
    final List<int> token = utf8.encode(_accessToken);
    final List<int> source = utf8.encode(_source);
    final int total = 18 + token.length + source.length;
    final BytesBuilder builder = BytesBuilder();
    builder.add(_u16Bytes(total - 2));
    builder.add(<int>[1, 4, 1]);
    builder.add(_u16Bytes(token.length));
    builder.add(token);
    builder.add(<int>[2, 0, 1, 0x31]);
    builder.add(<int>[3, 0, 1, 1]);
    builder.add(<int>[4]);
    builder.add(_u16Bytes(source.length));
    builder.add(source);
    return builder.toBytes();
  }

  /// Full mode (type 12, channel bitmask, mode 70 = 'F').
  List<int> _modeFrame() {
    final BytesBuilder builder = BytesBuilder();
    builder.add(<int>[0, 0, 12, 2, 1, 0, 8]);
    final ByteData bits = ByteData(8)..setUint64(0, 1 << _channel);
    builder.add(bits.buffer.asUint8List());
    builder.add(<int>[2, 0, 1, 70]);
    final Uint8List bytes = builder.toBytes();
    _setU16(bytes, 0, bytes.length - 2);
    return bytes;
  }

  /// Type 4 with the HSM topic list. The FYERS SDKs declare a length that also
  /// counts the token and client name, so this mirrors that layout exactly.
  List<int> _subscribeFrame() {
    final BytesBuilder symbols = BytesBuilder();
    symbols.add(<int>[0, 0]);
    for (final String topic in _symbolDict.keys) {
      final List<int> bytes = utf8.encode(topic);
      symbols.add(<int>[bytes.length]);
      symbols.add(bytes);
    }
    final Uint8List list = symbols.toBytes();
    _setU16(list, 0, _symbolDict.length);

    final int declared =
        18 + list.length + _accessToken.length + _source.length;
    final BytesBuilder builder = BytesBuilder();
    builder.add(<int>[0, 0, 4, 2, 1]);
    builder.add(_u16Bytes(list.length));
    builder.add(list);
    builder.add(<int>[2, 0, 1, _channel]);
    final Uint8List bytes = builder.toBytes();
    _setU16(bytes, 0, declared);
    return bytes;
  }

  List<int> _ackFrame(int messageNumber) {
    final Uint8List bytes = Uint8List(7);
    _setU16(bytes, 0, 6);
    bytes[2] = 6;
    ByteData.view(bytes.buffer).setUint32(3, messageNumber);
    return bytes;
  }

  // ------------------------------------------------------------- symbol setup

  /// Asks FYERS to convert FYERS symbols into the socket's internal topics.
  Future<Map<String, String>> _resolveSymbols(
    String jwt,
    List<String> symbols,
  ) async {
    final http.Response response = await _client
        .post(
          Uri.parse(_symbolTokenUrl),
          headers: <String, String>{
            'Authorization': jwt,
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode(<String, dynamic>{'symbols': symbols}),
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      _log('symbol-token API returned HTTP ${response.statusCode}');
      return <String, String>{};
    }
    final dynamic body = jsonDecode(response.body);
    if (body is! Map || body['s'] != 'ok') {
      _log('symbol-token API rejected the request');
      return <String, String>{};
    }
    final Map<String, dynamic>? valid =
        (body['validSymbol'] as Map?)?.cast<String, dynamic>();

    final Map<String, String> indexMapping = await _indexMapping();

    final Map<String, String> result = <String, String>{};
    valid?.forEach((String symbol, dynamic token) {
      if (token is! String || token.length < 10) return;
      final String? segment = _exchangeSegments[token.substring(0, 4)];
      if (segment == null) return;

      if (symbol.endsWith('-INDEX')) {
        final String? exchangeToken =
            indexMapping[symbol] ?? _indexTokenFromSymbol(symbol);
        if (exchangeToken == null) return;
        result['if|$segment|$exchangeToken'] = symbol;
      } else {
        result['sf|$segment|${token.substring(10)}'] = symbol;
      }
    });
    return result;
  }

  /// `NSE:NIFTY50-INDEX` -> `NIFTY50` (fallback when the mapping is unreachable).
  String? _indexTokenFromSymbol(String symbol) {
    final List<String> parts = symbol.split(':');
    if (parts.length != 2) return null;
    return parts[1].split('-').first;
  }

  Future<Map<String, String>> _indexMapping() async {
    try {
      final http.Response response =
          await _client.get(Uri.parse(_indexMappingUrl)).timeout(
                const Duration(seconds: 15),
              );
      if (response.statusCode != 200) return <String, String>{};
      final dynamic body = jsonDecode(response.body);
      if (body is! Map) return <String, String>{};
      return body.map((dynamic key, dynamic value) =>
          MapEntry<String, String>('$key', '$value'));
    } catch (_) {
      return <String, String>{};
    }
  }

  // ------------------------------------------------------------------ helpers

  static Map<String, dynamic>? _jwtClaims(String jwt) {
    final List<String> parts = jwt.split('.');
    if (parts.length != 3) return null;
    String payload = parts[1];
    if (payload.length % 4 != 0) {
      payload += '=' * (4 - payload.length % 4);
    }
    try {
      final String decoded = utf8.decode(base64Url.decode(payload));
      final dynamic json = jsonDecode(decoded);
      return json is Map<String, dynamic> ? json : null;
    } catch (_) {
      return null;
    }
  }

  static Uint8List _u16Bytes(int value) {
    final ByteData data = ByteData(2)..setUint16(0, value);
    return data.buffer.asUint8List();
  }

  static int _u16(Uint8List data, int offset) =>
      ByteData.view(data.buffer).getUint16(offset);

  static int _u32(Uint8List data, int offset) =>
      ByteData.view(data.buffer).getUint32(offset);

  static int _i32(Uint8List data, int offset) =>
      ByteData.view(data.buffer).getInt32(offset);

  static void _setU16(Uint8List data, int offset, int value) =>
      ByteData.view(data.buffer).setUint16(offset, value);
}
