import 'package:home_crave/core/i18n/language.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/admin/viewmodels/admin_view_model.dart';
import 'features/auth/viewmodels/auth_view_model.dart';
import 'features/chat/viewmodels/chat_view_models.dart';
import 'features/customer/viewmodels/customer_view_models.dart';
import 'features/notifications/notifications_view_model.dart';
import 'features/seller/viewmodels/seller_view_models.dart';

/// Root of the app: creates the view models (they follow the signed-in user) and the router.
class HomeCraveApp extends StatelessWidget {
  const HomeCraveApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthViewModel()),
        ChangeNotifierProxyProvider<AuthViewModel, NotificationsViewModel>(
          lazy: false,
          create: (_) => NotificationsViewModel(),
          update: (_, auth, vm) => vm!..bindUser(auth.userId),
        ),
        ChangeNotifierProxyProvider<AuthViewModel, CatalogViewModel>(
          lazy: false,
          create: (_) => CatalogViewModel(),
          update: (_, auth, vm) => vm!..bindUser(auth.userId, isCustomer: auth.isCustomer),
        ),
        ChangeNotifierProxyProvider<AuthViewModel, CartViewModel>(
          lazy: false,
          create: (_) => CartViewModel(),
          update: (_, auth, vm) => vm!..bindUser(auth.userId),
        ),
        ChangeNotifierProxyProvider<AuthViewModel, CustomerOrdersViewModel>(
          lazy: false,
          create: (_) => CustomerOrdersViewModel(),
          update: (_, auth, vm) => vm!..bindUser(auth.userId, isCustomer: auth.isCustomer),
        ),
        ChangeNotifierProxyProvider<AuthViewModel, AddressesViewModel>(
          lazy: false,
          create: (_) => AddressesViewModel(),
          update: (_, auth, vm) => vm!..bindUser(auth.userId, isCustomer: auth.isCustomer),
        ),
        ChangeNotifierProxyProvider<AuthViewModel, SellerStoreViewModel>(
          lazy: false,
          create: (_) => SellerStoreViewModel(),
          update: (_, auth, vm) => vm!..bindSeller(auth.sellerApproved ? auth.seller?.id : null),
        ),
        ChangeNotifierProxyProvider<AuthViewModel, SellerOrdersViewModel>(
          lazy: false,
          create: (_) => SellerOrdersViewModel(),
          update: (_, auth, vm) => vm!..bindSeller(auth.sellerApproved ? auth.seller?.id : null),
        ),
        ChangeNotifierProxyProvider<AuthViewModel, ConversationsViewModel>(
          lazy: false,
          create: (_) => ConversationsViewModel(),
          update: (_, auth, vm) => vm!..bindUser(auth.sellerApproved ? auth.userId : null, isSeller: true),
        ),
        ChangeNotifierProxyProvider<AuthViewModel, AdminViewModel>(
          lazy: false,
          create: (_) => AdminViewModel(),
          update: (_, auth, vm) => vm!..bindUser(auth.userId, isAdmin: auth.isAdmin),
        ),
      ],
      child: const _AppView(),
    );
  }
}

class _AppView extends StatefulWidget {
  const _AppView();

  @override
  State<_AppView> createState() => _AppViewState();
}

class _AppViewState extends State<_AppView> {
  late final _router = createRouter(context.read<AuthViewModel>());

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Language.instance,
      builder: (context, _) => MaterialApp.router(
        debugShowCheckedModeBanner: false,
        title: 'HomeCrave',
        theme: AppTheme.light,
        routerConfig: _router,
        // Urdu reads right to left. The key rebuilds the screens when the language changes.
        builder: (context, child) => Directionality(
          textDirection: Language.instance.isUrdu ? TextDirection.rtl : TextDirection.ltr,
          child: KeyedSubtree(key: ValueKey(Language.instance.isUrdu), child: child!),
        ),
      ),
    );
  }
}
