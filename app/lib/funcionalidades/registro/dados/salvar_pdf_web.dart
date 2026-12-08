import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'registro_repositorio.dart';

Future<void> salvarFolhaPdf(ArquivoFolhaPdf arquivo) async {
  final blob = web.Blob(
    [arquivo.bytes.toJS].toJS,
    web.BlobPropertyBag(type: 'application/pdf'),
  );
  final url = web.URL.createObjectURL(blob);
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = arquivo.nome;
  try {
    web.document.body?.append(link);
    link.click();
  } finally {
    link.remove();
    Timer(const Duration(seconds: 1), () => web.URL.revokeObjectURL(url));
  }
}
