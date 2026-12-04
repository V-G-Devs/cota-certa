import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'notificacao_navegador.dart';

extension type _PushSubscriptionJson._(JSObject _) implements JSObject {
  external JSString? get endpoint;
  external JSObject? get keys;
}

extension type _PushSubscriptionJs._(JSObject _) implements JSObject {
  external JSString? get endpoint;
  external _PushSubscriptionJson toJSON();
}

extension type _PushManagerJs._(JSObject _) implements JSObject {
  external JSPromise<_PushSubscriptionJs?> getSubscription();
  external JSPromise<_PushSubscriptionJs> subscribe(JSObject options);
}

extension type _ServiceWorkerRegJs._(JSObject _) implements JSObject {
  external _PushManagerJs? get pushManager;
}

class _NotificacaoNavegadorWeb implements NotificacaoNavegador {
  @override
  bool get suportado {
    try {
      final temNotificacao = web.window.hasProperty('Notification'.toJS).toDart;
      final temPush = web.window.hasProperty('PushManager'.toJS).toDart;
      final temSw = web.window.navigator.hasProperty('serviceWorker'.toJS).toDart;
      return temNotificacao && temPush && temSw;
    } catch (_) {
      return false;
    }
  }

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
  Future<String> permissao() async {
    if (!suportado) return 'denied';
    try {
      return web.Notification.permission;
    } catch (_) {
      return 'denied';
    }
  }

  Future<_ServiceWorkerRegJs?> _obterRegistro() async {
    try {
      final sw = web.window.navigator.serviceWorker;
      final existente = await sw.getRegistration('/').toDart;
      if (existente != null) {
        return existente as _ServiceWorkerRegJs;
      }
      final opcoes = web.RegistrationOptions(scope: '/');
      await sw.register('/push_sw.js'.toJS, opcoes).toDart;
      final pronto = await sw.ready.toDart;
      return pronto as _ServiceWorkerRegJs;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic>? _converterAssinatura(_PushSubscriptionJs sub) {
    final json = sub.toJSON();
    final endpoint = json.endpoint?.toDart;
    final keys = json.keys;
    if (endpoint == null || endpoint.isEmpty || keys == null) return null;
    final p256dh = keys.getProperty<JSAny?>('p256dh'.toJS);
    final auth = keys.getProperty<JSAny?>('auth'.toJS);
    if (p256dh == null || auth == null || !p256dh.isA<JSString>() || !auth.isA<JSString>()) {
      return null;
    }
    return {
      'endpoint': endpoint,
      'keys': {
        'p256dh': (p256dh as JSString).toDart,
        'auth': (auth as JSString).toDart,
      },
    };
  }

  @override
  Future<Map<String, dynamic>?> pedirEAssinar(String vapidChavePublica) async {
    if (!suportado) return null;
    if (ehIos && !naTelaInicial) return null;
    final chaveBytes = decodificarChaveVapidBase64Url(vapidChavePublica);
    if (chaveBytes.isEmpty) return null;

    try {
      final resultado = (await web.Notification.requestPermission().toDart).toDart;
      if (resultado != 'granted') return null;

      final registro = await _obterRegistro();
      final pushManager = registro?.pushManager;
      if (pushManager == null) return null;

      final atual = await pushManager.getSubscription().toDart;
      if (atual != null) {
        return _converterAssinatura(atual);
      }

      final opcoes = JSObject();
      opcoes.setProperty('userVisibleOnly'.toJS, true.toJS);
      opcoes.setProperty('applicationServerKey'.toJS, chaveBytes.toJS);
      final nova = await pushManager.subscribe(opcoes).toDart;
      return _converterAssinatura(nova);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> endpointAtual() async {
    if (!suportado) return null;
    try {
      final registro = await _obterRegistro();
      final pushManager = registro?.pushManager;
      if (pushManager == null) return null;
      final sub = await pushManager.getSubscription().toDart;
      return sub?.endpoint?.toDart;
    } catch (_) {
      return null;
    }
  }
}

NotificacaoNavegador criarNotificacaoNavegador() => _NotificacaoNavegadorWeb();
