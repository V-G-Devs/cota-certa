import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/erros.dart';
import 'erros_auth.dart';

/// Login por código (D-13.19). Erros saem como [ErroApp] já traduzido.
class AutenticacaoRepositorio {
  AutenticacaoRepositorio(this._auth);
  final GoTrueClient _auth;

  Future<void> enviarCodigo({
    required String telefoneE164,
    required String captchaToken,
    OtpChannel canal = OtpChannel.sms,
  }) =>
      _traduzir(() => _auth.signInWithOtp(phone: telefoneE164, captchaToken: captchaToken, channel: canal));

  Future<void> confirmarCodigo({required String telefoneE164, required String codigo}) =>
      _traduzir(() => _auth.verifyOTP(phone: telefoneE164, token: codigo, type: OtpType.sms));

  /// Sai só deste aparelho. A sessão local some antes da chamada de rede; se a rede falhar,
  /// a pessoa sai do mesmo jeito (Review Focus 3).
  Future<void> sair() async {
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
