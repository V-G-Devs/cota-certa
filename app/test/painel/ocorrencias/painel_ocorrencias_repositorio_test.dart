import 'dart:convert';

import 'package:cota_certa/painel/ocorrencias/painel_ocorrencias_repositorio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('lê a fila e envia os filtros no contrato da Edge', () async {
    final cliente = SupabaseClient(
      'https://teste.invalid',
      'chave-publica-falsa',
      httpClient: MockClient((request) async {
        expect(request.url.path, '/functions/v1/painel_ocorrencias');
        expect(jsonDecode(request.body), {
          'acao': 'listar',
          'estado': 'recebida',
          'antes_de': '2026-12-02T00:00:00.000Z',
        });
        return http.Response(
          jsonEncode({
            'ocorrencias': [
              {
                'id': 'oc1',
                'protocolo': 'OC-7K2M-Q9TA',
                'tipo': 'denuncia_outro',
                'origem': 'membro',
                'estado': 'recebida',
                'prioridade': 'critica',
                'bolao_nome': 'Grupo da Firma',
                'responsavel_nome_curto': 'Ana',
                'versao': 2,
                'criada_em': '2026-12-01T12:00:00Z',
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(cliente.dispose);
    final fila = await PainelOcorrenciasRepositorio(cliente).fila(
      estado: 'recebida',
      antesDe: DateTime.utc(2026, 12, 2),
    );
    expect(fila.single.protocolo, 'OC-7K2M-Q9TA');
    expect(fila.single.versao, 2);
    expect(fila.single.responsavel, 'Ana');
  });
}
