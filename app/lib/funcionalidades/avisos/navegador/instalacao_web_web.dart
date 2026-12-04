import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'instalacao_web.dart';

const _propPedido = '__ccPedidoInstalacao';
const _propLegado = 'cotaCertaPromptInstalacao';

extension type _PedidoInstalacaoJs._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> prompt();
  external JSPromise<_EscolhaInstalacaoJs> get userChoice;
}

extension type _EscolhaInstalacaoJs._(JSObject _) implements JSObject {
  external String get outcome;
}

class _InstalacaoWebNavegador implements InstalacaoWeb {
  JSObject? get _pedido {
    final principal = web.window.getProperty<JSAny?>(_propPedido.toJS);
    if (principal != null && principal.isA<JSObject>()) {
      return principal as JSObject;
    }
    final legado = web.window.getProperty<JSAny?>(_propLegado.toJS);
    if (legado != null && legado.isA<JSObject>()) {
      return legado as JSObject;
    }
    return null;
  }

  @override
  bool get podePedir => _pedido != null;

  @override
  bool get ehIos {
    try {
      final ua = web.window.navigator.userAgent;
      if (RegExp(r'iPhone|iPad|iPod').hasMatch(ua)) return true;
      final platform = web.window.navigator.platform;
      final touchPoints = web.window.navigator.maxTouchPoints;
      return platform == 'MacIntel' && touchPoints > 1;
    } catch (_) {
      return false;
    }
  }

  @override
  bool get naTelaInicial {
    try {
      final standalone = web.window.matchMedia('(display-mode: standalone)').matches;
      final iosStandalone = web.window.navigator.getProperty<JSAny?>('standalone'.toJS);
      return standalone ||
          (iosStandalone != null && iosStandalone.isA<JSBoolean>() && (iosStandalone as JSBoolean).toDart);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> pedir() async {
    final pedido = _pedido;
    if (pedido == null) return false;
    final prompt = pedido as _PedidoInstalacaoJs;
    try {
      await prompt.prompt().toDart;
      final escolha = await prompt.userChoice.toDart;
      web.window.setProperty(_propPedido.toJS, null);
      web.window.setProperty(_propLegado.toJS, null);
      return escolha.outcome == 'accepted';
    } catch (_) {
      return false;
    }
  }
}

InstalacaoWeb criarInstalacaoWeb() => _InstalacaoWebNavegador();
