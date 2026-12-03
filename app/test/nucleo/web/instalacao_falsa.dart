import 'package:cota_certa/nucleo/web/instalacao_web.dart';

/// Instalação falsa para testes (sem navegador).
class InstalacaoFalsa implements InstalacaoWeb {
  InstalacaoFalsa({
    this.jaInstalado = false,
    this.ehIosSafari = false,
    this.temPromptNativo = false,
    this.dispensado = false,
    this.aceita = true,
  });
  @override
  final bool jaInstalado;
  @override
  final bool ehIosSafari;
  @override
  final bool temPromptNativo;
  @override
  bool dispensado;
  final bool aceita;
  int pedidos = 0;

  @override
  Future<bool> pedirInstalacao() async {
    pedidos++;
    return aceita;
  }

  @override
  void dispensar() => dispensado = true;
}
