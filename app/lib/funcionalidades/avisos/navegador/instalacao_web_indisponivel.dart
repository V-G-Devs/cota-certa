import 'instalacao_web.dart';

class _InstalacaoIndisponivel implements InstalacaoWeb {
  @override
  bool get podePedir => false;

  @override
  bool get ehIos => false;

  @override
  bool get naTelaInicial => false;

  @override
  Future<bool> pedir() async => false;
}

InstalacaoWeb criarInstalacaoWeb() => _InstalacaoIndisponivel();
