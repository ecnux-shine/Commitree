import 'package:flutter/material.dart';

import '../core/Localization.dart';
import '../core/ThemeService.dart';

import '../widgets/HoverButton.dart';
import '../widgets/InputBox.dart';

class CloneCredentials {
  final String username;
  final String password;

  const CloneCredentials({required this.username, required this.password});
}

Future<CloneCredentials?> showCloneCredentialsDialog(
  BuildContext context, {
  required String url,
}) {
  return showDialog<CloneCredentials>(
    context: context,
    barrierColor: const Color(0x66000000),
    builder: (_) => _CloneCredentialsDialog(url: url),
  );
}

class _CloneCredentialsDialog extends StatefulWidget {
  final String url;

  const _CloneCredentialsDialog({required this.url});

  @override
  State<_CloneCredentialsDialog> createState() =>
      _CloneCredentialsDialogState();
}

class _CloneCredentialsDialogState extends State<_CloneCredentialsDialog> {
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool get _canSubmit =>
      _usernameController.text.trim().isNotEmpty &&
      _passwordController.text.isNotEmpty;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_canSubmit) return;
    Navigator.of(context).pop(
      CloneCredentials(
        username: _usernameController.text.trim(),
        password: _passwordController.text,
      ),
    );
  }

  String get _host {
    final Uri? uri = Uri.tryParse(widget.url);
    return uri == null || uri.host.isEmpty ? 'the remote repository' : uri.host;
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      backgroundColor: ThemeService.instance.palette.value.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: const Color(0x33000000),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(LocalizationService.instance.t('Authentication required'),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: ThemeService.instance.palette.value.text,
                      ),
                    ),
                  ),
                  HoverIconButton(
                    onPress: () => Navigator.of(context).pop(),
                    width: 28,
                    height: 28,
                    svgPath: 'res/icons/close.svg',
                    svgWidth: 13,
                    svgHeight: 13,
                    svgColor: ThemeService.instance.palette.value.muted,
                    hoverSvgColor: ThemeService.instance.palette.value.text,
                    hoverBackground: ThemeService.instance.palette.value.hover,
                    radius: 5,
                  ),
                ],
              ),
              SizedBox(height: 4),
              Text(
                'Enter the credentials for $_host. They are used only for this clone.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: ThemeService.instance.palette.value.muted,
                ),
              ),
              SizedBox(height: 16),
              Text(LocalizationService.instance.t('Username'),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: ThemeService.instance.palette.value.text,
                ),
              ),
              SizedBox(height: 6),
              _input(
                controller: _usernameController,
                hint: 'Username',
                autofocus: true,
                onChanged: (_) => setState(() {}),
              ),
              SizedBox(height: 12),
              Text(LocalizationService.instance.t('Password / token'),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: ThemeService.instance.palette.value.text,
                ),
              ),
              SizedBox(height: 6),
              _input(
                controller: _passwordController,
                hint: 'Password or personal access token',
                isPassword: true,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _submit(),
              ),
              SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  SizedBox(
                    width: 76,
                    height: 30,
                    child: HoverTextButton(
                      onPress: () => Navigator.of(context).pop(),
                      str: LocalizationService.instance.t('Cancel'),
                      height: 30,
                      background: ThemeService.instance.palette.value.hover,
                      hoverBackground:
                          ThemeService.instance.palette.value.hover,
                      border: Border.all(
                        color: ThemeService.instance.palette.value.border,
                      ),
                      fontColor: ThemeService.instance.palette.value.text,
                      hoverFontColor: ThemeService.instance.palette.value.text,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      radius: 6,
                    ),
                  ),
                  SizedBox(width: 8),
                  IgnorePointer(
                    ignoring: !_canSubmit,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 120),
                      opacity: _canSubmit ? 1 : 0.45,
                      child: SizedBox(
                        width: 88,
                        height: 30,
                        child: HoverTextButton(
                          onPress: _submit,
                          str: LocalizationService.instance.t('Continue'),
                          height: 30,
                          background:
                              ThemeService.instance.palette.value.accent,
                          hoverBackground:
                              ThemeService.instance.palette.value.accent,
                          fontColor: Colors.white,
                          hoverFontColor: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          radius: 6,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _input({
    required TextEditingController controller,
    required String hint,
    bool autofocus = false,
    bool isPassword = false,
    ValueChanged<String>? onChanged,
    ValueChanged<String>? onSubmitted,
  }) {
    return InputBox(
      controller: controller,
      autofocus: autofocus,
      isPassword: isPassword,
      height: 38,
      hintText: hint,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      textStyle: TextStyle(
        fontSize: 12.5,
        color: ThemeService.instance.palette.value.text,
      ),
      hintStyle: TextStyle(
        fontSize: 11.5,
        color: ThemeService.instance.palette.value.muted,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      fillColor: ThemeService.instance.palette.value.surface,
      enabledFillColor: ThemeService.instance.palette.value.surface,
      hoverFillColor: ThemeService.instance.palette.value.surfaceAlt,
      focusFillColor: ThemeService.instance.palette.value.surface,
      enabledBorderColor: ThemeService.instance.palette.value.border,
      hoverBorderColor: ThemeService.instance.palette.value.border,
      focusColor: ThemeService.instance.palette.value.accent,
      borderRadius: 6,
      focusedBorderWidth: 1.2,
    );
  }
}
