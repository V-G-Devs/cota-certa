// Fumaça do app. Cada fase acrescenta o seu grupo; rápido, pega quebra grosseira.
import 'package:cota_certa/dominio/verificacao/hash.dart';
import 'package:cota_certa/dominio/verificacao/jcs.dart';
import 'package:cota_certa/dominio/verificacao/selo.dart';
import 'package:cota_certa/dominio/verificacao/semente.dart';
import 'package:cota_certa/funcionalidades/auth/dados/telefone.dart';
import 'package:cota_certa/funcionalidades/auth/estado/redirecionamento.dart';
import 'package:cota_certa/funcionalidades/inicio/telas/entrar_com_codigo.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:cota_certa/nucleo/formatacao.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('verificação (F01)', () {
    test('surpresinha → selo → hash do canônico, sem depender dos vetores', () {
      final semente = '0' * 64;
      final jogos = gerarSurpresinha(semente, 'fumaca', 2);
      final selo = calcularSelo(
        ListaParaSelo(
          bolaoId: '00000000-0000-0000-0000-000000000001',
          concurso: 1,
          configVersao: 1,
          formato: 'so6',
          seladaEm: '2026-12-30T23:04:00Z',
          jogos: [
            for (var i = 0; i < jogos.length; i++)
              JogoParaSelo(ordem: i + 1, dezenas: jogos[i], custoCt: 600),
          ],
        ),
      );
      expect(sha256Hex(selo.canonico), selo.hashHex);
      expect(selo.codigoPublico, matches(RegExp(r'^[0-9A-F]{4}-[0-9A-F]{4}$')));
      expect(compromissoSemente('id', semente), hasLength(64));
      expect(canonicalizar({'b': 1, 'a': 2}), '{"a":2,"b":1}');
    });
  });

  group('login e conta (F03)', () {
    test('telefone, redirecionamento seguro, convite, datas e mensagens', () {
      final e164 = normalizarTelefoneBr('(69) 99999-0002');
      expect(e164, '+5569999990002');
      expect(formatarTelefoneBr(e164!), '(69) 99999-0002');
      expect(destinoSeguro('https://mal.example/x'), '/inicio');
      expect(destinoSeguro('/bolao/1'), '/bolao/1');
      expect(
        decidirRedirecionamento(destino: Uri.parse('/inicio'), logado: false, nuncaAceitou: null),
        '/entrar?redirectTo=%2Finicio',
      );
      expect(decidirRedirecionamento(destino: Uri.parse(_excluir), logado: false, nuncaAceitou: null), isNull);
      expect(normalizarCodigoConvite(' ab12 cd '), 'AB12CD');
      expect(formatarData(DateTime.utc(2027, 3, 31, 23)), '31/03/2027');
      expect(mensagemDoCodigo('reautenticacao_necessaria'), isNot(mensagemDoCodigo('codigo_que_nao_existe')));
    });
  });
}

const _excluir = '/privacidade/excluir-conta';
