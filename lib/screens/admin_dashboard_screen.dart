import 'package:flutter/material.dart';
import '../models/property_model.dart';
import '../services/database_service.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  List<UserAccount> _users = [];
  List<PropertyListing> _properties = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _refreshAll();
  }

  Future<void> _refreshAll() async {
    setState(() => _loading = true);
    final users = await DatabaseService.fetchAllUsers();
    final props = await DatabaseService.fetchProperties();
    if (mounted) {
      setState(() {
        _users = users;
        _properties = props;
        _loading = false;
      });
    }
  }

  void _openUserDetailAndEditDialog(UserAccount u) {
    final nameCtrl = TextEditingController(text: u.fullName);
    final phoneCtrl = TextEditingController(text: u.phone);
    final pkgRemCtrl = TextEditingController(text: u.packagePostsRemaining.toString());
    final freeUsedCtrl = TextEditingController(text: u.freePostsUsedThisMonth.toString());
    String accountType = u.accountType;
    String activePackage = u.activePackage;
    bool isAdmin = u.isAdmin;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Edit User: ${u.fullName}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Email: ${u.username}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                if (u.savedMaskedPayment.isNotEmpty)
                  Text('Payment: ${u.savedMaskedPayment}', style: const TextStyle(fontSize: 12, color: Color(0xFF065F46))),
                const Divider(),
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Full Name')),
                const SizedBox(height: 8),
                TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: accountType,
                  decoration: const InputDecoration(labelText: 'Account Type'),
                  items: const [
                    DropdownMenuItem(value: 'dealer', child: Text('Dealer (3 Free/mo)')),
                    DropdownMenuItem(value: 'individual', child: Text('Individual Client (2 Free/mo)')),
                  ],
                  onChanged: (v) => setDlg(() => accountType = v ?? accountType),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: activePackage,
                  decoration: const InputDecoration(labelText: 'Active Package'),
                  items: const [
                    DropdownMenuItem(value: 'none', child: Text('None (Free Tier)')),
                    DropdownMenuItem(value: 'silver', child: Text('Silver')),
                    DropdownMenuItem(value: 'gold', child: Text('Gold')),
                    DropdownMenuItem(value: 'premium', child: Text('Premium')),
                  ],
                  onChanged: (v) => setDlg(() => activePackage = v ?? activePackage),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: pkgRemCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Pkg Posts Left'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: freeUsedCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Free Used/Mo'),
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Admin Privileges'),
                  value: isAdmin,
                  onChanged: (v) => setDlg(() => isAdmin = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F2254),
                foregroundColor: const Color(0xFFD4AF37),
              ),
              onPressed: () async {
                final updated = UserAccount(
                  uid: u.uid,
                  fullName: nameCtrl.text.trim(),
                  username: u.username,
                  phone: phoneCtrl.text.trim(),
                  isAdmin: isAdmin,
                  accountType: accountType,
                  currentMonthKey: u.currentMonthKey,
                  freePostsUsedThisMonth: int.tryParse(freeUsedCtrl.text.trim()) ?? u.freePostsUsedThisMonth,
                  activePackage: activePackage,
                  packagePostsRemaining: int.tryParse(pkgRemCtrl.text.trim()) ?? u.packagePostsRemaining,
                  savedMaskedPayment: u.savedMaskedPayment,
                  createdAt: u.createdAt,
                );
                await DatabaseService.adminUpdateUser(updated);
                if (ctx.mounted) Navigator.pop(ctx);
                _refreshAll();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text(
            'Admin Database Control',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
          ),
          actions: [
            IconButton(
              onPressed: _refreshAll,
              icon: const Icon(Icons.refresh, color: Color(0xFFD4AF37)),
            ),
          ],
          bottom: TabBar(
            indicatorColor: const Color(0xFFD4AF37),
            labelColor: const Color(0xFFD4AF37),
            unselectedLabelColor: Colors.white70,
            tabs: [
              Tab(text: 'Users (${_users.length})'),
              Tab(text: 'Listings (${_properties.length})'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _users.length,
                    itemBuilder: (_, i) {
                      final u = _users[i];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      u.fullName,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14.5,
                                        color: Color(0xFF0F2254),
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF0F2254),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      u.accountType.toUpperCase(),
                                      style: const TextStyle(
                                        color: Color(0xFFD4AF37),
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text('${u.username}  •  ${u.phone}', style: const TextStyle(fontSize: 12)),
                              const SizedBox(height: 4),
                              Text(
                                'Free Used: ${u.freePostsUsedThisMonth}/${u.monthlyFreeLimit}  •  '
                                'Pkg: ${u.activePackage.toUpperCase()} (${u.packagePostsRemaining} left)',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF065F46)),
                              ),
                              const Divider(height: 16),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: () => _openUserDetailAndEditDialog(u),
                                    icon: const Icon(Icons.edit, size: 16),
                                    label: const Text('Edit', style: TextStyle(fontSize: 12)),
                                  ),
                                  const SizedBox(width: 8),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.red.shade700,
                                      foregroundColor: Colors.white,
                                    ),
                                    onPressed: () async {
                                      await DatabaseService.adminDeleteUser(u.uid);
                                      _refreshAll();
                                    },
                                    icon: const Icon(Icons.delete_forever, size: 16),
                                    label: const Text('Delete', style: TextStyle(fontSize: 12)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _properties.length,
                    itemBuilder: (_, i) {
                      final p = _properties[i];
                      return Card(
                        child: ListTile(
                          title: Text(
                            '${p.title} (${p.listingTier.toUpperCase()})',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                          ),
                          subtitle: Text('${p.priceDisplay} • Owner: ${p.ownerName}', style: const TextStyle(fontSize: 12)),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_forever, color: Colors.red),
                            onPressed: () async {
                              await DatabaseService.deleteProperty(p);
                              _refreshAll();
                            },
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
      ),
    );
  }
}