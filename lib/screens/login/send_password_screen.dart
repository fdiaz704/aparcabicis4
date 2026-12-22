import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:aparcabicis4/l10n/l10n.dart';
import '../../providers/auth_provider.dart';
import '../../repositories/repository_exception.dart';
import '../../utils/api_error_messages.dart';
import '../../utils/constants.dart';
import '../../utils/helpers.dart';
import '../../utils/platform_icons.dart';
import '../../services/navigation_service.dart';

/// Recuperación de contraseña (RF-1.5) en dos pasos dentro de la misma
/// pantalla: pedir el código por correo y fijar la contraseña nueva con él.
class SendPasswordScreen extends StatefulWidget {
  const SendPasswordScreen({super.key});

  @override
  State<SendPasswordScreen> createState() => _SendPasswordScreenState();
}

class _SendPasswordScreenState extends State<SendPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _resetFormKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _codeController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmNewPasswordController = TextEditingController();

  bool _isLoading = false;
  bool _showNewPassword = false;
  bool _showConfirmNewPassword = false;

  /// Paso 2: introducir el código y la contraseña nueva.
  bool _codeStep = false;

  /// Correo al que se acaba de enviar el código; null si el usuario llega al
  /// paso 2 con un código que ya tenía.
  String? _sentTo;

  Future<void> _handleSendEmail() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final authProvider = context.read<AuthProvider>();
      final result = await authProvider.sendPasswordResetEmail(_emailController.text.trim());

      if (mounted) {
        if (result['success']) {
          setState(() {
            _codeStep = true;
            _sentTo = _emailController.text.trim();
          });
          AppHelpers.showSuccessSnackBar(
            context,
            context.l10n.sendPasswordSuccessAlert,
          );
        } else {
          AppHelpers.showErrorSnackBar(
            context,
            apiErrorMessage(context, result['code'] as String?) ??
                result['message'] as String,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        AppHelpers.showErrorSnackBar(context, context.l10n.sendPasswordError);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _backToRequest() {
    setState(() {
      _codeStep = false;
      _sentTo = null;
    });
  }

  Future<void> _handleResetPassword() async {
    if (!_resetFormKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final authProvider = context.read<AuthProvider>();
      final result = await authProvider.resetPassword(
        token: _codeController.text,
        newPassword: _newPasswordController.text,
      );

      if (mounted) {
        if (result['success']) {
          AppHelpers.showSuccessSnackBar(
            context,
            context.l10n.sendPasswordResetSuccess,
          );
          NavigationService.pop();
        } else {
          final code = result['code'] as String?;
          AppHelpers.showErrorSnackBar(
            context,
            apiErrorMessage(context, code) ??
                (code == RepositoryErrorCodes.invalidCredentials
                    ? context.l10n.sendPasswordCodeInvalid
                    : result['message'] as String),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        AppHelpers.showErrorSnackBar(context, context.l10n.changePasswordError);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _codeController.dispose();
    _newPasswordController.dispose();
    _confirmNewPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: AppColors.loginGradient,
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              children: [
                // Header
                Row(
                  children: [
                    IconButton(
                      onPressed: () => NavigationService.pop(),
                      icon: Icon(PlatformIcons.chevronLeft),
                      color: AppColors.primary,
                    ),
                    Expanded(
                      child: Text(
                        context.l10n.sendPasswordTitle,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(width: 48), // Balance for back button
                  ],
                ),
                
                const SizedBox(height: AppSpacing.xl),
                
                Expanded(
                  child: _codeStep ? _buildResetView() : _buildEmailFormView(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmailFormView() {
    return SingleChildScrollView(
      child: Column(
        children: [
          // Instructions
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: Colors.blue.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppDimensions.borderRadius),
              border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Icon(PlatformIcons.info, color: Colors.blue),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    context.l10n.sendPasswordInstructions,
                    style: const TextStyle(
                      color: Colors.blue,
                    ),
                  ),
                ),
              ],
            ),
          ),
          
          const SizedBox(height: AppSpacing.xl),
          
          Form(
            key: _formKey,
            child: Column(
              children: [
                // Email Field
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: context.l10n.sendPasswordEmailLabel,
                    prefixIcon: Icon(PlatformIcons.mail),
                    hintText: context.l10n.sendPasswordEmailHint,
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return context.l10n.sendPasswordEmailRequired;
                    }
                    if (!AppHelpers.isValidEmail(value)) {
                      return context.l10n.sendPasswordEmailInvalid;
                    }
                    return null;
                  },
                ),
                
                const SizedBox(height: AppSpacing.xl),
                
                // Buttons
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _isLoading ? null : () => NavigationService.pop(),
                        child: Text(context.l10n.sendPasswordCancelButton),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _handleSendEmail,
                        child: _isLoading
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                ),
                              )
                            : Text(context.l10n.sendPasswordSubmitButton),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: AppSpacing.md),

                TextButton(
                  onPressed: _isLoading
                      ? null
                      : () => setState(() => _codeStep = true),
                  child: Text(context.l10n.sendPasswordHaveCodeButton),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResetView() {
    final sentTo = _sentTo;

    return SingleChildScrollView(
      child: Column(
        children: [
          if (sentTo != null) ...[
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppDimensions.borderRadius),
                border: Border.all(color: Colors.green.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle, color: Colors.green),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      context.l10n.sendPasswordSuccessAlert,
                      style: const TextStyle(
                        color: Colors.green,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              context.l10n.sendPasswordConfirmationMessage,
              style: const TextStyle(fontSize: 16),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              sentTo,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.lg),
          ],

          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: Colors.grey.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppDimensions.borderRadius),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.sendPasswordAdditionalTitle,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(context.l10n.sendPasswordTip1),
                Text(context.l10n.sendPasswordTip2),
                Text(context.l10n.sendPasswordTip3),
                Text(context.l10n.sendPasswordTip4),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.lg),

          Form(
            key: _resetFormKey,
            child: Column(
              children: [
                TextFormField(
                  controller: _codeController,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: context.l10n.sendPasswordCodeLabel,
                    prefixIcon: const Icon(Icons.pin),
                    hintText: context.l10n.sendPasswordCodeHint,
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return context.l10n.sendPasswordCodeRequired;
                    }
                    return null;
                  },
                ),

                const SizedBox(height: AppSpacing.md),

                TextFormField(
                  controller: _newPasswordController,
                  obscureText: !_showNewPassword,
                  decoration: InputDecoration(
                    labelText: context.l10n.changePasswordNewLabel,
                    prefixIcon: const Icon(Icons.vpn_key),
                    hintText: context.l10n.changePasswordNewHint,
                    suffixIcon: IconButton(
                      onPressed: () {
                        setState(() => _showNewPassword = !_showNewPassword);
                      },
                      icon: Icon(
                        _showNewPassword ? Icons.visibility_off : Icons.visibility,
                      ),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return context.l10n.changePasswordNewRequired;
                    }
                    if (value.length < AppConstants.minPasswordLength) {
                      return context.l10n.changePasswordTooShort(AppConstants.minPasswordLength);
                    }
                    return null;
                  },
                ),

                const SizedBox(height: AppSpacing.md),

                TextFormField(
                  controller: _confirmNewPasswordController,
                  obscureText: !_showConfirmNewPassword,
                  decoration: InputDecoration(
                    labelText: context.l10n.changePasswordConfirmNewLabel,
                    prefixIcon: const Icon(Icons.vpn_key),
                    hintText: context.l10n.changePasswordConfirmNewHint,
                    suffixIcon: IconButton(
                      onPressed: () {
                        setState(() => _showConfirmNewPassword = !_showConfirmNewPassword);
                      },
                      icon: Icon(
                        _showConfirmNewPassword ? Icons.visibility_off : Icons.visibility,
                      ),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return context.l10n.changePasswordConfirmNewRequired;
                    }
                    if (value != _newPasswordController.text) {
                      return context.l10n.changePasswordMismatch;
                    }
                    return null;
                  },
                ),

                const SizedBox(height: AppSpacing.xl),

                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _isLoading ? null : _backToRequest,
                        child: Text(
                          sentTo != null
                              ? context.l10n.sendPasswordSendAgainButton
                              : context.l10n.sendPasswordRequestCodeButton,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _handleResetPassword,
                        child: _isLoading
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                ),
                              )
                            : Text(context.l10n.changePasswordSubmitButton),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: AppSpacing.md),

                TextButton(
                  onPressed: _isLoading ? null : () => NavigationService.pop(),
                  child: Text(context.l10n.sendPasswordBackToLoginButton),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
