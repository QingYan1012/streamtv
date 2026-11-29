/// DLNA 投屏：SSDP 发现 + 设备描述解析 + AVTransport SOAP 控制。
///
/// 只做「把正在播的这一路地址交给局域网渲染器」这一件事：不转码、不代理，
/// 设备拿到的就是订阅里的原始地址。需要自定义请求头才能播的源，电视通常带不上，
/// 界面会在投屏前把这件事说明白。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:xml/xml.dart';

const dlnaSsdpAddress = '239.255.255.250';
const dlnaSsdpPort = 1900;
const dlnaRendererSearchTarget = 'urn:schemas-upnp-org:device:MediaRenderer:1';
const _defaultAvTransport = 'urn:schemas-upnp-org:service:AVTransport:1';

/// 一台局域网渲染器。描述读不出来时也保留下来，让界面显示原始响应。
class DlnaDevice {
  const DlnaDevice({
    required this.location,
    required this.friendlyName,
    required this.modelName,
    required this.controlUrl,
    required this.serviceType,
    required this.descriptionXml,
    this.ssdpHeaders = const {},
    this.descriptionError,
  });

  /// SSDP 回应里的 LOCATION，设备描述的地址。
  final Uri location;
  final String friendlyName;
  final String modelName;

  /// AVTransport 的控制地址；null 表示这台设备没有可投屏的服务。
  final Uri? controlUrl;

  /// 带版本号的服务类型，SOAPACTION 必须和它逐字一致。
  final String serviceType;
  final String descriptionXml;
  final Map<String, String> ssdpHeaders;
  final String? descriptionError;

  String get id => ssdpHeaders['usn'] ?? location.toString();
  bool get canCast => controlUrl != null && descriptionError == null;
  String get name => friendlyName.isNotEmpty
      ? friendlyName
      : modelName.isNotEmpty
          ? modelName
          : location.host;
  String get host => location.host;
  String get controlPath => controlUrl?.toString() ?? '';
}

/// 一步 SOAP 调用的请求与原始响应。
class DlnaCastStep {
  const DlnaCastStep({
    required this.action,
    required this.endpoint,
    required this.statusCode,
    required this.requestBody,
    required this.responseBody,
  });

  final String action;
  final Uri endpoint;
  final int statusCode;
  final String requestBody;
  final String responseBody;

  bool get ok => statusCode >= 200 && statusCode < 300;
}

/// 一次投屏（SetAVTransportURI + Play）或停止投屏的结果。
class DlnaCastResult {
  const DlnaCastResult({required this.device, required this.steps, this.error});

  final DlnaDevice device;
  final List<DlnaCastStep> steps;

  /// 连不上、地址坏了这类没走到 HTTP 的错误；SOAP 本身的失败看 [steps]。
  final String? error;

  bool get ok =>
      error == null && steps.isNotEmpty && steps.every((step) => step.ok);

  String get summary => _summaryOf(steps);

  /// 设备返回的错误原因（UPnPError / faultstring），没有就退回状态码。
  String? get fault {
    for (final step in steps) {
      if (step.ok) continue;
      final body = step.responseBody;
      final description =
          RegExp(r'<errorDescription>(.*?)</errorDescription>', dotAll: true)
              .firstMatch(body)
              ?.group(1);
      final fault = RegExp(r'<faultstring>(.*?)</faultstring>', dotAll: true)
          .firstMatch(body)
          ?.group(1);
      final text = (description ?? fault)?.trim();
      return text == null || text.isEmpty
          ? 'HTTP ${step.statusCode}'
          : 'HTTP ${step.statusCode} · $text';
    }
    return null;
  }

  /// 界面上的「原始响应」：把每一步的请求与回应都按顺序摊开。
  String get raw => steps
      .map((step) => '>>> ${step.action} · ${step.endpoint}\n'
          '${step.requestBody}\n\n'
          '<<< HTTP ${step.statusCode}\n'
          '${step.responseBody}')
      .join('\n\n');
}

String _summaryOf(List<DlnaCastStep> steps) =>
    steps.map((step) => '${step.action}：HTTP ${step.statusCode}').join('；');

/// 解析 SSDP 的裸报文；没有 LOCATION 的回应（例如 NOTIFY）返回空表。
Map<String, String> parseSsdpResponse(String raw) {
  final headers = <String, String>{};
  final lines = raw.split(RegExp(r'\r?\n'));
  if (lines.isEmpty) return headers;
  if (!lines.first.trimLeft().toUpperCase().startsWith('HTTP/')) {
    return headers;
  }
  for (final line in lines.skip(1)) {
    final split = line.indexOf(':');
    if (split <= 0) continue;
    headers[line.substring(0, split).trim().toLowerCase()] =
        line.substring(split + 1).trim();
  }
  return headers;
}

/// 从设备描述 XML 里取出台名、型号与 AVTransport 控制地址。
DlnaDevice dlnaDeviceFromDescription({
  required Uri location,
  required String xml,
  Map<String, String> ssdpHeaders = const {},
  String? descriptionError,
}) {
  if (descriptionError != null) {
    return DlnaDevice(
      location: location,
      friendlyName: '',
      modelName: '',
      controlUrl: null,
      serviceType: _defaultAvTransport,
      descriptionXml: xml,
      ssdpHeaders: ssdpHeaders,
      descriptionError: descriptionError,
    );
  }
  try {
    final document = XmlDocument.parse(xml);
    final device = _firstElement(document, 'device');
    final friendly = _childText(device, 'friendlyName') ?? '';
    final model = _childText(device, 'modelName') ?? '';
    XmlElement? avTransport;
    for (final element in document.descendants.whereType<XmlElement>()) {
      if (element.name.local != 'service') continue;
      final type = _childText(element, 'serviceType') ?? '';
      if (type.contains('AVTransport')) {
        avTransport = element;
        break;
      }
    }
    final serviceType =
        _childText(avTransport, 'serviceType') ?? _defaultAvTransport;
    final rawControl = _childText(avTransport, 'controlURL') ?? '';
    Uri? controlUrl;
    String? error;
    if (rawControl.isEmpty) {
      error = '设备描述里没有 AVTransport 的 controlURL';
    } else {
      try {
        final resolved = location.resolve(rawControl);
        if (resolved.scheme != 'http' && resolved.scheme != 'https') {
          error = 'controlURL 不是 HTTP 地址：$resolved';
        } else if (resolved.host.toLowerCase() != location.host.toLowerCase()) {
          // 设备描述来自局域网里的任意一台主机，控制地址必须同主机，
          // 否则一张被伪造的描述就能把我们指去内网/本机的任意服务。
          error = 'controlURL 指向另一台主机：$resolved';
        } else {
          controlUrl = resolved;
        }
      } on FormatException catch (e) {
        error = 'controlURL 不是合法地址：$e';
      }
    }
    return DlnaDevice(
      location: location,
      friendlyName: friendly,
      modelName: model,
      controlUrl: controlUrl,
      serviceType: serviceType,
      descriptionXml: xml,
      ssdpHeaders: ssdpHeaders,
      descriptionError: error,
    );
  } on XmlException catch (e) {
    return DlnaDevice(
      location: location,
      friendlyName: '',
      modelName: '',
      controlUrl: null,
      serviceType: _defaultAvTransport,
      descriptionXml: xml,
      ssdpHeaders: ssdpHeaders,
      descriptionError: '设备描述不是合法 XML：$e',
    );
  }
}

XmlElement? _firstElement(XmlNode node, String local) {
  for (final element in node.descendants.whereType<XmlElement>()) {
    if (element.name.local == local) return element;
  }
  return null;
}

String? _childText(XmlElement? parent, String local) {
  if (parent == null) return null;
  for (final child in parent.childElements) {
    if (child.name.local == local) return child.innerText.trim();
  }
  return null;
}

/// 在局域网里找 MediaRenderer。先发三条 M-SEARCH（UDP 会丢），
/// 收齐回应后再并发读设备描述；读描述失败的设备也会返回，界面能显示原始原因。
Future<List<DlnaDevice>> discoverDlnaRenderers({
  Duration timeout = const Duration(seconds: 4),
  String searchTarget = dlnaRendererSearchTarget,
  int port = dlnaSsdpPort,
  InternetAddress? target,
}) async {
  RawDatagramSocket? socket;
  StreamSubscription<RawSocketEvent>? subscription;
  final replies = <String, Map<String, String>>{};
  try {
    socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0,
        reuseAddress: true);
    socket.broadcastEnabled = true;
    try {
      socket.joinMulticast(InternetAddress(dlnaSsdpAddress));
    } on SocketException {
      // 某些网卡不允许加入组播；M-SEARCH 的回应是单播，通常仍能收到。
    }
    subscription = socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      final datagram = socket!.receive();
      if (datagram == null) return;
      final headers =
          parseSsdpResponse(utf8.decode(datagram.data, allowMalformed: true));
      final location = headers['location'];
      if (location == null || location.isEmpty) return;
      if (replies.length >= 64) return;
      final key = (headers['usn'] ?? location).toLowerCase();
      replies.putIfAbsent(key, () => headers);
    });
    final message = 'M-SEARCH * HTTP/1.1\r\n'
        'HOST: $dlnaSsdpAddress:$port\r\n'
        'MAN: "ssdp:discover"\r\n'
        'MX: 2\r\n'
        'ST: $searchTarget\r\n'
        '\r\n';
    final payload = utf8.encode(message);
    final destination = target ?? InternetAddress(dlnaSsdpAddress);
    final stopwatch = Stopwatch()..start();
    for (var attempt = 0; attempt < 3; attempt++) {
      socket.send(payload, destination, port);
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    final remaining = timeout - stopwatch.elapsed;
    if (remaining > Duration.zero) {
      await Future<void>.delayed(remaining);
    }
    final locations = <String, Map<String, String>>{};
    for (final headers in replies.values) {
      final location = headers['location']!;
      locations.putIfAbsent(location, () => headers);
    }
    final devices = await Future.wait(
        locations.values.map((headers) => _loadDevice(headers)));
    devices.sort((a, b) {
      if (a.canCast != b.canCast) return a.canCast ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return devices;
  } finally {
    await subscription?.cancel();
    socket?.close();
  }
}

Future<DlnaDevice> _loadDevice(Map<String, String> headers) async {
  final rawLocation = headers['location']!;
  final Uri location;
  try {
    location = Uri.parse(rawLocation);
  } on FormatException catch (e) {
    return DlnaDevice(
      location: Uri(scheme: 'http', host: 'invalid'),
      friendlyName: '',
      modelName: '',
      controlUrl: null,
      serviceType: _defaultAvTransport,
      descriptionXml: '',
      ssdpHeaders: headers,
      descriptionError: 'LOCATION 不是合法地址：$e',
    );
  }
  if (location.scheme != 'http' && location.scheme != 'https') {
    return DlnaDevice(
      location: location,
      friendlyName: '',
      modelName: '',
      controlUrl: null,
      serviceType: _defaultAvTransport,
      descriptionXml: '',
      ssdpHeaders: headers,
      descriptionError: 'LOCATION 不是 HTTP 地址：$location',
    );
  }
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  try {
    final request =
        await client.getUrl(location).timeout(const Duration(seconds: 3));
    request.followRedirects = false;
    request.headers.set(HttpHeaders.userAgentHeader, 'StreamTV/0.1 UPnP/1.1');
    final response = await request.close().timeout(const Duration(seconds: 4));
    final body = await _readLimited(response, 512 * 1024)
        .timeout(const Duration(seconds: 4));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      return DlnaDevice(
        location: location,
        friendlyName: '',
        modelName: '',
        controlUrl: null,
        serviceType: _defaultAvTransport,
        descriptionXml: body,
        ssdpHeaders: headers,
        descriptionError: '设备描述返回 HTTP ${response.statusCode}',
      );
    }
    return dlnaDeviceFromDescription(
        location: location, xml: body, ssdpHeaders: headers);
  } catch (e) {
    return DlnaDevice(
      location: location,
      friendlyName: '',
      modelName: '',
      controlUrl: null,
      serviceType: _defaultAvTransport,
      descriptionXml: '',
      ssdpHeaders: headers,
      descriptionError: '读取设备描述失败：$e',
    );
  } finally {
    client.close(force: true);
  }
}

/// 根据地址猜一个 DLNA 的 MIME；猜不准时用通配，很多电视会自己嗅探。
String dlnaMimeFor(Uri url) {
  final path = url.path.toLowerCase();
  if (path.endsWith('.m3u8')) return 'application/vnd.apple.mpegurl';
  if (path.endsWith('.mpd')) return 'application/dash+xml';
  if (path.endsWith('.mp4') || path.endsWith('.m4v')) return 'video/mp4';
  if (path.endsWith('.mkv')) return 'video/x-matroska';
  if (path.endsWith('.webm')) return 'video/webm';
  if (path.endsWith('.flv')) return 'video/x-flv';
  if (path.endsWith('.ts')) return 'video/mp2t';
  if (path.endsWith('.m3u')) return 'audio/x-mpegurl';
  return 'video/*';
}

/// SetAVTransportURI 的 CurrentURIMetaData：电视靠它显示片名与挑解码器。
String buildDlnaMetadata({required String title, required Uri url}) {
  final mime = dlnaMimeFor(url);
  return '<?xml version="1.0" encoding="utf-8"?>'
      '<DIDL-Lite xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/"'
      ' xmlns:dc="http://purl.org/dc/elements/1.1/"'
      ' xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/">'
      '<item id="0" parentID="-1" restricted="1">'
      '<dc:title>${_xmlEscape(title)}</dc:title>'
      '<upnp:class>object.item.videoItem</upnp:class>'
      '<res protocolInfo="http-get:*:$mime:*">${_xmlEscape(url.toString())}'
      '</res></item></DIDL-Lite>';
}

/// 让设备播放 [url]。先 SetAVTransportURI，成功后再 Play；每一步的原始回应都留着。
Future<DlnaCastResult> castToDlna(
  DlnaDevice device, {
  required Uri url,
  required String title,
}) async {
  final control = device.controlUrl;
  if (control == null) {
    return DlnaCastResult(
        device: device, steps: const [], error: '这台设备没有 AVTransport 控制地址');
  }
  final steps = <DlnaCastStep>[];
  try {
    final metadata = buildDlnaMetadata(title: title, url: url);
    steps.add(await _soap(
      device,
      control,
      'SetAVTransportURI',
      '<InstanceID>0</InstanceID>'
          '<CurrentURI>${_xmlEscape(url.toString())}</CurrentURI>'
          '<CurrentURIMetaData>${_xmlEscape(metadata)}</CurrentURIMetaData>',
    ));
    if (!steps.last.ok) {
      return DlnaCastResult(device: device, steps: steps);
    }
    steps.add(await _soap(
      device,
      control,
      'Play',
      '<InstanceID>0</InstanceID><Speed>1</Speed>',
    ));
    return DlnaCastResult(device: device, steps: steps);
  } catch (e) {
    return DlnaCastResult(device: device, steps: steps, error: '$e');
  }
}

/// 让设备停下当前投屏。切台或关掉投屏时调用。
Future<DlnaCastResult> stopDlna(DlnaDevice device) async {
  final control = device.controlUrl;
  if (control == null) {
    return DlnaCastResult(
        device: device, steps: const [], error: '这台设备没有 AVTransport 控制地址');
  }
  final steps = <DlnaCastStep>[];
  try {
    steps.add(await _soap(
      device,
      control,
      'Stop',
      '<InstanceID>0</InstanceID>',
    ));
    return DlnaCastResult(device: device, steps: steps);
  } catch (e) {
    return DlnaCastResult(device: device, steps: steps, error: '$e');
  }
}

Future<DlnaCastStep> _soap(
  DlnaDevice device,
  Uri endpoint,
  String action,
  String inner,
) async {
  final service =
      device.serviceType.isEmpty ? _defaultAvTransport : device.serviceType;
  final body = '<?xml version="1.0" encoding="utf-8"?>'
      '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"'
      ' s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">'
      '<s:Body><u:$action xmlns:u="${_xmlEscape(service)}">$inner</u:$action>'
      '</s:Body></s:Envelope>';
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
  try {
    final request =
        await client.postUrl(endpoint).timeout(const Duration(seconds: 4));
    request.followRedirects = false;
    request.headers.contentType = ContentType('text', 'xml', charset: 'utf-8');
    request.headers.set('SOAPACTION', '"$service#$action"');
    request.headers.set(HttpHeaders.userAgentHeader, 'StreamTV/0.1 UPnP/1.1');
    // DLNA 设备对 chunked 支持参差，显式给长度最稳（实测某类假渲染器直接断连）。
    final payload = utf8.encode(body);
    request.contentLength = payload.length;
    request.add(payload);
    final response = await request.close().timeout(const Duration(seconds: 6));
    final text = await _readLimited(response, 256 * 1024)
        .timeout(const Duration(seconds: 6));
    return DlnaCastStep(
      action: action,
      endpoint: endpoint,
      statusCode: response.statusCode,
      requestBody: body,
      responseBody: text,
    );
  } finally {
    client.close(force: true);
  }
}

/// 设备描述与 SOAP 回应都来自局域网里的任意主机，读之前先封顶，别让一台设备把内存灌满。
Future<String> _readLimited(HttpClientResponse response, int limit) async {
  final bytes = <int>[];
  await for (final chunk in response) {
    bytes.addAll(chunk);
    if (bytes.length > limit) {
      throw HttpException('响应超过 ${limit ~/ 1024} KB，已放弃');
    }
  }
  return utf8.decode(bytes, allowMalformed: true);
}

String _xmlEscape(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');
