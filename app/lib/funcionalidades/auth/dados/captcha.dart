import 'package:cloudflare_turnstile/cloudflare_turnstile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Captcha antes de cada envio de código (D-13.19). O token é de uso único: [reiniciar] depois
/// de cada envio, com ou sem erro.
abstract interface class Captcha {
  Widget construir({required void Function(String token) aoResolver, VoidCallback? aoExpirar});
  void reiniciar();
}

/// Site key pública do Turnstile por `--dart-define=CAPTCHA_SITE_KEY=...`. Sem ela, usa a chave
/// de teste pública da Cloudflare (sempre passa; o segredo do servidor em produção a recusa).
const _siteKey = String.fromEnvironment('CAPTCHA_SITE_KEY', defaultValue: '1x00000000000000000000AA');

class CaptchaTurnstile implements Captcha {
  TurnstileController? _controle;

  @override
  Widget construir({required void Function(String token) aoResolver, VoidCallback? aoExpirar}) {
    final controle = _controle = TurnstileController();
    return CloudflareTurnstile(
      siteKey: _siteKey,
      controller: controle,
      options: TurnstileOptions(language: 'pt-br', theme: TurnstileTheme.light),
      onTokenReceived: aoResolver,
      onTokenExpired: aoExpirar,
      onError: (_) => aoExpirar?.call(),
    );
  }

  @override
  void reiniciar() {
    _controle?.refreshToken();
  }
}

final captchaProvider = Provider<Captcha>((ref) => CaptchaTurnstile());
