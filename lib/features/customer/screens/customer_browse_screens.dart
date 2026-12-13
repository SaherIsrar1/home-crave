import 'package:home_crave/core/i18n/language.dart';
import 'package:go_router/go_router.dart';
import 'package:home_crave/core/i18n/tr_text.dart';
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/media.dart';
import '../../../core/utils/geo.dart';
import '../../../core/widgets/map_widgets.dart';
import '../../../core/widgets/location_header.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../../core/widgets/small_widgets.dart';
import '../../common/models/models.dart';
import '../../common/report_dialog.dart';
import '../../notifications/notifications_view_model.dart';
import '../viewmodels/customer_view_models.dart';

/// Adds food to the cart. If the cart holds another seller's food, asks before replacing it.
Future<void> addToCart(BuildContext context, FoodItem f, {int qty = 1}) async {
  final cart = context.read<CartViewModel>();
  final messenger = ScaffoldMessenger.of(context);
  final left = context.read<CatalogViewModel>().leftOf(f);
  if (left != null && left <= 0) {
    messenger.showSnackBar(SnackBar(content: Text('${f.name} is sold out for today')));
    return;
  }
  if (left != null && qty + cart.quantityOf(f.id) > left) {
    messenger.showSnackBar(SnackBar(content: Text('Only $left portion(s) of ${f.name} left today')));
    return;
  }
  if (cart.add(f, qty: qty)) {
    messenger.showSnackBar(SnackBar(content: Text('${f.name} added to cart'), duration: const Duration(seconds: 1)));
    return;
  }
  final yes = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Start a new cart?'),
      content: Text('Your cart has food from ${cart.sellerName}. You can only order from one home chef at a time. Clear it and add ${f.name}?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep my cart')),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Clear and add', style: TextStyle(color: AppColors.terracotta, fontWeight: FontWeight.w800))),
      ],
    ),
  );
  if (yes == true) {
    cart.clearAndAdd(f, qty: qty);
    messenger.showSnackBar(SnackBar(content: Text('${f.name} added to a new cart'), duration: const Duration(seconds: 1)));
  }
}

class _CartBar extends StatelessWidget {
  const _CartBar();

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartViewModel>();
    if (cart.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Material(
        color: AppColors.terracotta,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => context.push('/cart'),
          child: Container(
            height: 58,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Container(width: 28, height: 28, alignment: Alignment.center, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle), child: Text('${cart.count}', style: const TextStyle(color: AppColors.terracotta, fontWeight: FontWeight.w800))),
              const SizedBox(width: 12),
              const Expanded(child: Text('View cart', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16))),
              Text(rs(cart.subtotal), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
            ]),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ shared cards

class FoodGridCard extends StatelessWidget {
  final FoodItem food;
  final double width;
  const FoodGridCard({super.key, required this.food, this.width = 160});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: AppCard(
        padding: const EdgeInsets.all(8),
        onTap: () => context.push('/food/${food.id}'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FoodPhoto(path: food.imagePath, height: 110, radius: 12),
          const SizedBox(height: 8),
          Text(food.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
          Text(food.seller?.businessName ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
          const SizedBox(height: 4),
          Row(children: [
            Expanded(child: Text(rs(food.price), style: const TextStyle(color: AppColors.terracotta, fontWeight: FontWeight.w800, fontSize: 14))),
            _LeftTag(food: food),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: () => addToCart(context, food),
              child: Container(width: 28, height: 28, decoration: const BoxDecoration(color: AppColors.terracotta, shape: BoxShape.circle), child: const Icon(Icons.add, size: 16, color: Colors.white)),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// "Sold out" or "N left" for foods that have a daily portion limit.
class _LeftTag extends StatelessWidget {
  final FoodItem food;
  const _LeftTag({required this.food});

  @override
  Widget build(BuildContext context) {
    final left = context.watch<CatalogViewModel>().leftOf(food);
    if (left == null) return const SizedBox.shrink();
    return Text(left == 0 ? 'Sold out' : '$left left', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: left == 0 ? AppColors.error : AppColors.warning));
  }
}

class FoodRowCard extends StatelessWidget {
  final FoodItem food;
  final bool showSeller;
  const FoodRowCard({super.key, required this.food, this.showSeller = true});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(10),
      onTap: () => context.push('/food/${food.id}'),
      child: Row(children: [
        FoodPhoto(path: food.imagePath, width: 84, height: 84),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(food.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            if (showSeller) Text(food.seller?.businessName ?? '', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            if ((food.seller?.ratingCount ?? 0) > 0) Row(children: [const Icon(Icons.star, size: 13, color: AppColors.warning), const SizedBox(width: 3), Text(food.seller!.rating.toStringAsFixed(1), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800))]),
            const SizedBox(height: 2),
            Row(children: [Text(rs(food.price), style: const TextStyle(color: AppColors.terracotta, fontWeight: FontWeight.w800, fontSize: 15)), const SizedBox(width: 8), _LeftTag(food: food)]),
          ]),
        ),
        GestureDetector(
          onTap: () => addToCart(context, food),
          child: Container(width: 34, height: 34, decoration: const BoxDecoration(color: AppColors.terracotta, shape: BoxShape.circle), child: const Icon(Icons.add, size: 18, color: Colors.white)),
        ),
      ]),
    );
  }
}

class SellerRowCard extends StatelessWidget {
  final SellerProfile seller;
  const SellerRowCard({super.key, required this.seller});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: () => context.push('/seller-shop/${seller.id}'),
      child: Row(children: [
        FoodPhoto(path: seller.profilePath, width: 56, height: 56, radius: 28, emoji: 'ðŸ³'),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(seller.businessName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            Text(seller.categories.isEmpty ? seller.neighbourhood : seller.categories.take(2).join(', '), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            const SizedBox(height: 4),
            Wrap(spacing: 6, children: [
              if (seller.verified) const StatusBadge('Verified', Tone.green),
              if (seller.ratingCount > 0) StatusBadge('${seller.rating.toStringAsFixed(1)} (${seller.ratingCount})', Tone.warn),
              StatusBadge(seller.openNow ? 'Open' : 'Closed', seller.openNow ? Tone.green : Tone.gray),
              if (seller.deliveryEnabled) const StatusBadge('Delivery', Tone.terra),
              if (seller.pickupEnabled) const StatusBadge('Pickup', Tone.terra),
            ]),
          ]),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ home

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cat = context.watch<CatalogViewModel>();
    final unread = context.watch<NotificationsViewModel>().unreadCount;
    final cart = context.watch<CartViewModel>();
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          color: AppColors.terracotta,
          onRefresh: cat.load,
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 16), children: [
            Row(children: [
              const Expanded(child: Align(alignment: Alignment.centerLeft, child: LocationHeader())),
              if (!cart.isEmpty) ...[RoundIconButton(icon: Icons.shopping_bag_outlined, badge: cart.count, onTap: () => context.push('/cart')), const SizedBox(width: 8)],
              RoundIconButton(icon: Icons.notifications_none, badge: unread, onTap: () => context.push('/notifications')),
            ]),
            const SizedBox(height: 14),
            const Text('What would you like\nto eat today?', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, height: 1.2)),
            const SizedBox(height: 14),
            GestureDetector(
              onTap: () => context.go('/search'),
              child: Container(
                height: 52,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(color: AppColors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
                child: const Row(children: [Icon(Icons.search, color: AppColors.muted), SizedBox(width: 10), Expanded(child: Text('Search food, chefs or categories', style: TextStyle(color: AppColors.hint))), Icon(Icons.tune, color: AppColors.terracotta)]),
              ),
            ),
            const SizedBox(height: 14),
            if (cat.promoActive)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(color: AppColors.terracotta, borderRadius: BorderRadius.circular(20)),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(cat.promoTitle, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800, height: 1.25)), const SizedBox(height: 6), Text(cat.promoText, style: const TextStyle(color: Color(0xFFFBE9E1), fontSize: 12))])),
                  Text(cat.promoEmoji, style: const TextStyle(fontSize: 60)),
                ]),
              ),
            if (cat.loading && cat.foods.isEmpty)
              const Padding(padding: EdgeInsets.only(top: 60), child: Center(child: CircularProgressIndicator(color: AppColors.terracotta)))
            else if (cat.error != null && cat.foods.isEmpty)
              Padding(padding: const EdgeInsets.only(top: 40), child: LoadingOrError(loading: false, error: cat.error, onRetry: cat.load))
            else ...[
              const SizedBox(height: 18),
              SectionHeader('Categories', action: 'See all', onAction: () => context.go('/search')),
              const SizedBox(height: 10),
              SizedBox(
                height: 104,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: cat.categories.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 14),
                  itemBuilder: (_, i) {
                    final c = cat.categories[i];
                    return GestureDetector(
                      onTap: () => context.push('/category/${c.id}'),
                      child: SizedBox(
                        width: 62,
                        child: Column(children: [
                          Container(width: 58, height: 58, alignment: Alignment.center, decoration: BoxDecoration(color: AppColors.white, shape: BoxShape.circle, border: Border.all(color: AppColors.border)), child: Text(c.emoji, style: const TextStyle(fontSize: 26))),
                          const SizedBox(height: 6),
                          Text(c.name, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                        ]),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              const SectionHeader('Popular right now'),
              const SizedBox(height: 10),
              if (cat.popular.isEmpty)
                const AppCard(child: Text('No food yet. Home chefs are getting ready - check back soon!', style: TextStyle(color: AppColors.muted)))
              else
                SizedBox(
                  height: 232,
                  child: ListView.separated(scrollDirection: Axis.horizontal, itemCount: cat.popular.length, separatorBuilder: (_, _) => const SizedBox(width: 14), itemBuilder: (_, i) => FoodGridCard(food: cat.popular[i])),
                ),
              const SizedBox(height: 18),
              const SectionHeader('Home chefs near you'),
              const SizedBox(height: 10),
              if (cat.sellers.isEmpty) const AppCard(child: Text('No home chefs have joined yet.', style: TextStyle(color: AppColors.muted))),
              for (final s in cat.sellers.take(8)) Padding(padding: const EdgeInsets.only(bottom: 10), child: SellerRowCard(seller: s)),
            ],
          ]),
        ),
      ),
      bottomNavigationBar: const _CartBar(),
    );
  }
}

// ------------------------------------------------------------------ search

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  int _tab = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cat = context.watch<CatalogViewModel>();
    final q = _controller.text.trim();
    final foods = cat.searchFood(q);
    final sellers = cat.searchSellers(q);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Search', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: tr('Search food, chefs or categories'),
                prefixIcon: const Icon(Icons.search, color: AppColors.muted),
                suffixIcon: q.isEmpty ? null : IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => setState(_controller.clear)),
              ),
            ),
            const SizedBox(height: 12),
            if (q.isEmpty)
              Expanded(
                child: ListView(children: [
                  const Text('Browse categories', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  Wrap(spacing: 10, runSpacing: 10, children: [
                    for (final c in cat.categories)
                      SizedBox(
                        width: (MediaQuery.of(context).size.width - 50) / 2,
                        child: AppCard(padding: const EdgeInsets.all(10), onTap: () => context.push('/category/${c.id}'), child: Row(children: [Text(c.emoji, style: const TextStyle(fontSize: 24)), const SizedBox(width: 10), Expanded(child: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)))])),
                      ),
                  ]),
                  const SizedBox(height: 18),
                  const Text('Popular right now', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  for (final f in cat.popular.take(5)) Padding(padding: const EdgeInsets.only(bottom: 10), child: FoodRowCard(food: f)),
                ]),
              )
            else ...[
              SegmentTabs(labels: ['Food (${foods.length})', 'Chefs (${sellers.length})'], index: _tab, onChanged: (i) => setState(() => _tab = i)),
              const SizedBox(height: 12),
              Expanded(
                child: (_tab == 0 ? foods.isEmpty : sellers.isEmpty)
                    ? EmptyState(icon: Icons.search_off, title: 'Nothing found', message: 'Try another name or category.')
                    : ListView(padding: const EdgeInsets.only(bottom: 16), children: [
                        if (_tab == 0) for (final f in foods) Padding(padding: const EdgeInsets.only(bottom: 10), child: FoodRowCard(food: f)) else for (final s in sellers) Padding(padding: const EdgeInsets.only(bottom: 10), child: SellerRowCard(seller: s)),
                      ]),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

class CategoryScreen extends StatelessWidget {
  final String categoryId;
  const CategoryScreen({super.key, required this.categoryId});

  @override
  Widget build(BuildContext context) {
    final cat = context.watch<CatalogViewModel>();
    final c = cat.categoryById(categoryId);
    final foods = cat.foodsIn(categoryId);
    return Scaffold(
      appBar: AppTopBar(c?.name ?? 'Category'),
      body: foods.isEmpty
          ? EmptyState(icon: Icons.restaurant_menu, title: 'No food here yet', message: 'No home chef has added food in this category.')
          : GridView.builder(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 14, crossAxisSpacing: 14, mainAxisExtent: 224),
              itemCount: foods.length,
              itemBuilder: (_, i) => FoodGridCard(food: foods[i], width: double.infinity),
            ),
      bottomNavigationBar: const _CartBar(),
    );
  }
}

// ------------------------------------------------------------------ storefront

class SellerShopScreen extends StatefulWidget {
  final String sellerId;
  const SellerShopScreen({super.key, required this.sellerId});

  @override
  State<SellerShopScreen> createState() => _SellerShopScreenState();
}

class _SellerShopScreenState extends State<SellerShopScreen> {
  int _cat = 0;

  @override
  Widget build(BuildContext context) {
    final cat = context.watch<CatalogViewModel>();
    final s = cat.sellerById(widget.sellerId);
    if (s == null) return Scaffold(appBar: const AppTopBar('Home chef'), body: const EmptyState(icon: Icons.storefront_outlined, title: 'Chef not found', message: 'This storefront is not available right now.'));
    final foods = cat.foodsOf(s.id);
    final cats = <FoodCategory>[];
    for (final f in foods) {
      final c = cat.categoryById(f.categoryId);
      if (c != null && !cats.contains(c)) cats.add(c);
    }
    final shown = _cat == 0 || _cat > cats.length ? foods : foods.where((f) => f.categoryId == cats[_cat - 1].id).toList();
    final fav = cat.isFav('seller', s.id);
    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverAppBar(
          expandedHeight: 190,
          pinned: true,
          backgroundColor: AppColors.cream,
          surfaceTintColor: Colors.transparent,
          leading: Padding(padding: const EdgeInsets.all(8), child: RoundIconButton(icon: Icons.arrow_back, onTap: () => context.pop())),
          actions: [
            Padding(padding: const EdgeInsets.fromLTRB(8, 8, 0, 8), child: RoundIconButton(icon: Icons.share_outlined, onTap: () => SharePlus.instance.share(ShareParams(text: 'Order homemade food from ${s.businessName} on HomeCrave (Pir Mahal)! ${s.neighbourhood.isEmpty ? '' : 'Kitchen in ${s.neighbourhood}. '}Open the HomeCrave app and search for "${s.businessName}".')))),
            Padding(padding: const EdgeInsets.all(8), child: RoundIconButton(icon: fav ? Icons.favorite : Icons.favorite_border, color: AppColors.terracotta, onTap: () => cat.toggleFav('seller', s.id))),
          ],
          flexibleSpace: FlexibleSpaceBar(background: FoodPhoto(path: s.coverPath ?? s.profilePath, height: 240, radius: 0, emoji: 'ðŸ½ï¸')),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AppCard(
                padding: const EdgeInsets.all(16),
                radius: 20,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    FoodPhoto(path: s.profilePath, width: 56, height: 56, radius: 28, emoji: 'ðŸ³'),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Row(children: [Flexible(child: Text(s.businessName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))), if (s.verified) ...[const SizedBox(width: 4), const Icon(Icons.verified, size: 18, color: AppColors.herbGreen)]]), if (s.verified) const Text('Verified kitchen', style: TextStyle(color: AppColors.herbGreen, fontSize: 11, fontWeight: FontWeight.w800)), if (s.description.isNotEmpty) Text(s.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 12))])),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    for (var i = 1; i <= 5; i++) Icon(i <= s.rating.round() ? Icons.star : Icons.star_border, size: 14, color: AppColors.warning),
                    const SizedBox(width: 6),
                    Text(s.ratingCount == 0 ? 'New' : s.rating.toStringAsFixed(1), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    if (s.ratingCount > 0) Text('  (${s.ratingCount} reviews)', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                  ]),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 6, children: [StatusBadge(s.openNow ? 'Open now' : 'Closed', s.openNow ? Tone.green : Tone.gray), if (s.deliveryEnabled) const StatusBadge('Delivery', Tone.terra), if (s.pickupEnabled) const StatusBadge('Pickup', Tone.terra)]),
                  const SizedBox(height: 10),
                  Wrap(spacing: 16, runSpacing: 4, children: [
                    _Info(Icons.schedule, s.hours),
                    if (s.deliveryEnabled) _Info(Icons.local_shipping_outlined, 'Within ${s.maxRadiusKm.toStringAsFixed(s.maxRadiusKm % 1 == 0 ? 0 : 1)} km'),
                    if (s.neighbourhood.isNotEmpty) _Info(Icons.place_outlined, s.neighbourhood),
                  ]),
                ]),
              ),
              if (s.hasLocation) ...[
                const SizedBox(height: 12),
                MiniMap(lat: s.lat!, lng: s.lng!, height: 150, label: s.businessName),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(child: Builder(builder: (context) {
                    final a = context.watch<AddressesViewModel>().defaultAddress;
                    if (a == null || !a.hasLocation) return const Text('Pin your address to see the distance', style: TextStyle(color: AppColors.muted, fontSize: 12));
                    final km = distanceKm(s.lat!, s.lng!, a.lat!, a.lng!);
                    return Text('${kmText(km)} from your ${a.label.toLowerCase()} address', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13));
                  })),
                  AppButton(label: 'Directions', small: true, kind: AppButtonKind.secondary, icon: Icons.directions_outlined, onPressed: () => openDirections(context, s.lat!, s.lng!, s.businessName)),
                ]),
              ],
              if (!s.openNow) ...[const SizedBox(height: 10), const AppCard(color: AppColors.sand, borderColor: AppColors.sand, child: Row(children: [Icon(Icons.info_outline, size: 16, color: AppColors.muted), SizedBox(width: 8), Expanded(child: Text('This kitchen is closed right now. You can browse the menu.', style: TextStyle(color: AppColors.muted, fontSize: 12)))]))],
              const SizedBox(height: 14),
              if (cats.length > 1) ChipRow(labels: ['All', ...cats.map((c) => c.name)], index: _cat, onChanged: (i) => setState(() => _cat = i)),
              const SizedBox(height: 12),
              if (shown.isEmpty) const Padding(padding: EdgeInsets.all(30), child: Center(child: Text('No food available right now.', style: TextStyle(color: AppColors.muted)))),
              for (final f in shown) Padding(padding: const EdgeInsets.only(bottom: 10), child: FoodRowCard(food: f, showSeller: false)),
              if (s.ratingCount > 0) _ReviewsSection(sellerId: s.id),
              Center(child: TextButton(onPressed: () => showReportDialog(context, targetType: 'seller', targetId: s.id, reasons: const ['Food quality', 'Fake or misleading listing', 'Rude behaviour', 'Other']), child: const Text('Report this chef', style: TextStyle(color: AppColors.muted)))),
              const SizedBox(height: 8),
            ]),
          ),
        ),
      ]),
      bottomNavigationBar: const _CartBar(),
    );
  }
}

/// Latest reviews of a chef, with the food photo and the chef's reply.
class _ReviewsSection extends StatelessWidget {
  final String sellerId;
  const _ReviewsSection({required this.sellerId});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Review>>(
      future: context.read<CatalogViewModel>().reviewsFor(sellerId),
      builder: (context, snap) {
        final list = snap.data ?? const <Review>[];
        if (list.isEmpty) return const SizedBox.shrink();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: 8),
          const Text('Customer reviews', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 8),
          for (final r in list)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [for (var i = 1; i <= 5; i++) Icon(i <= r.rating ? Icons.star : Icons.star_border, size: 15, color: AppColors.warning), const Spacer(), Text(shortDate(r.at), style: const TextStyle(color: AppColors.muted, fontSize: 11))]),
                  if (r.text.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(r.text, style: const TextStyle(height: 1.4))),
                  if (r.photoPath != null) Padding(padding: const EdgeInsets.only(top: 8), child: FoodPhoto(path: r.photoPath, height: 150, radius: 12)),
                  if (r.sellerReply != null && r.sellerReply!.isNotEmpty)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: AppColors.sand, borderRadius: BorderRadius.circular(10)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Reply from the chef', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: AppColors.muted)), const SizedBox(height: 2), Text(r.sellerReply!, style: const TextStyle(fontSize: 13, height: 1.4))]),
                    ),
                ]),
              ),
            ),
        ]);
      },
    );
  }
}

class _Info extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Info(this.icon, this.text);

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 14, color: AppColors.muted), const SizedBox(width: 4), Text(text, style: const TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w600))]);
}

// ------------------------------------------------------------------ food details

class FoodScreen extends StatefulWidget {
  final String foodId;
  const FoodScreen({super.key, required this.foodId});

  @override
  State<FoodScreen> createState() => _FoodScreenState();
}

class _FoodScreenState extends State<FoodScreen> {
  int _qty = 1;

  @override
  Widget build(BuildContext context) {
    final cat = context.watch<CatalogViewModel>();
    final f = cat.foodById(widget.foodId);
    if (f == null) return Scaffold(appBar: const AppTopBar('Food'), body: const EmptyState(icon: Icons.restaurant_menu, title: 'Not available', message: 'This food is no longer available.'));
    final s = f.seller;
    final fav = cat.isFav('food', f.id);
    final left = cat.leftOf(f);
    final soldOut = left != null && left <= 0;
    final maxQty = left == null ? 20 : left.clamp(0, 20);
    return Scaffold(
      body: Column(children: [
        Stack(children: [
          FoodPhoto(path: f.imagePath, height: 300, radius: 0, emoji: 'ðŸ›'),
          SafeArea(child: Padding(padding: const EdgeInsets.all(12), child: Row(children: [RoundIconButton(icon: Icons.arrow_back, onTap: () => context.pop()), const Spacer(), RoundIconButton(icon: Icons.share_outlined, onTap: () => SharePlus.instance.share(ShareParams(text: 'Try ${f.name} (${rs(f.price)}) from ${f.seller?.businessName ?? 'a home chef'} on HomeCrave, Pir Mahal!'))), const SizedBox(width: 8), RoundIconButton(icon: fav ? Icons.favorite : Icons.favorite_border, color: AppColors.terracotta, onTap: () => cat.toggleFav('food', f.id))]))),
        ]),
        Expanded(
          child: Container(
            transform: Matrix4.translationValues(0, -24, 0),
            decoration: const BoxDecoration(color: AppColors.cream, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 16), children: [
              Row(children: [Expanded(child: Text(f.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800))), StatusBadge(soldOut ? 'Sold out today' : (left != null ? 'Only $left left today' : 'Available'), soldOut ? Tone.gray : (left != null ? Tone.warn : Tone.green))]),
              const SizedBox(height: 6),
              if ((s?.ratingCount ?? 0) > 0) Row(children: [const Icon(Icons.star, size: 16, color: AppColors.warning), const SizedBox(width: 4), Text(s!.rating.toStringAsFixed(1), style: const TextStyle(fontWeight: FontWeight.w800)), Text('  (${s.ratingCount})', style: const TextStyle(color: AppColors.muted))]),
              const SizedBox(height: 8),
              Text(rs(f.price), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.terracotta)),
              if (f.description.isNotEmpty) ...[const SizedBox(height: 10), Text(f.description, style: const TextStyle(color: AppColors.muted, height: 1.5))],
              if (f.videoPath != null) ...[const SizedBox(height: 14), _VideoCard(path: f.videoPath!, title: f.name)],
              if (s != null) ...[
                const SizedBox(height: 12),
                AppCard(
                  onTap: () => context.push('/seller-shop/${s.id}'),
                  child: Row(children: [
                    FoodPhoto(path: s.profilePath, width: 42, height: 42, radius: 21, emoji: 'ðŸ³'),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(s.businessName, style: const TextStyle(fontWeight: FontWeight.w800)), Text('${s.neighbourhood.isEmpty ? 'Pir Mahal' : s.neighbourhood}  -  ${s.openNow ? 'Open now' : 'Closed'}', style: const TextStyle(color: AppColors.muted, fontSize: 12))])),
                    const Icon(Icons.chevron_right, color: AppColors.muted),
                  ]),
                ),
              ],
            ]),
          ),
        ),
      ]),
      bottomNavigationBar: BottomActionBar(
        child: Row(children: [
          Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(color: AppColors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
            child: Row(children: [
              IconButton(onPressed: _qty > 1 ? () => setState(() => _qty--) : null, icon: const Icon(Icons.remove, size: 20)),
              Text('$_qty', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              IconButton(onPressed: _qty < maxQty ? () => setState(() => _qty++) : null, icon: const Icon(Icons.add, size: 20, color: AppColors.terracotta)),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(child: AppButton(label: soldOut ? 'Sold out for today' : 'Add to cart  -  ${rs(f.price * _qty)}', onPressed: soldOut ? null : () => addToCart(context, f, qty: _qty))),
        ]),
      ),
    );
  }
}

class _VideoCard extends StatelessWidget {
  final String path;
  final String title;
  const _VideoCard({required this.path, required this.title});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: () => showDialog<void>(context: context, builder: (_) => _VideoDialog(url: mediaUrl(path)!, title: title)),
      child: Row(children: [
        Container(width: 88, height: 56, decoration: BoxDecoration(color: AppColors.brown, borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.play_circle_fill, color: Colors.white, size: 30)),
        const SizedBox(width: 12),
        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Watch how it is made', style: TextStyle(fontWeight: FontWeight.w800)), Text('Short video', style: TextStyle(color: AppColors.muted, fontSize: 12))])),
        const Icon(Icons.videocam_outlined, color: AppColors.terracotta),
      ]),
    );
  }
}

class _VideoDialog extends StatefulWidget {
  final String url;
  final String title;
  const _VideoDialog({required this.url, required this.title});

  @override
  State<_VideoDialog> createState() => _VideoDialogState();
}

class _VideoDialogState extends State<_VideoDialog> {
  late final VideoPlayerController _c = VideoPlayerController.networkUrl(Uri.parse(widget.url));
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _c.initialize().then((_) {
      if (!mounted) return;
      setState(() => _ready = true);
      _c.play();
    }).catchError((_) {
      if (mounted) setState(() => _failed = true);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [Expanded(child: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w800))), IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context))]),
          if (_failed)
            const Padding(padding: EdgeInsets.all(24), child: Text('Could not play this video.'))
          else if (!_ready)
            const Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator(color: AppColors.terracotta))
          else ...[
            ClipRRect(borderRadius: BorderRadius.circular(12), child: AspectRatio(aspectRatio: _c.value.aspectRatio, child: VideoPlayer(_c))),
            const SizedBox(height: 8),
            ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: _c,
              builder: (_, v, _) => IconButton(iconSize: 36, color: AppColors.terracotta, icon: Icon(v.isPlaying ? Icons.pause_circle : Icons.play_circle), onPressed: () => v.isPlaying ? _c.pause() : _c.play()),
            ),
          ],
        ]),
      ),
    );
  }
}
