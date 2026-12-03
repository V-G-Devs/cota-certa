import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

Stream<bool> mudancasConexaoRegistro() => Stream.multi((controle) {
  final evento = ((web.Event _) => controle.add(
    web.window.navigator.onLine,
  )).toJS;
  web.window.addEventListener('online', evento);
  web.window.addEventListener('offline', evento);
  controle.onCancel = () {
    web.window.removeEventListener('online', evento);
    web.window.removeEventListener('offline', evento);
  };
});
