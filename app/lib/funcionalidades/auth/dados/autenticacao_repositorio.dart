import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/erros.dart';
import 'erros_auth.dart';

/// Login por código (D-13.19). Erros saem como [ErroApp] já traduzido.
class AutenticacaoRepositorio {
  AutenticacaoRepositorio(this._auth, {this._antesDeSair});
  final GoTrueClient _auth;
  final Future<void> Function()? _antesDeSair;

  Future<void> enviarCodigo({
    required String telefoneE164,
    required String captchaToken,
    OtpChannel canal = OtpChannel.sms,
  }) =>
      _traduzir(() => _auth.signInWithOtp(phone: telefoneE164, captchaToken: captchaToken, channel: canal));

  /// Devolve a sessão nova para a tela publicar na hora (sem esperar o `onAuthStateChange`).
  Future<Session?> confirmarCodigo({required String telefoneE164, required String codigo}) async {
    Session? sessao;
    await _traduzir(() async {
      sessao = (await _auth.verifyOTP(phone: telefoneE164, token: codigo, type: OtpType.sms)).session;
      return null;
    });
    return sessao;
  }

  /// Sai só deste aparelho. A sessão local some antes da chamada de rede; se a rede falhar,
  /// a pessoa sai do mesmo jeito (Review Focus 3).
  Future<void> sair() async {
    try {
      await _antesDeSair?.call().timeout(const Duration(seconds: 5));
    } catch (_) {
      // falha ou demora ao remover o dispositivo push nunca impede sair da conta
    }
    try {
      await _auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      // sessão local já removida pelo GoTrue antes da chamada ao servidor
    }
  }

  Future<void> _traduzir(Future<Object?> Function() acao) async {
    try {
      await acao();
    } on AuthException catch (e) {
      throw traduzirErroAuth(e);
    } on ErroApp {
      rethrow;
    } catch (_) {
      throw ErroApp('sem_conexao', mensagemDoCodigo('sem_conexao'));
    }
  }
}
