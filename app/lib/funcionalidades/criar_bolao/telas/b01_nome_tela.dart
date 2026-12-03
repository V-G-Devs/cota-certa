import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/formatacao.dart';
import '../../../nucleo/tema.dart';
import '../../inicio/estado/meus_boloes.dart';
import '../dados/modelos.dart';
import '../estado/criar_bolao_provider.dart';
import 'estrutura_passo.dart';

/// Cores do bolão (canvas B01): valor gravado → rótulo e amostra.
const coresBolao = <(String, String, Color)>[
  ('floresta', 'Floresta', Color(0xFF0A1F1A)),
  ('esmeralda', 'Esmeralda', Color(0xFF0E7A57)),
  ('ouro', 'Ouro', Color(0xFFF5B83D)),
  ('menta', 'Menta', Color(0xFF3DDC97)),
];

/// B01: nome, concurso e cor. O primeiro Continuar cria o rascunho; depois, edita.
class B01NomeTela extends ConsumerStatefulWidget {
  const B01NomeTela({super.key, this.rascunhoId});
  final String? rascunhoId;

  @override
  ConsumerState<B01NomeTela> createState() => _B01NomeTelaState();
}

class _B01NomeTelaState extends ConsumerState<B01NomeTela> {
  final _nome = TextEditingController();
  // Uma chave por tela: repetir o toque (ou a rede) não cria dois rascunhos.
  final _chave = const Uuid().v4();
  String? _concursoId;
  String _cor = 'floresta';
  bool _preenchido = false;
  bool _salvando = false;
  String? _erro;

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  void _preencher(RascunhoBolao r) {
    if (_preenchido) return;
    _preenchido = true;
    _nome.text = r.nome;
    _concursoId = r.concursoId;
    _cor = r.cor;
  }

  Future<void> _continuar() async {
    setState(() {
      _salvando = true;
      _erro = null;
    });
    try {
      final nome = _nome.text.trim();
      final String id;
      if (widget.rascunhoId == null) {
        final r = await ref.read(criarBolaoRepositorioProvider).criar(
              nome: nome,
              concursoId: _concursoId!,
              cor: _cor,
              chave: _chave,
            );
        id = r.bolaoId;
        ref.invalidate(meusBoloesProvider); // o rascunho novo aparece na A05
      } else {
        id = widget.rascunhoId!;
        await ref.read(criarBolaoProvider(id).notifier).editar({'nome': nome, 'cor': _cor});
      }
      if (mounted) context.go('/bolao/novo/cotas?rascunho=$id');
    } on ErroApp catch (e) {
      if (mounted) setState(() => _erro = e.mensagem);
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.rascunhoId;
    if (id != null) {
      return ComRascunho(bolaoId: id, construir: (r) {
        _preencher(r);
        return _formulario(context);
      });
    }
    return _formulario(context);
  }

  Widget _formulario(BuildContext context) {
    final concursos = ref.watch(concursosDisponiveisProvider);
    final lista = concursos.value ?? const <ConcursoDisponivel>[];
    if (_concursoId == null && lista.isNotEmpty) _concursoId = lista.first.id;
    final pode = _nome.text.trim().length >= 3 && _concursoId != null;

    return EstruturaPasso(
      passo: 1,
      titulo: 'Dê um nome ao bolão',
      subtitulo: 'Quatro passos curtos. Em 2 minutos está no ar.',
      voltarPara: '/inicio',
      botao: BotaoPasso(
        chave: const Key('b01-continuar'),
        rotulo: 'Continuar',
        salvando: _salvando,
        aoTocar: pode ? _continuar : null,
      ),
      filhos: [
        if (_erro != null) ...[FaixaAviso(_erro!, tipo: TipoFaixa.erro), const SizedBox(height: 12)],
        TextField(
          key: const Key('b01-nome'),
          controller: _nome,
          maxLength: 40,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Nome do bolão',
            helperText: 'É assim que ele aparece no convite do WhatsApp.',
          ),
          onChanged: (_) => setState(() {}),
        ),
        const RotuloSecao('Concurso'),
        switch (concursos) {
          AsyncError(:final error) => FaixaAviso(
              error is ErroApp ? error.mensagem : mensagemDoCodigo('erro_inesperado'),
              tipo: TipoFaixa.erro,
              acao: TextButton(
                onPressed: () => ref.invalidate(concursosDisponiveisProvider),
                child: const Text('Tentar novamente'),
              ),
            ),
          AsyncData() when lista.isEmpty => const FaixaAviso('Nenhum concurso aceitando bolões agora.'),
          AsyncData() => RadioGroup<String>(
              groupValue: _concursoId,
              onChanged: (v) {
                // O concurso não muda depois que o rascunho existe.
                if (widget.rascunhoId == null) setState(() => _concursoId = v);
              },
              child: Column(
                children: [
                  for (final c in lista)
                    RadioListTile<String>(
                      value: c.id,
                      enabled: widget.rascunhoId == null || c.id == _concursoId,
                      title: Text(c.nome),
                      subtitle: Text('Concurso ${c.numero} · sorteio ${formatarDataHora(c.sorteioPrevistoEm)}'),
                    ),
                ],
              ),
            ),
          _ => const Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator()),
            ),
        },
        const RotuloSecao('Cor do bolão'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (valor, rotulo, cor) in coresBolao)
              ChoiceChip(
                key: Key('b01-cor-$valor'),
                selected: _cor == valor,
                avatar: CircleAvatar(backgroundColor: cor, radius: 8),
                label: Text(rotulo),
                onSelected: (_) => setState(() => _cor = valor),
                selectedColor: CoresCotaCerta.menta.withValues(alpha: .35),
              ),
          ],
        ),
      ],
    );
  }
}
