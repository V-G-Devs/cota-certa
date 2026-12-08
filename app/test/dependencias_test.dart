// PGX-408 / QA3-02: o captcha (cloudflare_turnstile) usa InAppWebView com keepAlive. Ao sair da
// tela, ele chama disposeKeepAlive, que deixa um valor null no mapa keepAliveWebViews do plugin.
// Quando a Activity é destruída, o InAppWebViewManager.dispose do flutter_inappwebview_android
// 1.1.x percorre esse mapa sem checar null e lança NPE. A 1.2.0-beta.3 já checa.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('flutter_inappwebview_android resolvido tem o dispose que tolera keepAlive já descartado', () {
    final lock = File('pubspec.lock').readAsStringSync();
    final m = RegExp(r'\n  flutter_inappwebview_android:\n(?:    .*\n)*?    version: "(\d+)\.(\d+)\.[^"]*"').firstMatch(lock);
    expect(m, isNotNull, reason: 'flutter_inappwebview_android sumiu do pubspec.lock');
    final (maior, menor) = (int.parse(m!.group(1)!), int.parse(m.group(2)!));
    expect(maior > 1 || (maior == 1 && menor >= 2), isTrue,
        reason: 'versão ${m.group(0)!.split('version: ').last} tem o NPE do QA3-02; mantenha >= 1.2.0-beta.3');
  });
}
