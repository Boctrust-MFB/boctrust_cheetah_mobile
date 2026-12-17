import 'dart:math' as math;
import 'dart:async';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter/services.dart';
import 'package:iconsax_plus/iconsax_plus.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../app/app_router.dart';
import '../../app/feature_capability.dart';
import '../../app/response_handler.dart';
import '../../app/security/security_catalog.dart';
import '../../app/security/security_gates.dart';
import '../../app/services.dart';
import '../../app/theme.dart';
import '../../app/theme_controller.dart';
import '../../utils/utils.dart';
import '../home/model/home_flow_summary.dart';
import '../account/provider/user_providers.dart';
import '../send/model/transaction_models.dart';
import '../kyc/screens/kyc_screens.dart';
import '../home/screens/home_screen.dart';
import '../account/screens/account_screens.dart';
import '../account/screens/transaction_limits_screen.dart';
import '../core_banking/screens/account_freeze_screen.dart';
import '../core_banking/screens/bank_account_detail_screen.dart';
import '../core_banking/screens/beneficiaries_screen.dart';
import '../notifications/screens/notifications_screen.dart';
import '../legal/screens/legal_document_screen.dart';
import 'flow_page.dart';
import '../payments/screens/payments_screens.dart';
import '../send/screens/send_screens.dart';
import '../savings/screens/savings_screens.dart';
import '../savings/screens/interest_history_screen.dart';
import '../onboarding/screens/login_screens.dart';
import '../onboarding/screens/recovery_screens.dart';
import '../onboarding/screens/signup_screens.dart';
import '../onboarding/screens/startup_screens.dart';
import '../onboarding/provider/auth_session_provider.dart';
import '../onboarding/provider/test_otp_provider.dart';

part 'route_definitions.dart';
part 'section_shell.dart';

part '../component/branding.dart';

part '../component/app_scaffold.dart';
part '../component/responsive_layout.dart';
part '../component/app_action_sheet.dart';

part '../component/buttons.dart';

part '../component/cards.dart';

part '../component/animated_icon.dart';
part '../component/forms.dart';

part '../component/kyc_widgets.dart';

part '../component/list_tiles.dart';
part '../component/squash_switch.dart';

part '../component/money_widgets.dart';
part '../component/origin_menu.dart';

part '../component/payment_widgets.dart';

part '../component/savings_widgets.dart';

part '../component/misc_widgets.dart';
part '../component/profile_photo_viewer.dart';

part '../component/api_state_widgets.dart';
part '../component/shimmer_widgets.dart';
part '../component/skeleton_handoff.dart';
part '../component/staged_focus.dart';
part '../component/success_pulse.dart';
part '../component/surface_styles.dart';

part '../component/private_route_gate.dart';

part '../component/flow_widgets.dart';

part '../component/transaction_widgets.dart';
part '../component/unavailable_feature_screen.dart';

part '../savings/screens/savings_access_gate.dart';
