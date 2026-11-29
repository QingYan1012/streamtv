import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:streamtv/src/cast/dlna.dart';
import 'package:xml/xml.dart';

const _rendererDescription = '''<?xml version="1.0" encoding="utf-8"?>
<root xmlns="urn:schemas-upnp-org:device-1-0">
  <device>
    <deviceType>urn:schemas-upnp-org:device:MediaRenderer:1</deviceType>
    <friendlyName>客厅电视</friendlyName>
    <modelName>FakeTV 4K</modelName>
    <serviceList>
      <service>
        <serviceType>urn:schemas-upnp-org:service:ConnectionManager:1</serviceType>
        <controlURL>/upnp/control/cm</controlURL>
      </service>
      <service>
        <serviceType>urn:schemas-upnp-org:service:AVTransport:2</serviceType>
        <controlURL>/upnp/control/avt</controlURL>
      </service>
    </serviceList>
  </device>
</root>''';

DlnaDevice _device(int port) => DlnaDevice(
      location: Uri.parse('http://127.0.0.1:$port/device.xml'),
      friendlyName: '客厅电视',
      modelName: 'FakeTV 4K',
      controlUrl: Uri.parse('http://127.0.0.1:$port/control'),
      serviceType: 'urn:schemas-upnp-org:service:AVTransport:1',
      descriptionXml: _rendererDescription,
    );

void main() {
  group('SSDP 与设备描述', () {
    test('解析的响应头不区分大小写，保留 LOCATION 与 USN', () {
      final headers = parseSsdpResponse('HTTP/1.1 200 OK\r\n'
          'CACHE-CONTROL: max-age=1800\r\n'
          'location: http://192.168.1.8:9000/d.xml\r\n'
          'USN: uuid:tv-1::urn:schemas-upnp-org:device:MediaRenderer:1\r\n'
          'ST: urn:schemas-upnp-org:device:MediaRenderer:1\r\n'
          '\r\n');
      expect(headers['location'], 'http://192.168.1.8:9000/d.xml');
      expect(headers['usn'], startsWith('uuid:tv-1'));
      expect(headers['st'], contains('MediaRenderer'));
    });

    test('NOTIFY 与不是 HTTP 回应的报文不当作设备', () {
      expect(parseSsdpResponse('NOTIFY * HTTP/1.1\r\nLOCATION: x\r\n\r\n'),
          isEmpty);
      expect(parseSsdpResponse('garbage\r\nLOCATION: x\r\n'), isEmpty);
    });

    test('从描述里挑 AVTransport（不是第一个服务），并解析相对 controlURL', () {
      final device = dlnaDeviceFromDescription(
        location: Uri.parse('http://192.168.1.8:9000/root/device.xml'),
        xml: _rendererDescription,
      );
      expect(device.friendlyName, '客厅电视');
      expect(device.modelName, 'FakeTV 4K');
      expect(device.serviceType, 'urn:schemas-upnp-org:service:AVTransport:2');
      expect(device.controlUrl.toString(),
          'http://192.168.1.8:9000/upnp/control/avt');
      expect(device.canCast, isTrue);
    });

    test('controlURL 指向另一台主机时拒绝投屏', () {
      final device = dlnaDeviceFromDescription(
        location: Uri.parse('http://192.168.1.8/device.xml'),
        xml: '<root><device><friendlyName>可疑设备</friendlyName>'
            '<serviceList><service>'
            '<serviceType>urn:schemas-upnp-org:service:AVTransport:1</serviceType>'
            '<controlURL>http://127.0.0.1:9000/control</controlURL>'
            '</service></serviceList></device></root>',
      );
      expect(device.canCast, isFalse);
      expect(device.descriptionError, contains('另一台主机'));
    });

    test('描述坏了 / 缺 controlURL 时保留设备并写明原因', () {
      final broken = dlnaDeviceFromDescription(
        location: Uri.parse('http://192.168.1.8/d.xml'),
        xml: '<root><device>没有闭合',
      );
      expect(broken.canCast, isFalse);
      expect(broken.descriptionError, contains('不是合法 XML'));

      final missing = dlnaDeviceFromDescription(
        location: Uri.parse('http://192.168.1.8/d.xml'),
        xml: '<root><device><friendlyName>无名</friendlyName>'
            '<serviceList><service>'
            '<serviceType>urn:schemas-upnp-org:service:AVTransport:1</serviceType>'
            '</service></serviceList></device></root>',
      );
      expect(missing.canCast, isFalse);
      expect(missing.descriptionError, contains('controlURL'));
    });
  });

  group('DIDL-Lite 与 SOAP', () {
    test('元数据按地址猜 MIME，标题与地址都做 XML 转义', () {
      final didl = buildDlnaMetadata(
        title: 'CCTV-1 & 测试',
        url: Uri.parse('http://example.com/live/a.m3u8?token=1&x=2'),
      );
      expect(didl, contains('application/vnd.apple.mpegurl'));
      final document = XmlDocument.parse(didl);
      final title = document.descendants
          .whereType<XmlElement>()
          .firstWhere((element) => element.name.local == 'title');
      expect(title.innerText, 'CCTV-1 & 测试');
      final res = document.descendants
          .whereType<XmlElement>()
          .firstWhere((element) => element.name.local == 'res');
      expect(res.innerText, 'http://example.com/live/a.m3u8?token=1&x=2');
    });

    test('投屏先 SetAVTransportURI 再 Play，两个请求都带服务版本与转义后的地址', () async {
      final requests = <String, String>{};
      final lengths = <String, int>{};
      final chunked = <String, bool>{};
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        final body = await utf8.decoder.bind(request).join();
        final key = request.headers.value('soapaction') ?? '';
        requests[key] = body;
        lengths[key] = request.contentLength;
        chunked[key] = request.headers.chunkedTransferEncoding;
        request.response.statusCode = 200;
        request.response.headers.contentType = ContentType('text', 'xml');
        request.response.write(
            '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/">'
            '<s:Body><u:Response xmlns:u="urn:schemas-upnp-org:service:AVTransport:1"/>'
            '</s:Body></s:Envelope>');
        await request.response.close();
      });

      final url = Uri.parse('http://example.com/live/a.m3u8?token=1&x=2');
      final result = await castToDlna(_device(server.port),
          url: url, title: 'CCTV-1 & 测试');
      expect(result.ok, isTrue, reason: result.error ?? result.raw);
      expect(result.steps.map((step) => step.action),
          ['SetAVTransportURI', 'Play']);
      expect(result.summary, contains('SetAVTransportURI：HTTP 200'));

      final setKey =
          requests.keys.firstWhere((key) => key.contains('#SetAVTransportURI'));
      expect(setKey,
          '"urn:schemas-upnp-org:service:AVTransport:1#SetAVTransportURI"');
      // 显式 Content-Length：电视端对 chunked 支持参差（假渲染器曾直接断连）。
      expect(chunked[setKey], isFalse);
      expect(lengths[setKey], utf8.encode(requests[setKey]!).length);
      final setBody = XmlDocument.parse(requests[setKey]!);
      String textOf(String local) => setBody.descendants
          .whereType<XmlElement>()
          .firstWhere((element) => element.name.local == local)
          .innerText;
      expect(textOf('CurrentURI'), url.toString());
      final metadata = XmlDocument.parse(textOf('CurrentURIMetaData'));
      final metadataTitle = metadata.descendants
          .whereType<XmlElement>()
          .firstWhere((element) => element.name.local == 'title');
      expect(metadataTitle.innerText, 'CCTV-1 & 测试');

      final playKey = requests.keys.firstWhere((key) => key.contains('#Play'));
      expect(playKey, '"urn:schemas-upnp-org:service:AVTransport:1#Play"');
      expect(requests[playKey], contains('<Speed>1</Speed>'));
      expect(chunked[playKey], isFalse);
      expect(lengths[playKey], greaterThan(0));
    });

    test('设备回 500 时保留原始 fault，投屏判失败', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        await utf8.decoder.bind(request).join();
        request.response.statusCode = 500;
        request.response.headers.contentType = ContentType('text', 'xml');
        request.response.write(
            '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/">'
            '<s:Body><s:Fault><faultcode>s:Client</faultcode>'
            '<faultstring>UPnPError</faultstring><detail>'
            '<UPnPError xmlns="urn:schemas-upnp-org:control-1-0">'
            '<errorCode>501</errorCode>'
            '<errorDescription>Action Failed</errorDescription>'
            '</UPnPError></detail></s:Fault></s:Body></s:Envelope>');
        await request.response.close();
      });

      final result = await castToDlna(_device(server.port),
          url: Uri.parse('http://example.com/live.m3u8'), title: '测试台');
      expect(result.ok, isFalse);
      expect(result.steps.length, 1);
      expect(result.fault, contains('Action Failed'));
      expect(result.raw, contains('<errorCode>501</errorCode>'));
    });

    test('停止投屏只发 Stop', () async {
      final actions = <String>[];
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        await utf8.decoder.bind(request).join();
        actions.add(request.headers.value('soapaction') ?? '');
        request.response.statusCode = 200;
        request.response.write('<ok/>');
        await request.response.close();
      });

      final result = await stopDlna(_device(server.port));
      expect(result.ok, isTrue);
      expect(actions.single, contains('#Stop'));
    });
  });

  test('发现链路：M-SEARCH 回应 → 拉设备描述 → 给出可投屏设备', () async {
    final http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => http.close(force: true));
    http.listen((request) async {
      request.response.statusCode = 200;
      request.response.headers.contentType =
          ContentType('text', 'xml', charset: 'utf-8');
      request.response.write(_rendererDescription);
      await request.response.close();
    });

    final ssdp = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(ssdp.close);
    final subscription = ssdp.listen((event) {
      if (event != RawSocketEvent.read) return;
      final datagram = ssdp.receive();
      if (datagram == null) return;
      final message = utf8.decode(datagram.data);
      if (!message.contains('M-SEARCH')) return;
      final reply = 'HTTP/1.1 200 OK\r\n'
          'CACHE-CONTROL: max-age=1800\r\n'
          'EXT:\r\n'
          'LOCATION: http://127.0.0.1:${http.port}/device.xml\r\n'
          'SERVER: FakeTV/1.0 UPnP/1.1\r\n'
          'ST: urn:schemas-upnp-org:device:MediaRenderer:1\r\n'
          'USN: uuid:fake-tv::urn:schemas-upnp-org:device:MediaRenderer:1\r\n'
          '\r\n';
      ssdp.send(utf8.encode(reply), datagram.address, datagram.port);
    });
    addTearDown(subscription.cancel);

    final devices = await discoverDlnaRenderers(
      timeout: const Duration(milliseconds: 300),
      target: InternetAddress.loopbackIPv4,
      port: ssdp.port,
    );
    expect(devices, hasLength(1));
    expect(devices.single.friendlyName, '客厅电视');
    expect(devices.single.canCast, isTrue);
    expect(devices.single.controlPath, endsWith('/upnp/control/avt'));
    expect(devices.single.ssdpHeaders['usn'], startsWith('uuid:fake-tv'));
  });
}
