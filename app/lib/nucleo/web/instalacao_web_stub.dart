import 'instalacao_web.dart';

/// Fora do navegador (Android/iOS nativos, testes): nada a oferecer.
class _SemNavegador implements InstalacaoWeb {
  @override
  bool get jaInstalado => false;
  @override
  bool get ehIosSafari => false;
  @override
  bool get temPromptNativo => false;
  @override
  Future<bool> pedirInstalacao() async => false;
  @override
  bool get dispensado => false;
  @override
  void dispensar() {}
}

InstalacaoWeb criarInstalacaoWeb() => _SemNavegador();
