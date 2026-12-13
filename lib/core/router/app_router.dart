import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/admin/screens/admin_screens.dart';
import '../../features/auth/screens/auth_screens.dart';
import '../../features/auth/viewmodels/auth_view_model.dart';
import '../../features/chat/screens/chat_screens.dart';
import '../../features/customer/screens/customer_account_screens.dart';
import '../../features/customer/screens/customer_browse_screens.dart';
import '../../features/customer/screens/customer_order_screens.dart';
import '../../features/customer/screens/rewards_screen.dart';
import '../../features/seller/screens/seller_earnings_screen.dart';
import '../../features/rider/rider_screens.dart';
import '../../features/seller/screens/seller_riders.dart';
import '../../features/notifications/notifications_screen.dart';
import '../../features/seller/screens/seller_main_screens.dart';
import '../../features/seller/screens/seller_onboarding_screens.dart';
import '../../features/seller/screens/seller_store_screens.dart';
import '../widgets/brand_widgets.dart';
import '../widgets/map_widgets.dart';
import '../widgets/role_shell.dart';

const _customerNav = [
  NavDestinationInfo(Icons.home_outlined, 'Home', Icons.home),
  NavDestinationInfo(Icons.search, 'Search'),
  NavDestinationInfo(Icons.receipt_long_outlined, 'Orders', Icons.receipt_long),
  NavDestinationInfo(Icons.favorite_border, 'Favourites', Icons.favorite),
  NavDestinationInfo(Icons.person_outline, 'Profile', Icons.person),
];
const _sellerNav = [
  NavDestinationInfo(Icons.dashboard_outlined, 'Dashboard', Icons.dashboard),
  NavDestinationInfo(Icons.receipt_long_outlined, 'Orders', Icons.receipt_long),
  NavDestinationInfo(Icons.inventory_2_outlined, 'Menu', Icons.inventory_2),
  NavDestinationInfo(Icons.chat_bubble_outline, 'Messages', Icons.chat_bubble),
  NavDestinationInfo(Icons.person_outline, 'Profile', Icons.person),
];
const _adminNav = [
  NavDestinationInfo(Icons.dashboard_outlined, 'Dashboard', Icons.dashboard),
  NavDestinationInfo(Icons.storefront_outlined, 'Sellers', Icons.storefront),
  NavDestinationInfo(Icons.receipt_long_outlined, 'Orders', Icons.receipt_long),
  NavDestinationInfo(Icons.percent, 'Commission'),
  NavDestinationInfo(Icons.more_horiz, 'More'),
];

/// All screens and their addresses live here. The `redirect` function decides who may open what
/// (the database enforces the same rules again with Row Level Security).
GoRouter createRouter(AuthViewModel auth) {
  const publicRoutes = ['/splash', '/login', '/register', '/forgot', '/admin-login', '/reset-password'];
  const shared = ['/notifications', '/chat', '/map-picker'];

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: auth,
    redirect: (context, state) {
      final location = state.matchedLocation;
      final isPublic = publicRoutes.contains(location);

      // Someone who opened the password-reset email link must choose a new password first.
      if (auth.recovering) return location == '/reset-password' ? null : '/reset-password';
      // The splash screen is only shown while the saved login is being restored.
      if (location == '/splash') {
        if (auth.isRestoring) return null;
        return auth.isLoggedIn ? auth.homeRoute : '/login';
      }
      if (!auth.isLoggedIn) return isPublic ? null : '/login';
      if (isPublic) return auth.homeRoute;

      final isShared = shared.any(location.startsWith);
      switch (auth.role) {
        case UserRole.admin:
          return (location.startsWith('/admin') || isShared) ? null : auth.homeRoute;
        case UserRole.seller:
          if (isShared && auth.sellerApproved) return null;
          if (!location.startsWith('/seller')) return auth.homeRoute;
          if (auth.seller == null) return location == '/seller/apply' ? null : '/seller/apply';
          if (!auth.sellerApproved) {
            final allowed = location == '/seller/status' || (location == '/seller/apply' && auth.seller!.status.db == 'rejected');
            return allowed ? null : '/seller/status';
          }
          return (location == '/seller/apply' || location == '/seller/status') ? '/seller/dashboard' : null;
        case UserRole.rider:
          return (location == '/rider' || location.startsWith('/rider/') || location.startsWith('/notifications')) ? null : auth.homeRoute;
        case UserRole.customer:
          return (location.startsWith('/seller') || location.startsWith('/admin') || location == '/rider' || location.startsWith('/rider/')) ? auth.homeRoute : null;
      }
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/admin-login', builder: (_, _) => const LoginScreen(admin: true)),
      GoRoute(path: '/register', builder: (_, state) => RegisterScreen(startAsSeller: state.uri.queryParameters['seller'] == '1')),
      GoRoute(path: '/forgot', builder: (_, _) => const ForgotPasswordScreen()),
      GoRoute(path: '/reset-password', builder: (_, _) => const ResetPasswordScreen()),

      // ---------------- shared ----------------
      GoRoute(path: '/notifications', builder: (_, _) => const NotificationsScreen()),
      GoRoute(
        path: '/chat/:id',
        builder: (_, state) => ChatScreen(conversationId: state.pathParameters['id']!, title: state.uri.queryParameters['title'] ?? 'Chat', subtitle: state.uri.queryParameters['sub'] ?? ''),
      ),

      GoRoute(path: '/rider', builder: (_, _) => const RiderHomeScreen()),
      GoRoute(path: '/rider/order/:id', builder: (_, state) => RiderDeliveryScreen(orderId: state.pathParameters['id']!)),

      GoRoute(path: '/map-picker', builder: (_, state) => MapPickerScreen(initial: state.extra as LatLng?, title: state.uri.queryParameters['title'] ?? 'Choose location')),

      // ---------------- customer ----------------
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => RoleShell(navigationShell: shell, items: _customerNav),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/home', builder: (_, _) => const HomeScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/search', builder: (_, _) => const SearchScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/orders', builder: (_, _) => const OrdersScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/favourites', builder: (_, _) => const FavouritesScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen())]),
        ],
      ),
      GoRoute(path: '/category/:id', builder: (_, s) => CategoryScreen(categoryId: s.pathParameters['id']!)),
      GoRoute(path: '/seller-shop/:id', builder: (_, s) => SellerShopScreen(sellerId: s.pathParameters['id']!)),
      GoRoute(path: '/food/:id', builder: (_, s) => FoodScreen(foodId: s.pathParameters['id']!)),
      GoRoute(path: '/cart', builder: (_, _) => const CartScreen()),
      GoRoute(path: '/checkout', builder: (_, _) => const CheckoutScreen()),
      GoRoute(path: '/order-placed/:id', builder: (_, s) => OrderPlacedScreen(orderId: s.pathParameters['id']!, number: s.uri.queryParameters['no'] ?? '')),
      GoRoute(path: '/order/:id', builder: (_, s) => OrderDetailsScreen(orderId: s.pathParameters['id']!)),
      GoRoute(path: '/review/:id', builder: (_, s) => ReviewScreen(orderId: s.pathParameters['id']!)),
      GoRoute(path: '/profile/edit', builder: (_, _) => const EditProfileScreen()),
      GoRoute(path: '/addresses', builder: (_, _) => const AddressesScreen()),
      GoRoute(path: '/rewards', builder: (_, _) => const RewardsScreen()),
      GoRoute(path: '/address/new', builder: (_, _) => const AddressFormScreen()),
      GoRoute(path: '/address/:id', builder: (_, s) => AddressFormScreen(addressId: s.pathParameters['id'])),

      // ---------------- seller ----------------
      GoRoute(path: '/seller/apply', builder: (_, _) => const SellerApplyScreen()),
      GoRoute(path: '/seller/status', builder: (_, _) => const SellerStatusScreen()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => RoleShell(navigationShell: shell, items: _sellerNav),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/seller/dashboard', builder: (_, _) => const SellerDashboardScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/seller/orders', builder: (_, _) => const SellerOrdersScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/seller/menu', builder: (_, _) => const SellerMenuScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/seller/messages', builder: (_, _) => const SellerMessagesTab())]),
          StatefulShellBranch(routes: [GoRoute(path: '/seller/profile', builder: (_, _) => const SellerProfileScreen())]),
        ],
      ),
      GoRoute(path: '/seller/order/:id', builder: (_, s) => SellerOrderDetailsScreen(orderId: s.pathParameters['id']!)),
      GoRoute(path: '/seller/food/new', builder: (_, _) => const FoodEditScreen()),
      GoRoute(path: '/seller/food/:id', builder: (_, s) => FoodEditScreen(foodId: s.pathParameters['id'])),
      GoRoute(path: '/seller/delivery', builder: (_, _) => const DeliverySettingsScreen()),
      GoRoute(path: '/seller/business', builder: (_, _) => const BusinessProfileScreen()),
      GoRoute(path: '/seller/commission', builder: (_, _) => const SellerCommissionScreen()),
      GoRoute(path: '/seller/reviews', builder: (_, _) => const SellerReviewsScreen()),
      GoRoute(path: '/seller/earnings', builder: (_, _) => const SellerEarningsScreen()),
      GoRoute(path: '/seller/riders', builder: (_, _) => const SellerRidersScreen()),

      // ---------------- admin ----------------
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => RoleShell(navigationShell: shell, items: _adminNav),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/admin/dashboard', builder: (_, _) => const AdminDashboardScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/admin/sellers', builder: (_, _) => const AdminSellersScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/admin/orders', builder: (_, _) => const AdminOrdersScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/admin/commission', builder: (_, _) => const AdminCommissionScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/admin/more', builder: (_, _) => const AdminMoreScreen())]),
        ],
      ),
      GoRoute(path: '/admin/seller/:id', builder: (_, s) => AdminSellerScreen(sellerId: s.pathParameters['id']!)),
      GoRoute(path: '/admin/customers', builder: (_, _) => const AdminCustomersScreen()),
      GoRoute(path: '/admin/categories', builder: (_, _) => const AdminCategoriesScreen()),
      GoRoute(path: '/admin/reports', builder: (_, _) => const AdminReportsScreen()),
      GoRoute(path: '/admin/reviews', builder: (_, _) => const AdminReviewsScreen()),
      GoRoute(path: '/admin/promos', builder: (_, _) => const AdminPromosScreen()),
      GoRoute(path: '/admin/settings', builder: (_, _) => const AdminSettingsScreen()),
      GoRoute(path: '/admin/settle/:id', builder: (_, s) => RecordSettlementScreen(sellerId: s.pathParameters['id']!)),
    ],
  );
}
