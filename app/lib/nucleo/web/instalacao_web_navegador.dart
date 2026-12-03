import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'instalacao_web.dart';

const _chaveDispensado = 'cc_convite_tela_inicial_dispensado';
const _propPrompt = 'cotaCertaPromptInstalacao';

extension type _PromptInstalacao._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> prompt();
  external JSPromise<_EscolhaInstalacao> get userChoice;
}

extension type _EscolhaInstalacao._(JSObject _) implements JSObject {
  external String get outcome;
}

class _Navegador implements InstalacaoWeb {
  @override
  bool get jaInstalado {
    final standalone = web.window.matchMedia('(display-mode: standalone)').matches;
    final iosStandalone = web.window.navigator.getProperty<JSAny?>('standalone'.toJS);
    return standalone || (iosStandalone != null && iosStandalone.isA<JSBoolean>() && (iosStandalone as JSBoolean).toDart);
  }

  @override
  bool get ehIosSafari {
    final ua = web.window.navigator.userAgent;
    return RegExp(r'iPhone|iPad|iPod').hasMatch(ua) && !RegExp(r'CriOS|FxiOS|EdgiOS').hasMatch(ua);
  }

  JSObject? get _prompt {
    final p = web.window.getProperty<JSAny?>(_propPrompt.toJS);
    return p != null && p.isA<JSObject>() ? p as JSObject : null;
  }

  @override
  bool get temPromptNativo => _prompt != null;

  @override
  Future<bool> pedirInstalacao() async {
    final p = _prompt;
    if (p == null) return false;
    final prompt = p as _PromptInstalacao;
    try {
      await prompt.prompt().toDart;
      final escolha = await prompt.userChoice.toDart;
      web.window.setProperty(_propPrompt.toJS, null);
      return escolha.outcome == 'accepted';
    } catch (_) {
      return false;
    }
  }

  @override
  bool get dispensado {
    try {
      return web.window.localStorage.getItem(_chaveDispensado) == '1';
    } catch (_) {
      return false;
    }
  }

  @override
  void dispensar() {
    try {
      web.window.localStorage.setItem(_chaveDispensado, '1');
    } catch (_) {}
  }
}

InstalacaoWeb criarInstalacaoWeb() => _Navegador();
