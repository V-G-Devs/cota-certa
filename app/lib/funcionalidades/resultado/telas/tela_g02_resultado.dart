import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/tema.dart';
import '../../../nucleo/whatsapp.dart';
import '../dados/resultado_repositorio.dart';
import '../estado/resultado_providers.dart';
import 'mensagem_resultado.dart';

/// Tela G02 — Resultado do sorteio (`/bolao/:id/resultado`).
class TelaG02Resultado extends ConsumerWidget {
  const TelaG02Resultado({
    super.key,
    required this.bolaoId,
    this.nomeBolao = 'Bolão',
  });

  final String bolaoId;
  final String nomeBolao;

  String _horaSp(DateTime instante) {
    final sp = instante.toUtc().subtract(const Duration(hours: 3));
    final h = sp.hour.toString().padLeft(2, '0');
    final m = sp.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Future<void> _avisarGrupo(BuildContext context, WidgetRef ref, ResultadoBolao dados) async {
    // PGX-422: o nome vem da RPC; o parâmetro fica só como reserva.
    final nome = dados.nomeBolao.isNotEmpty ? dados.nomeBolao : nomeBolao;
    final texto = mensagemResultado(dados, nome, bolaoId: bolaoId);
    final mensageiro = ScaffoldMessenger.of(context);
    var abriu = false;
    try {
      abriu = await ref.read(abrirLinkExternoProvider)(linkWhatsApp(texto));
    } catch (_) {
      // sem WhatsApp nem navegador: copia abaixo
    }
    if (abriu) return;
    await Clipboard.setData(ClipboardData(text: texto));
    mensageiro.showSnackBar(
      const SnackBar(content: Text('Mensagem copiada. Cole no grupo do WhatsApp.')),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncDados = ref.watch(resultadoBolaoProvider(bolaoId));

    return Scaffold(
      appBar: AppBar(
        leading: VoltarOuIr('/bolao/$bolaoId'),
        title: const Text('Resultado do sorteio'),
      ),
      body: CorpoLimitado(
        child: asyncDados.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (erro, _) {
            final msg = erro is ErroApp ? erro.mensagem : mensagemDoCodigo('erro_inesperado');
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(msg, style: const TextStyle(color: CoresCotaCerta.vermelho)),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => ref.invalidate(resultadoBolaoProvider(bolaoId)),
                    child: const Text('Tentar de novo'),
                  ),
                ],
              ),
            );
          },
          data: (dados) => _buildConteudo(context, ref, dados),
        ),
      ),
    );
  }

  Widget _buildConteudo(BuildContext context, WidgetRef ref, ResultadoBolao dados) {
    final res = dados.resultado;
    if (res == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Aguardando apuração oficial das dezenas...',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final oficial = res.oficial;
    final seloTexto = oficial
        ? (res.oficialEm != null
            ? 'Resultado oficial · conferido às ${_horaSp(res.oficialEm!)}'
            : 'Resultado oficial')
        : 'Provisório · aguardando confirmação';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Chip(
                label: Text(seloTexto),
                backgroundColor: oficial
                    ? CoresCotaCerta.menta.withValues(alpha: 0.3)
                    : CoresCotaCerta.ouro.withValues(alpha: 0.3),
              ),
              if (res.origem == 'manual')
                const Chip(label: Text('Conferido pela equipe')),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            color: CoresCotaCerta.tinta,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  // PGX-432: o diâmetro acompanha a largura para as seis dezenas caberem numa linha.
                  LayoutBuilder(
                    builder: (context, restricoes) {
                      const espaco = 8.0;
                      final n = res.dezenas.isEmpty ? 1 : res.dezenas.length;
                      final diametro = ((restricoes.maxWidth - espaco * (n - 1)) / n).clamp(32.0, 44.0);
                      return Wrap(
                        spacing: espaco,
                        runSpacing: espaco,
                        alignment: WrapAlignment.center,
                        children: [
                          for (final d in res.dezenas)
                            Container(
                              width: diametro,
                              height: diametro,
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(
                                color: CoresCotaCerta.ouro,
                                shape: BoxShape.circle,
                              ),
                              child: FittedBox(
                                child: Text(
                                  d.toString().padLeft(2, '0'),
                                  style: const TextStyle(
                                    color: CoresCotaCerta.tinta,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  Text(
                    dados.conferido
                        ? resumoResultadoTexto(dados)
                        : 'Conferindo os jogos do bolão...',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: CoresCotaCerta.papel,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (!oficial) ...[
            const SizedBox(height: 12),
            // PGX-424: faixa sólida; o Card translúcido deixava a sombra sujar o fundo.
            const FaixaAviso('Valores oficiais entram após confirmação', tipo: TipoFaixa.alerta),
          ],
          if (dados.conferido && dados.jogos.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              'Jogos com acertos',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 10),
            for (final jogo in dados.jogos) _buildCardJogo(jogo),
          ],
          const SizedBox(height: 20),
          if (dados.conferido) ...[
            if (dados.premiado)
              FilledButton(
                onPressed: oficial ? () => context.push('/bolao/$bolaoId/rateio') : null,
                child: const Text('Ver divisão do prêmio'),
              )
            else if (oficial)
              FilledButton(
                onPressed: () => context.push('/bolao/$bolaoId/encerrado'),
                child: const Text('Ver resumo e encerrar'),
              ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => _avisarGrupo(context, ref, dados),
              child: const Text('Avisar o grupo'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCardJogo(JogoConferido jogo) {
    final acertadas = jogo.acertadas.toSet();
    final resumo = formatarContagensFaixas(jogo.contagens);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Jogo #${jogo.ordem.toString().padLeft(2, '0')}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(width: 8),
                if (resumo.isNotEmpty)
                  Text(
                    resumo,
                    style: const TextStyle(
                      color: CoresCotaCerta.esmeralda,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (jogo.corrigido) ...[
                  const SizedBox(width: 8),
                  const Text(
                    'Bilhete corrigido',
                    style: TextStyle(
                      color: CoresCotaCerta.textoSecundario,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final d in jogo.dezenas)
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: acertadas.contains(d)
                          ? CoresCotaCerta.ouro
                          : CoresCotaCerta.nuvem,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      d.toString().padLeft(2, '0'),
                      style: TextStyle(
                        color: CoresCotaCerta.tinta,
                        fontWeight: acertadas.contains(d)
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                  ),
              ],
            ),
            if (jogo.teriaAcertado) ...[
              const SizedBox(height: 10),
              const Text(
                'Teria acertado, mas não foi registrado',
                style: TextStyle(
                  color: CoresCotaCerta.vermelho,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
