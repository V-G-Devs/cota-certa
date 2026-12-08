import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/barra_inferior.dart';
import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/marca.dart';
import '../../../nucleo/relogio.dart';
import '../../../nucleo/tema.dart';
import '../../conta/dados/modelos.dart';
import '../../conta/estado/minha_conta.dart';
import '../estado/meus_boloes.dart';
import 'entrar_com_codigo.dart';

const _mutedEscuro = Color(0xFFA9BDB5);

/// "30/12 às 18:00" no horário de Brasília.
String _quando(DateTime d) => formatarDataHora(d).replaceFirst(' ', ' às ');

String _primeiroNome(MinhaConta? c) {
  final base = (c?.nomeCurto ?? c?.nome ?? '').trim();
  return base.isEmpty ? '' : base.split(RegExp(r'\s+')).first;
}

String _iniciais(MinhaConta? c) {
  final partes = (c?.nome ?? c?.nomeCurto ?? '').trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (partes.isEmpty) return '?';
  final a = partes.first[0];
  final b = partes.length > 1 ? partes.last[0] : '';
  return (a + b).toUpperCase();
}

String _papel(String papel) => switch (papel) {
  'organizador' => 'Você organiza',
  'coorganizador' => 'Você co-organiza',
  _ => 'Você participa',
};

(String, Color, Color) _estado(String estado) => switch (estado) {
  'rascunho' => ('Rascunho', const Color(0xFFECE8DF), const Color(0xFF4C5A54)),
  'aberto' => ('Aberto', const Color(0xFFE1F6EC), const Color(0xFF0A5E43)),
  'fechado' => ('Fechado', const Color(0xFFECE8DF), const Color(0xFF4C5A54)),
  'montado' => ('Jogos montados', const Color(0xFFE3EDF9), const Color(0xFF174C8A)),
  'registrado' => ('Registrado', const Color(0xFFE3EDF9), const Color(0xFF174C8A)),
  'sorteado' => ('Sorteado', const Color(0xFFF9E2A8), const Color(0xFF5E4100)),
  'rateado' => ('Prêmio dividido', const Color(0xFFF9E2A8), const Color(0xFF5E4100)),
  'encerrado' => ('Encerrado', const Color(0xFFECE8DF), const Color(0xFF4C5A54)),
  'cancelado' => ('Cancelado', const Color(0xFFFBE4E1), const Color(0xFF8E1D13)),
  _ => (estado, const Color(0xFFECE8DF), const Color(0xFF4C5A54)),
};

/// "3 de 40 cotas pagas" quando `listar_meus_boloes` traz as contagens (F04.7); rascunho e
/// cancelado não têm cotas a mostrar.
String? _cotasPagas(BolaoResumo b) =>
    b.cotasPagas == null || b.totalCotas == null || const {'rascunho', 'cancelado'}.contains(b.estado)
        ? null
        : '${b.cotasPagas} de ${b.totalCotas} cotas pagas';

String _rotaDoBolao(BolaoResumo b) {
  if (b.estado == 'rascunho') return '/bolao/novo/${b.passoRascunho ?? 'nome'}?rascunho=${b.bolaoId}';
  if (b.papel == 'participante') return '/bolao/${b.bolaoId}/transparencia';
  return '/bolao/${b.bolaoId}';
}

/// A05 Início (canvas A05-Inicio).
class InicioTela extends ConsumerWidget {
  const InicioTela({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conta = ref.watch(minhaContaProvider).value;
    final boloes = ref.watch(meusBoloesProvider);
    final agora = ref.watch(agoraProvider)();

    Future<void> atualizar() async {
      ref.invalidate(minhaContaProvider);
      try {
        final _ = await ref.refresh(meusBoloesProvider.future);
      } catch (_) {
        // o erro aparece na própria lista
      }
    }

    // PGX-447: sem rede, a faixa de erro fica no topo e a última lista (ou ao menos as ações) continua.
    Widget faixaErro(Object error) => FaixaAviso(
      error is ErroApp ? error.mensagem : mensagemDoCodigo('erro_inesperado'),
      tipo: TipoFaixa.erro,
      acao: TextButton(onPressed: () => ref.invalidate(meusBoloesProvider), child: const Text('Tentar novamente')),
    );

    final List<Widget> conteudo = switch (boloes) {
      AsyncData(:final value) when value.isEmpty => [const _Vazio()],
      AsyncData(:final value) => _lista(context, value, agora),
      AsyncError(:final error, hasValue: true) when boloes.value!.isNotEmpty => [
        faixaErro(error),
        const SizedBox(height: 12),
        ..._lista(context, boloes.value!, agora),
      ],
      AsyncError(:final error) => [faixaErro(error), const SizedBox(height: 12), const _Acoes()],
      _ => [
        const Padding(
          padding: EdgeInsets.only(top: 48),
          child: Center(child: CircularProgressIndicator()),
        ),
      ],
    };

    return Scaffold(
      bottomNavigationBar: BarraInferior(destinos: ref.watch(destinosBarraProvider), rotaAtual: '/inicio'),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: atualizar,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Mega da Virada 2026',
                            style: TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario),
                          ),
                          Semantics(
                            header: true,
                            // PGX-446: com fonte grande o nome encolhe em vez de quebrar no meio.
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                _primeiroNome(conta).isEmpty ? 'Oi!' : 'Oi, ${_primeiroNome(conta)}',
                                maxLines: 1,
                                style: const TextStyle(
                                  fontFamily: 'ClashDisplay',
                                  fontWeight: FontWeight.w600,
                                  fontSize: 30,
                                  height: 1.05,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Semantics(
                      button: true,
                      label: 'Seu perfil',
                      excludeSemantics: true,
                      child: InkResponse(
                        onTap: () => context.go('/perfil'),
                        radius: 24,
                        child: Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(color: Color(0xFFD6E2F5), shape: BoxShape.circle),
                          child: Text(_iniciais(conta), style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ),
                  ],
                ),
                if (conta?.aceitesPendentes == true) ...[
                  const SizedBox(height: 12),
                  FaixaAviso(
                    'Os termos foram atualizados. Revise para reservar ou publicar.',
                    tipo: TipoFaixa.alerta,
                    acao: TextButton(
                      onPressed: () => context.push('/conta/termos?redirectTo=${Uri.encodeComponent('/inicio')}'),
                      child: const Text('Revisar'),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                ...conteudo,
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _lista(BuildContext context, List<BolaoResumo> boloes, DateTime agora) {
    final destaque = boloes.where((b) => b.ativo).firstOrNull;
    return [
      if (destaque != null) ...[_Destaque(bolao: destaque, agora: agora), const SizedBox(height: 12)],
      const _Acoes(),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: const Text('Seus bolões', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
            ),
          ),
          Text('${boloes.length}', style: const TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario)),
        ],
      ),
      const SizedBox(height: 8),
      for (final b in boloes) ...[_ItemBolao(bolao: b), const SizedBox(height: 8)],
    ];
  }
}

class _Destaque extends StatelessWidget {
  const _Destaque({required this.bolao, required this.agora});
  final BolaoResumo bolao;
  final DateTime agora;

  @override
  Widget build(BuildContext context) {
    final fecha = bolao.estado == 'aberto' ? bolao.fechaEm : null;
    final texto = fecha == null ? null : textoFechamento(fecha, agora);
    final numero = texto == null ? null : RegExp(r'\d+').firstMatch(texto)?.group(0);
    const claro = TextStyle(
      fontFamily: 'ClashDisplay',
      fontWeight: FontWeight.w600,
      fontSize: 20,
      color: CoresCotaCerta.nuvem,
    );
    return Material(
      color: CoresCotaCerta.tinta,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('destaque'),
        onTap: () => context.push(_rotaDoBolao(bolao)),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      bolao.nome,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: .7,
                        color: _mutedEscuro,
                      ),
                    ),
                  ),
                  const ExcludeSemantics(child: MarcaCotaCerta(tamanho: 30)),
                ],
              ),
              const SizedBox(height: 10),
              if (texto != null)
                Text.rich(
                  numero == null
                      ? TextSpan(text: texto, style: claro)
                      : TextSpan(
                          children: [
                            TextSpan(text: texto.substring(0, texto.indexOf(numero))),
                            TextSpan(
                              text: numero,
                              style: const TextStyle(fontSize: 50, height: .9, color: CoresCotaCerta.menta),
                            ),
                            TextSpan(text: texto.substring(texto.indexOf(numero) + numero.length)),
                          ],
                        ),
                  style: claro,
                )
              else
                Text(_estado(bolao.estado).$1, style: claro),
              const SizedBox(height: 12),
              Wrap(
                spacing: 16,
                runSpacing: 4,
                children: [
                  if (fecha != null)
                    Text('Fecha ${_quando(fecha)}', style: const TextStyle(fontSize: 13, color: _mutedEscuro)),
                  Text(
                    'Sorteio ${_quando(bolao.sorteioPrevistoEm)}',
                    style: const TextStyle(fontSize: 13, color: _mutedEscuro),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Acoes extends StatelessWidget {
  const _Acoes();
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: FilledButton.icon(
          onPressed: () => context.go('/bolao/novo/nome'),
          icon: const Icon(Icons.add, size: 18),
          label: const FittedBox(fit: BoxFit.scaleDown, child: Text('Criar bolão')),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: OutlinedButton.icon(
          onPressed: () => mostrarEntrarComCodigo(context),
          icon: const Icon(Icons.qr_code_2, size: 18),
          label: const FittedBox(fit: BoxFit.scaleDown, child: Text('Entrar com código')),
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
        ),
      ),
    ],
  );
}

class _ItemBolao extends StatelessWidget {
  const _ItemBolao({required this.bolao});
  final BolaoResumo bolao;

  @override
  Widget build(BuildContext context) {
    final (rotulo, fundo, cor) = _estado(bolao.estado);
    final encerrado = const {'encerrado', 'cancelado'}.contains(bolao.estado);
    return Opacity(
      opacity: encerrado ? .78 : 1,
      child: Material(
        color: CoresCotaCerta.papel,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push(_rotaDoBolao(bolao)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: bolao.ativo ? const Color(0xFFE1F6EC) : const Color(0xFFECE8DF),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const ExcludeSemantics(child: MarcaCotaCerta(tamanho: 26)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          bolao.nome,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                        ),
                        Text(
                          _papel(bolao.papel),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario),
                        ),
                        if (_cotasPagas(bolao) case final linha?)
                          Text(
                            linha,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    height: 26,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: fundo, borderRadius: BorderRadius.circular(999)),
                    child: Text(
                      rotulo,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cor),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Vazio extends StatelessWidget {
  const _Vazio();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(color: CoresCotaCerta.papel, borderRadius: BorderRadius.circular(24)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ExcludeSemantics(child: Center(child: MarcaCotaCerta(tamanho: 56))),
        const SizedBox(height: 14),
        const Text(
          'Você ainda não está em nenhum bolão',
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'ClashDisplay', fontWeight: FontWeight.w600, fontSize: 22),
        ),
        const SizedBox(height: 6),
        const Text(
          'Crie o bolão da galera ou entre com o código que o organizador mandou.',
          textAlign: TextAlign.center,
          style: TextStyle(color: CoresCotaCerta.textoSecundario),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: () => context.go('/bolao/novo/nome'), child: const Text('Criar meu primeiro bolão')),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () => mostrarEntrarComCodigo(context),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: const Text('Entrar com código'),
        ),
      ],
    ),
  );
}
