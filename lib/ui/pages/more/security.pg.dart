import 'package:bigpay/ui/theme/app_theme.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'package:bigpay/blocs/process/process_bloc.dart';
import 'package:bigpay/data/models/auth_data/activity.dart';
import 'package:bigpay/data/models/auth_data/activity_datum.dart';
import 'package:bigpay/data/models/general_flow/general_flow_category.dart';
import 'package:bigpay/data/models/general_flow/general_flow_form.dart';
import 'package:bigpay/data/models/general_flow/general_flow_form_data.dart';
import 'package:bigpay/models/actions/security/verify_pin_action.dart';
import 'package:bigpay/models/actions/services/get_service_categories_action.dart';
import 'package:bigpay/models/actions/services/get_service_form_data_action.dart';
import 'package:bigpay/l10n/app_localizations.dart';
import 'package:bigpay/routes/app_router.dart';
import 'package:bigpay/ui/components/process_builder.dart';
import 'package:bigpay/ui/components/skeleton/variants.dart';
import 'package:bigpay/ui/layouts/main.lo.dart';
import 'package:bigpay/ui/pages/more/more.pg.dart';
import 'package:bigpay/ui/pages/process_flow/service_form.pg.dart';
import 'package:bigpay/utils/app_state.util.dart';
import 'package:bigpay/utils/authentication.util.dart';
import 'package:bigpay/utils/biometric.util.dart';
import 'package:bigpay/utils/message.util.dart';

class SecurityPage extends StatefulWidget {
  const SecurityPage({super.key});
  static PageRouteDefinition route = PageRouteDefinition(
    path: '/more/security',
  );

  @override
  State<SecurityPage> createState() => _SecurityPageState();
}

class _SecurityPageState extends State<SecurityPage> {
  /// The fixed security activity — the same one umb's security page loads its
  /// forms (change PIN, password, secure phrase, …) from.
  static const _securityActivityId = 'B534D7FC-5365-4CBE-9CB2-D2AE36C2C173';

  /// Loads the security category's forms.
  ExecuteProcessEvent? _categoriesEvent;

  /// The in-flight fetch of a tapped form, correlated to navigate to the form.
  ExecuteProcessEvent? _formEvent;

  GeneralFlowCategory? _category;

  // Biometric settings.
  bool _loginEnabled = false;
  bool _transactionEnabled = false;
  ExecuteProcessEvent? _loginPinEvent;
  ExecuteProcessEvent? _transactionPinEvent;

  /// The PIN captured from the prompt and whether the pending toggle is turning
  /// the setting on — read once the backend verifies the PIN.
  String? _pendingPin;
  bool _pendingEnable = false;

  @override
  void initState() {
    super.initState();
    _loadCategories();
    _loadBiometricSettings();
  }

  Future<void> _loadBiometricSettings() async {
    final login = await BiometricUtil.isLoginEnabled;
    final transaction = await BiometricUtil.isTransactionEnabled;
    if (!mounted) return;
    setState(() {
      _loginEnabled = login;
      _transactionEnabled = transaction;
    });
  }

  void _loadCategories() {
    _categoriesEvent = context.dispatchProcess(
      saveActionResponse: true,
      returnSavedResponse: true,
      GetServiceCategoriesAction(
        endpointFunc: () => '/FBLOnline/categories/$_securityActivityId',
      ),
    );
  }

  /// Pull-to-refresh: re-loads the security forms and re-reads the on-device
  /// biometric settings, holding the spinner until the forms land.
  Future<void> _onRefresh() async {
    setState(_loadCategories);
    _loadBiometricSettings();
    await context.awaitProcess(_categoriesEvent);
  }

  // --- Security forms -------------------------------------------------------

  /// Fetches a tapped security form and jumps to it — the same direct-to-form
  /// path used by the dashboard's most-used services.
  void _openForm(GeneralFlowForm form) {
    _formEvent = context.dispatchProcess(
      saveActionResponse: true,
      returnSavedResponse: true,
      GetServiceFormDataAction(
        payload: GetServiceFormDataActionPayload(
          formId: form.formId,
          insId: form.formId,
        ),
        endpointFunc: () =>
            GetServiceFormDataAction.endpointFor(form.activityType),
      ),
    );
  }

  void _handleFormData(BuildContext context, ProcessSnapshot snapshot) {
    if (snapshot.isLoading && !snapshot.isSilent && !snapshot.isCached) {
      MessageUtil.displayLoading(context);
      return;
    } else if (!snapshot.isSilent && !snapshot.isCached) {
      MessageUtil.close(context);
    }

    if (snapshot.hasData && !(snapshot.isSilent && !snapshot.isCached)) {
      final formData = snapshot.data as GeneralFlowFormData?;
      // Checked on whichever result is shown first — cached or
      // network — so an empty cached form can't slip through.
      if (formData?.fieldsDatum?.isEmpty ?? true) {
        final l10n = AppLocalizations.of(context)!;
        MessageUtil.displayErrorDialog(
          context,
          title: l10n.commonServiceUnavailableTitle,
          message: l10n.commonServiceUnavailableMessage,
        );
        return;
      }

      AppRouter.router.push(
        ServiceFormPage.route.path,
        extra: {
          'activityDatum': ActivityDatum(
            activity: Activity(activityId: _securityActivityId),
          ),
          'category': _category ?? const GeneralFlowCategory(),
          'formData': formData,
        },
      );
      return;
    }

    if (snapshot.hasError) {
      MessageUtil.displayErrorDialog(
        context,
        message: snapshot.error!.message,
      );
    }
  }

  // --- Biometric toggles ----------------------------------------------------

  /// Turning a biometric setting on first confirms the device biometric, then
  /// captures and verifies the PIN (stored for later replay). Turning it off
  /// just re-verifies the PIN.
  Future<void> _toggle({required bool isLogin, required bool enabling}) async {
    if (enabling) {
      final result = await BiometricUtil.authenticate(
        AppLocalizations.of(context)!.securityConfirmBiometricAccess,
      );
      if (!mounted) return;

      // Only block when the device genuinely has no biometrics enrolled — a
      // cancel/mismatch just aborts silently.
      if (result == BiometricResult.unavailable) {
        final l10n = AppLocalizations.of(context)!;
        MessageUtil.displayErrorDialog(
          context,
          title: l10n.securityBiometricsUnavailableTitle,
          message: l10n.securityBiometricsUnavailableMessage,
        );
        return;
      }
      if (result != BiometricResult.success) return;
    }

    _pendingEnable = enabling;
    final l10n = AppLocalizations.of(context)!;
    AuthenticationUtil.pin(
      data: {
        'fieldLength': 6,
        'tooltip': l10n.securityEnterPinTooltip,
        'description': l10n.securityConfirmPinDescription,
      },
      onSuccess: (pin) {
        // PinAuthenticator already dismisses its own dialog before calling
        // this back.
        _pendingPin = pin;
        final event = context.dispatchProcess(
          VerifyPinAction(payload: VerifyPinActionPayload(pin: pin)),
        );
        setState(() {
          if (isLogin) {
            _loginPinEvent = event;
          } else {
            _transactionPinEvent = event;
          }
        });
      },
    );
  }

  void _onPinVerified(
    BuildContext context,
    ProcessSnapshot<bool> snapshot, {
    required bool isLogin,
  }) {
    if (snapshot.isLoading) {
      MessageUtil.displayLoading(context);
      return;
    }
    MessageUtil.close(context);

    if (snapshot.isSuccessful) {
      final enable = _pendingEnable;
      final pin = _pendingPin;
      _pendingPin = null;
      _persistBiometric(isLogin: isLogin, enable: enable, pin: pin);
      return;
    }

    if (snapshot.hasError) {
      _pendingPin = null;
      MessageUtil.displayErrorDialog(
        context,
        message: snapshot.error!.message,
      );
    }
  }

  Future<void> _persistBiometric({
    required bool isLogin,
    required bool enable,
    required String? pin,
  }) async {
    if (isLogin) {
      await BiometricUtil.setLoginEnabled(enable);
      if (enable) {
        // Seed the gated store from the password captured at sign-in this
        // session, so biometric sign-in works immediately instead of only
        // after another password login.
        final pending = AppState.pendingLoginPassword;
        if (pending != null && pending.isNotEmpty) {
          await BiometricUtil.saveLoginPassword(pending);
          AppState.pendingLoginPassword = null;
        }
      } else {
        await BiometricUtil.saveLoginPassword('');
        AppState.pendingLoginPassword = null;
      }
    } else {
      await BiometricUtil.setTransactionEnabled(enable);
      if (enable && pin != null) {
        await BiometricUtil.savePin(pin);
      } else if (!enable) {
        await BiometricUtil.savePin('');
      }
    }

    if (!mounted) return;
    setState(() {
      if (isLogin) {
        _loginEnabled = enable;
      } else {
        _transactionEnabled = enable;
      }
    });
  }

  // --- Build ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return MultiProcessListener(
      listeners: [
        ProcessListenerConfig<GeneralFlowFormData>(
          event: () => _formEvent,
          listener: _handleFormData,
        ),
        ProcessListenerConfig<bool>(
          event: () => _loginPinEvent,
          listener: (context, snapshot) =>
              _onPinVerified(context, snapshot, isLogin: true),
        ),
        ProcessListenerConfig<bool>(
          event: () => _transactionPinEvent,
          listener: (context, snapshot) =>
              _onPinVerified(context, snapshot, isLogin: false),
        ),
      ],
      child: MainLayout(
        bottomSize: 60,
        title: AppLocalizations.of(context)!.securityTitle,
        onRefresh: _onRefresh,
        child: ProcessConsumer<GeneralFlowCategory>(
          event: () => _categoriesEvent,
          listener: (context, snapshot) {
            if (snapshot.hasData) {
              setState(() => _category = snapshot.data);
            }
          },
          builder: (context, snapshot) {
            final forms = _category?.forms ?? const [];
            // Skeleton until the category has loaded (covers the cache-read
            // window too), so an empty state never flashes over cached data.
            final loading = _category == null;

            return Column(
              children: [
                if (loading)
                  const Padding(
                    padding: .symmetric(vertical: 30),
                    child: ListItemSkeleton(),
                  )
                else
                  for (final form in forms) _buildFormItem(form),
                _biometricSwitch(
                  title: AppLocalizations.of(
                    context,
                  )!.securitySignInWithBiometrics,
                  value: _loginEnabled,
                  onChanged: (value) => _toggle(isLogin: true, enabling: value),
                ),
                _biometricSwitch(
                  title: AppLocalizations.of(
                    context,
                  )!.securityTransactWithBiometrics,
                  value: _transactionEnabled,
                  onChanged: (value) =>
                      _toggle(isLogin: false, enabling: value),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildFormItem(GeneralFlowForm form) {
    return ProfileItem(
      onPressed: () => _openForm(form),
      title: form.formName ?? '',
      icon: Icons.fingerprint,
      iconUrl:
          '${AppState.currentUser?.imageBaseUrl}${AppState.currentUser?.imageDirectory}/${form.icon}',
    );
  }

  Widget _biometricSwitch({
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return ProfileItem(
      title: title,
      icon: Icons.fingerprint,
      trailing: CupertinoSwitch(
        value: value,
        onChanged: onChanged,
        activeTrackColor: context.accentGreen,
      ),
    );
  }
}
