import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'instalacao_web_indisponivel.dart'
    if (dart.library.js_interop) 'instalacao_web_web.dart';

/// Interface para convite "adicionar à tela inicial" na Web (D-13.6, F14.9).
abstract interface class InstalacaoWeb {
  bool get podePedir;
  bool get ehIos;
  bool get naTelaInicial;
  Future<bool> pedir();
}

final instalacaoWebProvider = Provider<InstalacaoWeb>((ref) => criarInstalacaoWeb());
