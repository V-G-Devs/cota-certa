import 'package:cota_certa/funcionalidades/auth/estado/sessao.dart';
import 'package:cota_certa/funcionalidades/pagamentos/estado/pagamentos_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../apoio/app_teste.dart';
import 'apoio_pagamentos.dart';

Session sessaoDe(String id) => Session(
      accessToken: 'token-$id',
      tokenType: 'bearer',
      user: User(id: id, appMetadata: const {}, userMetadata: const {}, aud: 'authenticated', createdAt: '2026-12-01T00:00:00Z'),
    );

/// PGX-461: trocar de conta no mesmo aparelho não pode reaproveitar Pessoas nem Pix da conta anterior.
void main() {
  test('Pessoas e Pix são relidos quando a conta muda', () async {
    final repo = RepoFalso();
    final container = ProviderContainer(
      overrides: [
        sessaoProvider.overrideWith(() => SessaoFixa(sessaoDe('organizador'))),
        pagamentosRepositorioProvider.overrideWithValue(repo),
      ],
      retry: (_, _) => null,
    );
    addTearDown(container.dispose);
    const args = (bolaoId: 'b1', filtro: 'todos');
    container.listen(pessoasProvider(args), (_, _) {});
    container.listen(pixCotaProvider('r1'), (_, _) {});

    await container.read(pessoasProvider(args).future);
    await container.read(pixCotaProvider('r1').future);

    (container.read(sessaoProvider.notifier) as SessaoFixa).trocar(null);
    (container.read(sessaoProvider.notifier) as SessaoFixa).trocar(sessaoDe('participante'));
    await container.read(pessoasProvider(args).future);
    await container.read(pixCotaProvider('r1').future);

    expect(repo.chamadas.where((c) => c == 'listarPessoas:b1:todos'), hasLength(2));
    expect(repo.chamadas.where((c) => c == 'gerarPix:r1'), hasLength(2));
  });
}
