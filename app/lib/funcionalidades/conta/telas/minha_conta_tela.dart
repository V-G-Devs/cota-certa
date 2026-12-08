import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/barra_inferior.dart';
import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/tema.dart';
import '../../auth/dados/telefone.dart';
import '../../auth/estado/sessao.dart';
import '../../avisos/telas/convite_tela_inicial.dart';
import '../../inicio/estado/meus_boloes.dart';
import '../dados/modelos.dart';
import '../estado/minha_conta.dart';

/// E-mail de suporte (troca de telefone e exportação de dados, D-10) por `--dart-define`.
const _suporteEmail = String.fromEnvironment('SUPORTE_EMAIL', defaultValue: 'suporte@cotacerta.app');

/// X01 Minha conta (`/perfil`).
class MinhaContaTela extends ConsumerWidget {
  const MinhaContaTela({super.key});

  Future<void> _sair(BuildContext context, WidgetRef ref) async {
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Sair da conta neste aparelho?'),
        content: const Text('Seus bolões continuam salvos. Para voltar, é só entrar com o celular.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(d).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(d).pop(true), child: const Text('Sair da conta')),
        ],
      ),
    );
    if (confirmou != true) return;
    try {
      await ref.read(autenticacaoRepositorioProvider).sair();
    } catch (_) {
      // sem rede: a sessão local já foi removida; sai do mesmo jeito (Review Focus 3)
    }
    ref.read(sessaoProvider.notifier).definir(null);
    ref.invalidate(minhaContaProvider);
    ref.invalidate(meusBoloesProvider);
    if (context.mounted) context.go('/entrar');
  }

  void _suporte(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    backgroundColor: CoresCotaCerta.papel,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => const Padding(
      padding: EdgeInsets.fromLTRB(24, 24, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Trocar telefone ou exportar meus dados', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
          SizedBox(height: 10),
          SelectableText('Peça pelo suporte: $_suporteEmail.'),
          SizedBox(height: 6),
          Text(
            'Respondemos em até 15 dias, como manda a LGPD.',
            style: TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conta = ref.watch(minhaContaProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Minha conta'),
        automaticallyImplyLeading: false,
        backgroundColor: CoresCotaCerta.nuvem,
      ),
      bottomNavigationBar: BarraInferior(destinos: ref.watch(destinosBarraProvider), rotaAtual: '/perfil'),
      body: SafeArea(
        child: switch (conta) {
          AsyncData(value: final MinhaConta c) => _conteudo(context, ref, c),
          AsyncError() => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Não foi possível carregar sua conta.'),
                TextButton(onPressed: () => ref.invalidate(minhaContaProvider), child: const Text('Tentar de novo')),
              ],
            ),
          ),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }

  Widget _conteudo(BuildContext context, WidgetRef ref, MinhaConta c) {
    final pedido = c.pedidoPrivacidade;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (pedido != null) ...[
            FaixaAviso('Exclusão pedida · protocolo ${pedido.protocolo}', tipo: TipoFaixa.alerta),
            const SizedBox(height: 12),
          ],
          _Cartao(
            children: [
              _Linha(rotulo: 'Nome', valor: c.nome ?? '—'),
              _Linha(rotulo: 'Nome curto', valor: c.nomeCurto ?? '—'),
              _Linha(rotulo: 'Celular', valor: formatarTelefoneBr(c.telefoneE164)),
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'Seu celular é a sua identidade no Cota Certa.',
                  style: TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: c.status == 'ativo' ? () => _editarNome(context, c) : null,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Editar nome'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const ConviteTelaInicial(),
          const SizedBox(height: 12),
          _Cartao(
            children: [
              _Acao(
                icone: Icons.description_outlined,
                texto: 'Termos e privacidade',
                aoTocar: () => context.push('/conta/termos?modo=leitura'),
              ),
              _Acao(
                icone: Icons.support_agent_outlined,
                texto: 'Trocar telefone ou exportar meus dados',
                aoTocar: () => _suporte(context),
              ),
              _Acao(
                icone: Icons.delete_outline,
                texto: 'Excluir conta',
                cor: CoresCotaCerta.vermelho,
                aoTocar: () => context.push('/privacidade/excluir-conta'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () => _sair(context, ref),
            icon: const Icon(Icons.logout),
            label: const Text('Sair'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          ),
        ],
      ),
    );
  }

  Future<void> _editarNome(BuildContext context, MinhaConta c) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: CoresCotaCerta.papel,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _EditarNome(conta: c),
  );
}

class _EditarNome extends ConsumerStatefulWidget {
  const _EditarNome({required this.conta});
  final MinhaConta conta;
  @override
  ConsumerState<_EditarNome> createState() => _EditarNomeState();
}

class _EditarNomeState extends ConsumerState<_EditarNome> {
  late final _nome = TextEditingController(text: widget.conta.nome ?? '');
  late final _curto = TextEditingController(text: widget.conta.nomeCurto ?? '');
  bool _salvando = false;
  String? _erro;

  @override
  void dispose() {
    _nome.dispose();
    _curto.dispose();
    super.dispose();
  }

  bool get _valido {
    final n = _nome.text.trim().length, k = _curto.text.trim().length;
    return n >= 3 && n <= 60 && (k == 0 || (k >= 2 && k <= 20));
  }

  Future<void> _salvar() async {
    setState(() {
      _salvando = true;
      _erro = null;
    });
    try {
      final curto = _curto.text.trim();
      await ref
          .read(contaRepositorioProvider)
          .atualizarPerfil(
            nome: _nome.text.trim(),
            nomeCurto: curto.isEmpty ? null : curto,
            revisao: widget.conta.revisao,
          );
      ref.invalidate(minhaContaProvider);
      if (mounted) Navigator.of(context).pop();
    } on ErroApp catch (e) {
      if (e.codigo == 'revisao_conflito') ref.invalidate(minhaContaProvider);
      if (mounted) {
        setState(() {
          _erro = e.mensagem;
          _salvando = false;
        });
      }
    }
  }

  @override
  // PGX-445: rola em paisagem com o teclado aberto, em vez de estourar.
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(24, 20, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Editar nome', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
        const SizedBox(height: 16),
        TextField(
          key: const Key('campo-nome'),
          controller: _nome,
          textCapitalization: TextCapitalization.words,
          maxLength: 60,
          decoration: const InputDecoration(labelText: 'Nome', border: OutlineInputBorder()),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('campo-nome-curto'),
          controller: _curto,
          maxLength: 20,
          decoration: const InputDecoration(
            labelText: 'Nome curto',
            helperText: 'Como aparece na lista do bolão.',
            border: OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
        if (_erro != null) ...[const SizedBox(height: 8), FaixaAviso(_erro!, tipo: TipoFaixa.erro)],
        const SizedBox(height: 16),
        FilledButton(onPressed: _valido && !_salvando ? _salvar : null, child: const Text('Salvar')),
      ],
    ),
  );
}

class _Cartao extends StatelessWidget {
  const _Cartao({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Material(
    color: CoresCotaCerta.papel,
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    ),
  );
}

class _Linha extends StatelessWidget {
  const _Linha({required this.rotulo, required this.valor});
  final String rotulo;
  final String valor;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 96,
          child: Text(rotulo, style: const TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario)),
        ),
        Expanded(
          child: Text(valor, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    ),
  );
}

class _Acao extends StatelessWidget {
  const _Acao({required this.icone, required this.texto, required this.aoTocar, this.cor});
  final IconData icone;
  final String texto;
  final VoidCallback aoTocar;
  final Color? cor;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    minTileHeight: 52,
    leading: Icon(icone, color: cor ?? CoresCotaCerta.esmeralda),
    title: Text(
      texto,
      style: TextStyle(color: cor, fontWeight: FontWeight.w600),
    ),
    trailing: const Icon(Icons.chevron_right),
    onTap: aoTocar,
  );
}
