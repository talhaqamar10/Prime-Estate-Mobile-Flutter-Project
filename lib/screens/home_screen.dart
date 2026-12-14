import 'package:flutter/material.dart';
import '../models/property_model.dart';
import '../services/database_service.dart';
import '../widgets/interactive_logo.dart';
import 'admin_dashboard_screen.dart';
import 'auth_screen.dart';
import 'payment_checkout_screen.dart';
import 'property_detail_screen.dart';
import 'user_dashboard_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<PropertyListing> _allProperties = [];
  bool _isLoading = true;
  UserAccount? _currentUser;

  String _selectedCategory = 'All';
  String _areaFilter = '';
  int? _minBudget;
  int? _maxBudget;

  final List<String> _categories = ['All', 'House', 'Flat', 'Plot', 'Rental'];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final user = await DatabaseService.getCurrentUser();
    final props = await DatabaseService.fetchProperties();
    if (mounted) {
      setState(() {
        _currentUser = user;
        _allProperties = props;
        _isLoading = false;
      });
    }
  }

  List<PropertyListing> get _filteredProperties {
    return _allProperties.where((p) {
      if (_selectedCategory != 'All' &&
          p.category.toLowerCase() != _selectedCategory.toLowerCase()) {
        return false;
      }
      if (_areaFilter.isNotEmpty &&
          !p.streetAddress.toLowerCase().contains(_areaFilter.toLowerCase()) &&
          !p.title.toLowerCase().contains(_areaFilter.toLowerCase())) {
        return false;
      }
      if (_minBudget != null && p.priceNumeric < _minBudget!) return false;
      if (_maxBudget != null && p.priceNumeric > _maxBudget!) return false;
      return true;
    }).toList();
  }

  void _openFilterModal() {
    final areaCtrl = TextEditingController(text: _areaFilter);
    final minCtrl = TextEditingController(text: _minBudget?.toString() ?? '');
    final maxCtrl = TextEditingController(text: _maxBudget?.toString() ?? '');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Filter Properties by Area & Budget',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFF0F2254)),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: areaCtrl,
              decoration: InputDecoration(
                labelText: 'Area / Sector / City (e.g. Bahria, DHA, F-11)',
                prefixIcon: const Icon(Icons.location_searching),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: minCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Min Price (PKR)',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: maxCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Max Price (PKR)',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      setState(() {
                        _areaFilter = '';
                        _minBudget = null;
                        _maxBudget = null;
                      });
                      Navigator.pop(ctx);
                    },
                    child: const Text('Reset Filters'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0F2254),
                      foregroundColor: const Color(0xFFD4AF37),
                    ),
                    onPressed: () {
                      setState(() {
                        _areaFilter = areaCtrl.text.trim();
                        _minBudget = int.tryParse(minCtrl.text.trim());
                        _maxBudget = int.tryParse(maxCtrl.text.trim());
                      });
                      Navigator.pop(ctx);
                    },
                    child: const Text('Apply Filter', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _openBuyPackageModal() {
    final user = _currentUser;
    if (user == null) return;
    final plans = PackagePlan.plansFor(user.accountType);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              user.isDealer
                  ? 'Dealer Packages (3 Free/mo + Paid Plans)'
                  : 'Individual Client Packages (2 Free/mo + Paid Plans)',
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: Color(0xFF0F2254),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Free Left: ${user.freePostsRemaining}/${user.monthlyFreeLimit} • '
              'Active Package: ${user.activePackage.toUpperCase()} (${user.packagePostsRemaining} posts left)',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF065F46)),
            ),
            const SizedBox(height: 14),
            ...plans.map(
              (plan) => Card(
                margin: const EdgeInsets.only(bottom: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(
                    color: plan.id == 'premium'
                        ? const Color(0xFFD4AF37)
                        : const Color(0xFFCBD5E1),
                    width: plan.id == 'premium' ? 2 : 1,
                  ),
                ),
                child: ListTile(
                  title: Text(
                    '${plan.name} — ${plan.postLimit} Posts / Month',
                    style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF0F2254)),
                  ),
                  subtitle: Text('Top Priority #${4 - plan.priorityRank} • PKR ${plan.pricePkr}'),
                  trailing: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0F2254),
                      foregroundColor: const Color(0xFFD4AF37),
                    ),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      final ok = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PaymentCheckoutScreen(user: user, plan: plan),
                        ),
                      );
                      if (ok == true) _loadData();
                    },
                    child: const Text('Buy'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openAdminEditDialog(PropertyListing p) {
    final titleCtrl = TextEditingController(text: p.title);
    final descCtrl = TextEditingController(text: p.description);
    final priceCtrl = TextEditingController(text: p.priceNumeric.toString());
    String selectedTier = p.listingTier;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Admin Edit Ad (Full CRUD)'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Title')),
                const SizedBox(height: 8),
                TextField(
                  controller: priceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Price (PKR)'),
                ),
                const SizedBox(height: 8),
                TextField(controller: descCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'Description')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: selectedTier,
                  decoration: const InputDecoration(labelText: 'Listing Priority Tier'),
                  items: const [
                    DropdownMenuItem(value: 'premium', child: Text('PREMIUM (Rank 1)')),
                    DropdownMenuItem(value: 'gold', child: Text('GOLD (Rank 2)')),
                    DropdownMenuItem(value: 'silver', child: Text('SILVER (Rank 3)')),
                    DropdownMenuItem(value: 'free', child: Text('FREE (Rank 4)')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => selectedTier = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final newPrice = int.tryParse(priceCtrl.text.trim()) ?? p.priceNumeric;
                final updated = PropertyListing(
                  docId: p.docId,
                  id: p.id,
                  ownerUid: p.ownerUid,
                  ownerUsername: p.ownerUsername,
                  ownerName: p.ownerName,
                  ownerPhone: p.ownerPhone,
                  ownerAccountType: p.ownerAccountType,
                  listingTier: selectedTier,
                  isHotAd: selectedTier == 'premium',
                  title: titleCtrl.text.trim(),
                  description: descCtrl.text.trim(),
                  category: p.category,
                  priceNumeric: newPrice,
                  priceDisplay: newPrice >= 10000000
                      ? 'PKR ${(newPrice / 10000000).toStringAsFixed(2)} Crore'
                      : 'PKR ${(newPrice / 100000).toStringAsFixed(2)} Lac',
                  areaMarla: p.areaMarla,
                  areaSize: p.areaSize,
                  streetAddress: p.streetAddress,
                  latitude: p.latitude,
                  longitude: p.longitude,
                  snapshotPaths: p.snapshotPaths,
                  videoPath: p.videoPath,
                  recordedAt: p.recordedAt,
                );
                await DatabaseService.updateProperty(updated);
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                _loadData();
              },
              child: const Text('Save Changes'),
            ),
          ],
        ),
      ),
    );
  }

  Color _tierBadgeColor(String tier) {
    switch (tier.toLowerCase()) {
      case 'premium':
        return const Color(0xFFD4AF37);
      case 'gold':
        return const Color(0xFFF59E0B);
      case 'silver':
        return const Color(0xFF94A3B8);
      default:
        return const Color(0xFFE2E8F0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredProperties;
    final hasActiveFilter = _areaFilter.isNotEmpty || _minBudget != null || _maxBudget != null;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const InteractivePrimeLogo(size: 32, showLabel: false),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Prime Estate',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                  ),
                  Text(
                    _currentUser == null
                        ? 'Guest Mode (Browse Only)'
                        : (_currentUser!.isAdmin
                            ? 'ADMIN: ${_currentUser!.fullName}'
                            : '${_currentUser!.isDealer ? "DEALER" : "CLIENT"} • Free: ${_currentUser!.freePostsRemaining} | Pkg: ${_currentUser!.packagePostsRemaining}'),
                    style: const TextStyle(color: Color(0xFFD4AF37), fontSize: 10.5, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Filter by Area & Budget',
            onPressed: _openFilterModal,
            icon: Icon(
              hasActiveFilter ? Icons.filter_alt : Icons.filter_alt_outlined,
              color: const Color(0xFFD4AF37),
            ),
          ),
          if (_currentUser != null && !_currentUser!.isAdmin)
            IconButton(
              tooltip: 'Buy / Upgrade Posting Package',
              onPressed: _openBuyPackageModal,
              icon: const Icon(Icons.workspace_premium, color: Color(0xFFD4AF37)),
            ),
          if (_currentUser != null)
            IconButton(
              tooltip: 'My Personal Dashboard & Chats',
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => UserDashboardScreen(currentUser: _currentUser!),
                  ),
                );
                _loadData();
              },
              icon: const Icon(Icons.dashboard_customize, color: Color(0xFFD4AF37)),
            ),
          if (_currentUser?.isAdmin == true)
            IconButton(
              tooltip: 'Admin Users & CRUD Dashboard',
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AdminDashboardScreen()),
                );
                _loadData();
              },
              icon: const Icon(Icons.admin_panel_settings, color: Color(0xFFD4AF37)),
            ),
          IconButton(
            tooltip: _currentUser == null ? 'Login / Sign Up' : 'Logout',
            onPressed: () async {
              if (_currentUser != null) {
                await DatabaseService.logout();
              }
              if (!context.mounted) return;
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => const AuthScreen()),
              );
            },
            icon: Icon(
              _currentUser == null ? Icons.login_rounded : Icons.logout_rounded,
              color: Colors.white,
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadData,
        child: Column(
          children: [
            Container(
              color: const Color(0xFF0F2254),
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 14),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _categories.map((cat) {
                    final selected = _selectedCategory == cat;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () => setState(() => _selectedCategory = cat),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                          decoration: BoxDecoration(
                            color: selected ? const Color(0xFFD4AF37) : Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: selected ? const Color(0xFFD4AF37) : Colors.white54,
                              width: 1.3,
                            ),
                          ),
                          child: Text(
                            cat,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: selected ? const Color(0xFF0F2254) : Colors.white,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : filtered.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.all(28),
                          children: [
                            const SizedBox(height: 50),
                            const Icon(Icons.videocam_outlined, size: 70, color: Color(0xFF0F2254)),
                            const SizedBox(height: 14),
                            const Text(
                              'No Live-Verified Ads Published Yet',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF0F2254),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              hasActiveFilter
                                  ? 'No listings match your selected Area/Budget filter. Tap the filter icon to reset.'
                                  : 'Only complete, live camera-recorded ads with locked GPS appear here. Tap "Post Live Ad" below to publish the first listing!',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.grey[700], height: 1.4),
                            ),
                          ],
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(14),
                          itemCount: filtered.length,
                          itemBuilder: (ctx, i) {
                            final p = filtered[i];
                            final isAdmin = _currentUser?.isAdmin == true;
                            final isPaidTier = p.listingTier != 'free';
                            final cloudThumb = p.snapshotPaths.firstWhere(
                              (url) => url.startsWith('http'),
                              orElse: () => '',
                            );

                            return Card(
                              margin: const EdgeInsets.only(bottom: 14),
                              elevation: isPaidTier ? 5 : 2,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                                side: BorderSide(
                                  color: isPaidTier ? _tierBadgeColor(p.listingTier) : Colors.transparent,
                                  width: isPaidTier ? 2 : 0,
                                ),
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: () async {
                                  await Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => PropertyDetailScreen(
                                        property: p,
                                        currentUser: _currentUser,
                                      ),
                                    ),
                                  );
                                  _loadData();
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(15),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      if (cloudThumb.isNotEmpty) ...[
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(12),
                                          child: Image.network(
                                            cloudThumb,
                                            height: 155,
                                            width: double.infinity,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                      ],
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: _tierBadgeColor(p.listingTier),
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: Row(
                                              children: [
                                                if (isPaidTier) ...[
                                                  const Icon(Icons.workspace_premium,
                                                      size: 14, color: Color(0xFF0F2254)),
                                                  const SizedBox(width: 3),
                                                ],
                                                Text(
                                                  p.listingTier.toUpperCase(),
                                                  style: const TextStyle(
                                                    color: Color(0xFF0F2254),
                                                    fontWeight: FontWeight.w900,
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF0F2254),
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              p.category,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ),
                                          const Spacer(),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF065F46).withValues(alpha: 0.12),
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: const Row(
                                              children: [
                                                Icon(Icons.videocam, size: 14, color: Color(0xFF065F46)),
                                                SizedBox(width: 4),
                                                Text(
                                                  'Live Video',
                                                  style: TextStyle(
                                                    color: Color(0xFF065F46),
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        p.priceDisplay,
                                        style: const TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w900,
                                          color: Color(0xFF065F46),
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        p.title,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF0F2254),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          const Icon(Icons.location_on, size: 15, color: Color(0xFFD4AF37)),
                                          const SizedBox(width: 4),
                                          Expanded(
                                            child: Text(
                                              p.streetAddress,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(color: Colors.grey[700], fontSize: 12.5),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const Divider(height: 18),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '${p.areaSize} • ${p.ownerName} (${p.ownerAccountType.toUpperCase()})',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 12,
                                                color: Color(0xFF475569),
                                              ),
                                            ),
                                          ),
                                          if (isAdmin) ...[
                                            IconButton(
                                              tooltip: 'Admin Edit Ad',
                                              icon: const Icon(Icons.edit, color: Color(0xFF0F2254), size: 20),
                                              onPressed: () => _openAdminEditDialog(p),
                                            ),
                                            IconButton(
                                              tooltip: 'Admin Delete Ad',
                                              icon: const Icon(Icons.delete_forever, color: Colors.red, size: 20),
                                              onPressed: () async {
                                                await DatabaseService.deleteProperty(p);
                                                _loadData();
                                              },
                                            ),
                                          ] else
                                            const Row(
                                              children: [
                                                Text(
                                                  'View Photos & Video',
                                                  style: TextStyle(
                                                    color: Color(0xFF0F2254),
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 12.5,
                                                  ),
                                                ),
                                                Icon(Icons.chevron_right, color: Color(0xFF0F2254)),
                                              ],
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}