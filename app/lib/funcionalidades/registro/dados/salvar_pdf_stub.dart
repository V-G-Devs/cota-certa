import 'package:share_plus/share_plus.dart';

import 'registro_repositorio.dart';

/// Android e iOS (PGX-448): abre a folha de compartilhamento do sistema com o PDF,
/// de onde a pessoa salva em Arquivos, abre no leitor ou manda para si.
Future<void> salvarFolhaPdf(ArquivoFolhaPdf arquivo) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(arquivo.bytes, mimeType: 'application/pdf')],
      fileNameOverrides: [arquivo.nome],
    ),
  );
}
