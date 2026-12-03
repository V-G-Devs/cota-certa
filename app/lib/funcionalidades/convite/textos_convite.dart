/// Endereço público do app (link do convite). Trocado por `--dart-define=URL_PUBLICA=...`.
const urlPublica = String.fromEnvironment('URL_PUBLICA', defaultValue: 'https://cotacerta.app');

/// Link do convite de participação: `<URL_PUBLICA>/b/<codigo>`.
String linkConvite(String codigo) => '$urlPublica/b/$codigo';
