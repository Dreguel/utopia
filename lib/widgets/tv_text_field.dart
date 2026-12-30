import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/native.dart';
import '../core/theme.dart';

class _ShowKeyboardIntent extends Intent {
  const _ShowKeyboardIntent();
}

class _LeaveLeftIntent extends Intent {
  const _LeaveLeftIntent();
}

/// Type de clavier d'un champ : sur Android TV / Fire TV, le clavier système n'est pas
/// utilisable à la télécommande (les flèches partent dans l'appli), donc on le coupe
/// et c'est le clavier UTOPIA ([TvKeyboard]) qui s'ouvre avec OK.
TextInputType tvKeyboardType([TextInputType type = TextInputType.text]) => Native.isTv ? TextInputType.none : type;

/// Rend un champ de texte utilisable à la télécommande (Fire TV, Android TV) :
/// - ↑ / ↓ passent au champ précédent / suivant (au lieu de bouger le curseur)
/// - OK ouvre le clavier (le clavier UTOPIA sur TV)
/// Sur téléphone, rien ne change.
class TvTextField extends StatelessWidget {
  final Widget child;
  const TvTextField({super.key, required this.child});

  /// ← depuis un champ tout à gauche de la page (TV) : le menu de l'appli. Faux : il reste quelque chose à gauche.
  static bool Function()? onLeftEdge;

  static void showKeyboard() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    final editable = ctx?.findAncestorStateOfType<EditableTextState>();
    if (Native.isTv && editable != null && ctx != null) {
      TvKeyboard.open(ctx, editable);
      return;
    }
    editable?.requestKeyboard();
    SystemChannels.textInput.invokeMethod('TextInput.show');
  }

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: <ShortcutActivator, Intent>{
        const SingleActivator(LogicalKeyboardKey.arrowDown):
            const DirectionalFocusIntent(TraversalDirection.down, ignoreTextFields: false),
        const SingleActivator(LogicalKeyboardKey.arrowUp):
            const DirectionalFocusIntent(TraversalDirection.up, ignoreTextFields: false),
        // Sur TV on écrit avec le clavier de l'appli : ← → quittent le champ (micro à droite, menu à gauche)
        if (Native.isTv) ...{
          const SingleActivator(LogicalKeyboardKey.arrowLeft, includeRepeats: false): const _LeaveLeftIntent(),
          const SingleActivator(LogicalKeyboardKey.arrowRight): const DirectionalFocusIntent(TraversalDirection.right, ignoreTextFields: false),
        },
        const SingleActivator(LogicalKeyboardKey.select): const _ShowKeyboardIntent(),
        if (Native.isTv) const SingleActivator(LogicalKeyboardKey.enter): const _ShowKeyboardIntent(),
        if (Native.isTv) const SingleActivator(LogicalKeyboardKey.numpadEnter): const _ShowKeyboardIntent(),
        const SingleActivator(LogicalKeyboardKey.gameButtonA): const _ShowKeyboardIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          _LeaveLeftIntent: CallbackAction<_LeaveLeftIntent>(onInvoke: (_) {
            if (!(onLeftEdge?.call() ?? false)) FocusManager.instance.primaryFocus?.focusInDirection(TraversalDirection.left);
            return null;
          }),
          _ShowKeyboardIntent: CallbackAction<_ShowKeyboardIntent>(onInvoke: (_) {
            showKeyboard();
            return null;
          }),
        },
        child: Native.isTv
            ? GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => WidgetsBinding.instance.addPostFrameCallback((_) => showKeyboard()),
                child: child,
              )
            : child,
      ),
    );
  }
}

/// Clavier à l'écran pour la télécommande : grille AZERTY parcourue aux flèches, OK pour taper.
class TvKeyboard extends StatefulWidget {
  final EditableTextState editable;
  const TvKeyboard._(this.editable);

  static bool _open = false;

  /// Champ en train d'être rempli (pour écrire depuis le téléphone).
  static EditableTextState? target;
  static final typed = ValueNotifier(0);

  static Future<void> open(BuildContext context, EditableTextState editable) async {
    if (_open) return;
    _open = true;
    target = editable;
    try {
      await showGeneralDialog(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Fermer',
        barrierColor: Colors.black.withValues(alpha: 0.25),
        transitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (_, __, ___) => TvKeyboard._(editable),
        transitionBuilder: (_, a, __, child) => SlideTransition(
          position: Tween(begin: const Offset(0, 0.3), end: Offset.zero)
              .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: FadeTransition(opacity: a, child: child),
        ),
      );
    } finally {
      _open = false;
      target = null;
    }
  }

  @override
  State<TvKeyboard> createState() => _TvKeyboardState();
}

enum _Mode { lower, upper, symbols }

class _TvKeyboardState extends State<TvKeyboard> {
  _Mode mode = _Mode.lower;
  late String text = widget.editable.textEditingValue.text;
  final FocusScopeNode _scope = FocusScopeNode(debugLabel: 'Clavier UTOPIA');

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_guard);
    TvKeyboard.typed.addListener(_fromPhone);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_guard);
    TvKeyboard.typed.removeListener(_fromPhone);
    _scope.dispose();
    super.dispose();
  }

  void _fromPhone() {
    if (mounted) setState(() => text = widget.editable.textEditingValue.text);
  }

  // Les résultats qui arrivent derrière (recherche en direct) peuvent voler le focus :
  // tant que le clavier est ouvert, il revient toujours sur la dernière touche.
  void _guard() {
    if (!mounted || _scope.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_scope.hasFocus) _scope.requestFocus();
    });
  }

  static const _letters = [
    ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'],
    ['a', 'z', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p'],
    ['q', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l', 'm'],
    ['w', 'x', 'c', 'v', 'b', 'n', 'é', 'è', 'à', '\''],
  ];
  static const _symbols = [
    ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'],
    ['@', '.', '-', '_', '/', ':', '?', '&', '=', '#'],
    ['!', ',', ';', '+', '*', '%', '(', ')', '"', '~'],
    ['ç', 'ù', 'ê', 'â', 'ô', 'î', 'ë', 'ï', '\$', '€'],
  ];

  bool get _obscure => widget.editable.widget.obscureText;

  void _set(String v) {
    setState(() => text = v);
    try {
      if (!widget.editable.mounted) throw FlutterError('champ fermé');
      widget.editable.userUpdateTextEditingValue(
        TextEditingValue(text: v, selection: TextSelection.collapsed(offset: v.length)),
        SelectionChangedCause.keyboard,
      );
    } on FlutterError {
      // Le champ a disparu derrière le clavier (page refermée) : le clavier se ferme aussi
      final r = ModalRoute.of(context);
      if (r != null && r.isCurrent) Navigator.of(context).pop();
    }
  }

  void _type(String s) {
    if (mode == _Mode.upper) {
      s = s.toUpperCase();
      setState(() => mode = _Mode.lower);
    }
    _set(text + s);
  }

  void _back() {
    if (text.isEmpty) return;
    final chars = text.characters;
    _set(chars.take(chars.length - 1).toString());
  }

  void _done() {
    Navigator.of(context).pop();
    final action = widget.editable.widget.textInputAction ?? TextInputAction.done;
    Future.delayed(const Duration(milliseconds: 120), () {
      final champ = widget.editable;
      if (!champ.mounted) return;
      champ.performAction(action);
      // Rien de sélectionné ensuite (recherche sans résultat) : la sélection reste sur le champ
      Future.delayed(const Duration(milliseconds: 120), () {
        if (!champ.mounted || !(ModalRoute.of(champ.context)?.isCurrent ?? true)) return;
        final f = FocusManager.instance.primaryFocus;
        final ecran = MediaQuery.sizeOf(champ.context);
        if (f == null || f is FocusScopeNode || f.context == null || f.rect.width * f.rect.height > ecran.width * ecran.height * .5) {
          champ.widget.focusNode.requestFocus();
        }
      });
    });
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.backspace) {
      _back();
      return KeyEventResult.handled;
    }
    // Télécommande avec clavier / chiffres : on tape directement.
    final c = e.character;
    if (c != null && c.length == 1 && c.codeUnitAt(0) >= 32 && c.codeUnitAt(0) != 127) {
      _set(text + c);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final keyW = ((w.clamp(320.0, 1100.0) - 60) / 10).clamp(34.0, 84.0);
    final keyH = (keyW * 0.62).clamp(34.0, 50.0);
    final rows = mode == _Mode.symbols ? _symbols : _letters;
    final shown = _obscure ? '•' * text.characters.length : text;
    return Align(
      alignment: Alignment.bottomCenter,
      child: Material(
        color: const Color(0xF2101018),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        child: FocusScope(
          node: _scope,
          onKeyEvent: _onKey,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
              // se réduit si la place manque (petit écran, taille d'interface agrandie)
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: keyW * 10,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(10)),
                    child: Text(
                      '$shown|',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.left,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (var r = 0; r < rows.length; r++)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var c = 0; c < rows[r].length; c++)
                          _Key(
                            width: keyW,
                            height: keyH,
                            autofocus: r == 1 && c == 0,
                            label: mode == _Mode.upper ? rows[r][c].toUpperCase() : rows[r][c],
                            onTap: () => _type(rows[r][c]),
                          ),
                      ],
                    ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _Key(
                        width: keyW * 1.5,
                        height: keyH,
                        icon: Icons.arrow_upward_rounded,
                        active: mode == _Mode.upper,
                        onTap: () => setState(() => mode = mode == _Mode.upper ? _Mode.lower : _Mode.upper),
                      ),
                      _Key(
                        width: keyW * 1.5,
                        height: keyH,
                        label: mode == _Mode.symbols ? 'abc' : '?!@',
                        onTap: () => setState(() => mode = mode == _Mode.symbols ? _Mode.lower : _Mode.symbols),
                      ),
                      _Key(width: keyW * 3, height: keyH, label: 'espace', onTap: () => _set('$text ')),
                      _Key(width: keyW * 1.5, height: keyH, icon: Icons.backspace_outlined, onTap: _back),
                      _Key(
                        width: keyW * 1.5,
                        height: keyH,
                        label: 'Effacer',
                        onTap: () => _set(''),
                      ),
                      _Key(width: keyW, height: keyH, label: 'OK', accent: true, onTap: _done),
                    ],
                  ),
                ],
              ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Key extends StatefulWidget {
  final double width, height;
  final String? label;
  final IconData? icon;
  final VoidCallback onTap;
  final bool autofocus, accent, active;
  const _Key({
    required this.width,
    required this.height,
    required this.onTap,
    this.label,
    this.icon,
    this.autofocus = false,
    this.accent = false,
    this.active = false,
  });

  @override
  State<_Key> createState() => _KeyState();
}

class _KeyState extends State<_Key> {
  bool f = false;

  @override
  Widget build(BuildContext context) {
    final bg = f
        ? Colors.white
        : widget.accent
            ? C.accent
            : widget.active
                ? C.accent.withValues(alpha: 0.5)
                : Colors.white.withValues(alpha: 0.08);
    final fg = f ? Colors.black : Colors.white;
    return Padding(
      padding: const EdgeInsets.all(2.5),
      child: FocusableActionDetector(
        autofocus: widget.autofocus,
        onShowFocusHighlight: (v) => setState(() => f = v),
        onFocusChange: (v) => setState(() => f = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            widget.onTap();
            return null;
          }),
        },
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.gameButtonA): ActivateIntent(),
        },
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 90),
            width: widget.width - 5,
            height: widget.height,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
            child: widget.icon != null
                ? Icon(widget.icon, size: 20, color: fg)
                : Text(widget.label ?? '',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: fg)),
          ),
        ),
      ),
    );
  }
}
