import 'dart:math';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:muzzi_tennis/core/app_theme.dart';
import 'package:muzzi_tennis/models/personagem_muzzi.dart';
import 'package:muzzi_tennis/widgets/muzzi_open_jogo.dart';

/// Easter egg "Muzzi Open": escolha um personagem da equipe e jogue contra outro,
/// sorteado. Aberto ao clicar 5 vezes seguidas no logo, ou pela rota `/muzzi-open`.
class MuzziOpenPage extends StatefulWidget {
  const MuzziOpenPage({super.key});

  @override
  State<MuzziOpenPage> createState() => _MuzziOpenPageState();
}

class _MuzziOpenPageState extends State<MuzziOpenPage> {
  final _aleatorio = Random();
  PersonagemMuzzi? _jogador;
  PersonagemMuzzi? _adversario;

  void _escolher(PersonagemMuzzi personagem) {
    final outros = personagensMuzzi.where((p) => p.id != personagem.id).toList();
    setState(() {
      _jogador = personagem;
      _adversario = outros[_aleatorio.nextInt(outros.length)];
    });
  }

  void _voltarParaEscolha() {
    setState(() {
      _jogador = null;
      _adversario = null;
    });
  }

  void _sair() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      Navigator.pushReplacementNamed(context, '/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final jogador = _jogador;
    final adversario = _adversario;
    return Scaffold(
      backgroundColor: AppTheme.fundoPreto,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _cabecalho(),
                  const SizedBox(height: 20),
                  if (jogador == null || adversario == null)
                    _escolhaDePersonagem()
                  else ...[
                    _confronto(jogador, adversario),
                    const SizedBox(height: 16),
                    MuzziOpenJogo(
                      key: ValueKey('${jogador.id}-${adversario.id}'),
                      jogador: jogador,
                      adversario: adversario,
                      onTrocarPersonagem: _voltarParaEscolha,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cabecalho() {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'VOCÊ ACHOU O EASTER EGG',
                style: GoogleFonts.barlowCondensed(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                  color: AppTheme.verdeMuzziTennis,
                ),
              ),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'MUZZI ',
                      style: GoogleFonts.barlowCondensed(color: AppTheme.textoBranco),
                    ),
                    TextSpan(
                      text: 'OPEN',
                      style: GoogleFonts.barlowCondensed(color: AppTheme.verdeMuzziTennis),
                    ),
                  ],
                ),
                style: GoogleFonts.barlowCondensed(fontSize: 48, fontWeight: FontWeight.w900),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Voltar ao site',
          onPressed: _sair,
          icon: const Icon(Icons.close_rounded, color: AppTheme.textoBranco, size: 28),
        ),
      ],
    );
  }

  Widget _escolhaDePersonagem() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Escolha quem vai entrar em quadra. O adversário é sorteado entre o resto da equipe.',
          style: GoogleFonts.barlow(fontSize: 16, color: AppTheme.textoCinza),
        ),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            const espaco = 16.0;
            final colunas = constraints.maxWidth >= 760 ? 3 : 2;
            final largura = (constraints.maxWidth - espaco * (colunas - 1)) / colunas;
            return Wrap(
              spacing: espaco,
              runSpacing: espaco,
              children: [
                for (final personagem in personagensMuzzi)
                  SizedBox(
                    width: largura,
                    child: _CartaoPersonagem(
                      personagem: personagem,
                      onTap: () => _escolher(personagem),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _confronto(PersonagemMuzzi jogador, PersonagemMuzzi adversario) {
    final estilo = GoogleFonts.barlowCondensed(
      fontSize: 22,
      fontWeight: FontWeight.w800,
      color: AppTheme.textoBranco,
    );
    return Row(
      children: [
        Flexible(child: Text(jogador.nome.toUpperCase(), style: estilo)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(
            'VS',
            style: estilo.copyWith(color: AppTheme.verdeMuzziTennis),
          ),
        ),
        Flexible(child: Text(adversario.nome.toUpperCase(), style: estilo)),
        const Spacer(),
        TextButton.icon(
          onPressed: _voltarParaEscolha,
          icon: const Icon(Icons.swap_horiz),
          label: const Text('Trocar'),
        ),
      ],
    );
  }
}

class _CartaoPersonagem extends StatefulWidget {
  final PersonagemMuzzi personagem;
  final VoidCallback onTap;

  const _CartaoPersonagem({required this.personagem, required this.onTap});

  @override
  State<_CartaoPersonagem> createState() => _CartaoPersonagemState();
}

class _CartaoPersonagemState extends State<_CartaoPersonagem> {
  bool _emFoco = false;

  Widget _atributo(String rotulo, int valor) {
    return Row(
      children: [
        SizedBox(
          width: 82,
          child: Text(rotulo, style: GoogleFonts.barlow(fontSize: 13, color: AppTheme.textoCinza)),
        ),
        for (var i = 1; i <= 5; i++)
          Padding(
            padding: const EdgeInsets.only(right: 3),
            child: Icon(
              i <= valor ? Icons.circle : Icons.circle_outlined,
              size: 10,
              color: AppTheme.verdeMuzziTennis,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final personagem = widget.personagem;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _emFoco = true),
      onExit: (_) => setState(() => _emFoco = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: AppTheme.superficiePreta,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _emFoco ? AppTheme.verdeMuzziTennis : AppTheme.bordaPreta,
              width: _emFoco ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 170,
                width: double.infinity,
                color: AppTheme.fundoPreto,
                child: Stack(
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 34,
                      child: Container(color: const Color(0xFF3A631B)),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 18,
                      child: SvgPicture.asset(personagem.asset, height: 140),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      personagem.nome.toUpperCase(),
                      style: GoogleFonts.barlowCondensed(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: _emFoco ? AppTheme.verdeMuzziTennis : AppTheme.textoBranco,
                      ),
                    ),
                    Text(
                      '${personagem.papel} · ${personagem.apelido}',
                      style: GoogleFonts.barlow(fontSize: 14, color: AppTheme.textoCinza),
                    ),
                    const SizedBox(height: 10),
                    _atributo('Velocidade', personagem.velocidade),
                    const SizedBox(height: 4),
                    _atributo('Força', personagem.forca),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
