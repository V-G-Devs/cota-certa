import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'instalacao_web_stub.dart' if (dart.library.js_interop) 'instalacao_web_navegador.dart';

/// Instalação do app web na tela inicial (PWA). No iPhone os avisos só chegam com o app na tela
/// inicial (D-13.6, D-04). Fora do navegador não há o que oferecer.
abstract class InstalacaoWeb {
  /// Já aberto como app instalado (display-mode standalone).
  bool get jaInstalado;

  /// Safari do iPhone/iPad: não há prompt; mostramos o passo a passo.
  bool get ehIosSafari;

  /// Chrome/Android guardou o `beforeinstallprompt` em `window.cotaCertaPromptInstalacao`.
  bool get temPromptNativo;

  /// Abre o prompt nativo; `true` se a pessoa aceitou.
  Future<bool> pedirInstalacao();

  /// A pessoa tocou "Agora não" (guardado em `localStorage['cc_convite_tela_inicial_dispensado']`).
  bool get dispensado;
  void dispensar();
}

final instalacaoWebProvider = Provider<InstalacaoWeb>((ref) => criarInstalacaoWeb());
