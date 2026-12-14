import 'package:flutter/material.dart';
import '../models/property_model.dart';
import '../services/database_service.dart';
import 'property_detail_screen.dart';

class UserDashboardScreen extends StatefulWidget {
  final UserAccount currentUser;

  const UserDashboardScreen({super.key, required this.currentUser});

  @override
  State<UserDashboardScreen> createState() => _UserDashboardScreenState();
}

class _UserDashboardScreenState extends State<UserDashboardScreen> {
  List<PropertyListing> _myAds = [];
  List<InquiryItem> _inquiries = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  Future<void> _loadDashboard() async {
    setState(() => _loading = true);
    final ads = await DatabaseService.fetchUserProperties(widget.currentUser.uid);
    final chats = await DatabaseService.fetchSellerInquiries(widget.currentUser.uid);
    if (mounted) {
      setState(() {
        _myAds = ads;
        _inquiries = chats;
        _loading = false;
      });
    }
  }

  void _openReplySheet(InquiryItem inquiry) {
    final propertyDocId = '${inquiry['propertyDocId'] ?? ''}';
    final propertyTitle = '${inquiry['propertyTitle'] ?? 'Property'}';
    final buyerUid = '${inquiry['buyerUid'] ?? ''}';
    final buyerName = '${inquiry['buyerName'] ?? 'Interested Buyer'}';
    final replyCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: SizedBox(
            height: 400,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Chat with $buyerName ($propertyTitle)',
                  maxLines: 2,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 14.5,
                    color: Color(0xFF0F2254),
                  ),
                ),
                const Divider(),
                Expanded(
                  child: FutureBuilder<List<ChatMessage>>(
                    future: DatabaseService.fetchThreadMessages(
                      propertyDocId: propertyDocId,
                      buyerUid: buyerUid,
                    ),
                    builder: (_, snap) {
                      final msgs = snap.data ?? [];
                      return ListView.builder(
                        itemCount: msgs.length,
                        itemBuilder: (_, i) {
                          final m = msgs[i];
                          final isMe = m.senderUid == widget.currentUser.uid;
                          return Align(
                            alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 6),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: isMe ? const Color(0xFF0F2254) : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '${m.senderName}: ${m.messageText}',
                                style: TextStyle(
                                  color: isMe ? Colors.white : Colors.black87,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: replyCtrl,
                        decoration: InputDecoration(
                          hintText: 'Reply to buyer...',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    CircleAvatar(
                      backgroundColor: const Color(0xFF0F2254),
                      child: IconButton(
                        icon: const Icon(Icons.send, color: Color(0xFFD4AF37), size: 19),
                        onPressed: () async {
                          final txt = replyCtrl.text.trim();
                          if (txt.isEmpty) return;
                          await DatabaseService.sendThreadMessage(
                            ChatMessage(
                              propertyDocId: propertyDocId,
                              propertyTitle: propertyTitle,
                              propertyId: 0,
                              buyerUid: buyerUid,
                              senderUid: widget.currentUser.uid,
                              senderUsername: widget.currentUser.username,
                              senderName: widget.currentUser.fullName,
                              receiverUid: buyerUid,
                              receiverUsername: buyerName,
                              messageText: txt,
                              sentAt: DateTime.now().toIso8601String(),
                            ),
                          );
                          replyCtrl.clear();
                          setSheetState(() {});
                          _loadDashboard();
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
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
            'My Personal Dashboard',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          bottom: TabBar(
            indicatorColor: const Color(0xFFD4AF37),
            labelColor: const Color(0xFFD4AF37),
            unselectedLabelColor: Colors.white70,
            tabs: [
              Tab(text: 'My Ads (${_myAds.length})'),
              Tab(text: 'Buyer Chats (${_inquiries.length})'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  _myAds.isEmpty
                      ? const Center(child: Text('You have not posted any property ads yet.'))
                      : ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: _myAds.length,
                          itemBuilder: (_, i) {
                            final ad = _myAds[i];
                            return Card(
                              child: ListTile(
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => PropertyDetailScreen(
                                      property: ad,
                                      currentUser: widget.currentUser,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  '${ad.title} (${ad.listingTier.toUpperCase()})',
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                                ),
                                subtitle: Text('${ad.priceDisplay} • ${ad.streetAddress}', maxLines: 2),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                                  onPressed: () async {
                                    await DatabaseService.deleteProperty(ad);
                                    _loadDashboard();
                                  },
                                ),
                              ),
                            );
                          },
                        ),
                  _inquiries.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'No buyers have messaged you yet. Once a buyer contacts you on a post, their chat will appear here.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: _inquiries.length,
                          itemBuilder: (_, i) {
                            final item = _inquiries[i];
                            return Card(
                              child: ListTile(
                                leading: const CircleAvatar(
                                  backgroundColor: Color(0xFF0F2254),
                                  child: Icon(Icons.person, color: Color(0xFFD4AF37)),
                                ),
                                title: Text(
                                  '${item['buyerName'] ?? 'Buyer'} • ${item['propertyTitle'] ?? ''}',
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                                ),
                                subtitle: Text(
                                  'Last: ${item['lastMessage'] ?? ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: const Icon(Icons.reply, color: Color(0xFF0F2254)),
                                onTap: () => _openReplySheet(item),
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