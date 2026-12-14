import 'dart:io';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import '../models/property_model.dart';
import '../services/database_service.dart';
import 'auth_screen.dart';

class PropertyDetailScreen extends StatefulWidget {
  final PropertyListing property;
  final UserAccount? currentUser;

  const PropertyDetailScreen({
    super.key,
    required this.property,
    required this.currentUser,
  });

  @override
  State<PropertyDetailScreen> createState() => _PropertyDetailScreenState();
}

class _PropertyDetailScreenState extends State<PropertyDetailScreen> {
  VideoPlayerController? _videoController;
  bool _hasVideoFile = false;
  bool _videoError = false;
  UserAccount? _activeUser;

  @override
  void initState() {
    super.initState();
    _activeUser = widget.currentUser;
    _initVideo();
  }

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  Future<void> _initVideo() async {
    final path = widget.property.videoPath.trim();
    if (path.isEmpty) return;

    try {
      if (path.startsWith('http://') || path.startsWith('https://')) {
        _videoController = VideoPlayerController.networkUrl(Uri.parse(path));
      } else if (File(path).existsSync()) {
        _videoController = VideoPlayerController.file(File(path));
      } else {
        return;
      }

      await _videoController!.initialize();
      await _videoController!.setVolume(0.0);
      await _videoController!.setLooping(true);
      if (mounted) setState(() => _hasVideoFile = true);
    } catch (_) {
      if (mounted) setState(() => _videoError = true);
    }
  }

  Future<void> _openUnifiedFullScreenGallery({
    required List<String> photos,
    required int initialIndex,
  }) async {
    if (_videoController != null && _hasVideoFile) {
      await _videoController!.setVolume(0.0);
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _FullScreenMediaGallery(
          photos: photos,
          videoController: _hasVideoFile ? _videoController : null,
          recordedAt: widget.property.recordedAt,
          initialIndex: initialIndex,
        ),
      ),
    );
    if (_videoController != null && _hasVideoFile) {
      await _videoController!.pause();
      await _videoController!.setVolume(0.0);
    }
    if (mounted) setState(() {});
  }

  Future<void> _openInGoogleMaps() async {
    final lat = widget.property.latitude;
    final lng = widget.property.longitude;
    final label = Uri.encodeComponent(widget.property.title);

    final geoUri = Uri.parse('geo:$lat,$lng?q=$lat,$lng($label)');
    final webUri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');

    try {
      if (await launchUrl(geoUri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    try {
      await launchUrl(webUri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  Future<void> _callSeller() async {
    final cleanPhone = widget.property.ownerPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleanPhone.isEmpty) return;
    await launchUrl(Uri.parse('tel:$cleanPhone'), mode: LaunchMode.externalApplication);
  }

  Future<void> _whatsAppSeller() async {
    var digits = widget.property.ownerPhone.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('0')) {
      digits = '92${digits.substring(1)}';
    }
    final text = Uri.encodeComponent(
      'Assalam-o-Alaikum, I saw your property "${widget.property.title}" on Prime Estate.',
    );
    await launchUrl(Uri.parse('https://wa.me/$digits?text=$text'), mode: LaunchMode.externalApplication);
  }

  Future<void> _openBuyerInquirySheet() async {
    if (_activeUser == null) {
      final loggedIn = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => const AuthScreen(
            allowGuest: false,
            promptMessage: 'Sign in or create an account to contact the seller in-app.',
          ),
        ),
      );
      if (loggedIn != true) return;
      _activeUser = await DatabaseService.getCurrentUser();
      if (_activeUser == null) return;
    }

    if (_activeUser!.uid == widget.property.ownerUid) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This is your own listing. View buyer messages in My Dashboard.'),
        ),
      );
      return;
    }

    final propDocId = widget.property.docId ?? '${widget.property.id ?? 0}';
    final buyerUid = _activeUser!.uid;
    final msgCtrl = TextEditingController();

    if (!mounted) return;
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
            height: 390,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Private Message to ${widget.property.ownerName}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    color: Color(0xFF0F2254),
                  ),
                ),
                const Divider(),
                Expanded(
                  child: FutureBuilder<List<ChatMessage>>(
                    future: DatabaseService.fetchThreadMessages(
                      propertyDocId: propDocId,
                      buyerUid: buyerUid,
                    ),
                    builder: (_, snap) {
                      final msgs = snap.data ?? [];
                      if (msgs.isEmpty) {
                        return const Center(
                          child: Text(
                            'Send your first message to inquire about this property.',
                            style: TextStyle(color: Colors.grey, fontSize: 12.5),
                          ),
                        );
                      }
                      return ListView.builder(
                        itemCount: msgs.length,
                        itemBuilder: (_, i) {
                          final m = msgs[i];
                          final isMe = m.senderUid == buyerUid;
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
                        controller: msgCtrl,
                        decoration: InputDecoration(
                          hintText: 'Write message to seller...',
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
                          final txt = msgCtrl.text.trim();
                          if (txt.isEmpty) return;
                          await DatabaseService.sendThreadMessage(
                            ChatMessage(
                              propertyDocId: propDocId,
                              propertyTitle: widget.property.title,
                              propertyId: widget.property.id ?? 0,
                              buyerUid: buyerUid,
                              senderUid: buyerUid,
                              senderUsername: _activeUser!.username,
                              senderName: _activeUser!.fullName,
                              receiverUid: widget.property.ownerUid,
                              receiverUsername: widget.property.ownerUsername,
                              messageText: txt,
                              sentAt: DateTime.now().toIso8601String(),
                            ),
                          );
                          msgCtrl.clear();
                          setSheetState(() {});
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
    final p = widget.property;
    final validPhotos = p.snapshotPaths
        .where((path) => path.startsWith('http') || File(path).existsSync())
        .toList();
    final isOwner = _activeUser != null && _activeUser!.uid == p.ownerUid;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          p.title,
          maxLines: 2,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (validPhotos.isNotEmpty) ...[
              const Text(
                'Property Snapshots (Tap for full screen & swipe to video)',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF0F2254)),
              ),
              const SizedBox(height: 8),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: validPhotos.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  childAspectRatio: 1.35,
                ),
                itemBuilder: (_, idx) {
                  final photoPath = validPhotos[idx];
                  return GestureDetector(
                    onTap: () => _openUnifiedFullScreenGallery(
                      photos: validPhotos,
                      initialIndex: idx,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          photoPath.startsWith('http')
                              ? Image.network(
                                  photoPath,
                                  fit: BoxFit.cover,
                                  loadingBuilder: (_, child, progress) {
                                    if (progress == null) return child;
                                    return Container(
                                      color: const Color(0xFF0F2254).withValues(alpha: 0.08),
                                      child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                                    );
                                  },
                                  errorBuilder: (_, __, ___) => Container(
                                    color: const Color(0xFF0F2254).withValues(alpha: 0.1),
                                    child: const Icon(Icons.broken_image, color: Color(0xFF0F2254)),
                                  ),
                                )
                              : Image.file(
                                  File(photoPath),
                                  fit: BoxFit.cover,
                                ),
                          Positioned(
                            right: 6,
                            bottom: 6,
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Icon(Icons.fullscreen, color: Colors.white, size: 16),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 14),
            ],
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F2254),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          p.category.toUpperCase(),
                          style: const TextStyle(
                            color: Color(0xFFD4AF37),
                            fontWeight: FontWeight.w900,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD4AF37),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${p.listingTier.toUpperCase()} LISTING',
                          style: const TextStyle(
                            color: Color(0xFF0F2254),
                            fontWeight: FontWeight.w900,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        p.areaSize,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F2254),
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    p.priceDisplay,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF065F46),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    p.title,
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F2254),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    p.description,
                    style: TextStyle(fontSize: 13.5, color: Colors.grey[800], height: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.map_rounded, color: Color(0xFF0F2254)),
                      SizedBox(width: 8),
                      Text(
                        'Verified Street & Google Maps Location',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F2254),
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    p.streetAddress,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'GPS Coordinates: ${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0F2254),
                        foregroundColor: const Color(0xFFD4AF37),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: _openInGoogleMaps,
                      icon: const Icon(Icons.directions),
                      label: const Text(
                        'OPEN EXACT LOCATION IN GOOGLE MAPS',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Live-Verified Walkthrough Video (Tap for full screen • Muted)',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF0F2254)),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Container(
                height: 220,
                color: const Color(0xFF0A193D),
                child: _hasVideoFile && _videoController != null
                    ? GestureDetector(
                        onTap: () => _openUnifiedFullScreenGallery(
                          photos: validPhotos,
                          initialIndex: validPhotos.length,
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            AspectRatio(
                              aspectRatio: _videoController!.value.aspectRatio,
                              child: VideoPlayer(_videoController!),
                            ),
                            const CircleAvatar(
                              radius: 28,
                              backgroundColor: Colors.black54,
                              child: Icon(Icons.play_arrow, color: Colors.white, size: 34),
                            ),
                            Positioned(
                              top: 10,
                              left: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF065F46),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  'LIVE RECORDED • ${p.recordedAt}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              bottom: 10,
                              right: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.black54,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.volume_off, color: Colors.white, size: 15),
                                    SizedBox(width: 4),
                                    Text(
                                      'Full Screen',
                                      style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.videocam_rounded, color: Color(0xFFD4AF37), size: 46),
                              const SizedBox(height: 8),
                              Text(
                                _videoError
                                    ? 'Unable to stream walkthrough video. Check internet connection.'
                                    : (p.videoPath.startsWith('http')
                                        ? 'Loading Live-Verified Walkthrough Video...'
                                        : 'Live-Verified Walkthrough Recorded on ${p.recordedAt}'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const CircleAvatar(
                        backgroundColor: Color(0xFF0F2254),
                        child: Icon(Icons.person, color: Color(0xFFD4AF37)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${p.ownerName} (${p.ownerAccountType.toUpperCase()})',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                            ),
                            Text(
                              'Phone: ${p.ownerPhone}',
                              style: TextStyle(color: Colors.grey[700], fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0F2254),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _callSeller,
                          icon: const Icon(Icons.call, size: 18),
                          label: const Text('Phone Call', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF16A34A),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _whatsAppSeller,
                          icon: const Icon(Icons.chat, size: 18),
                          label: const Text('WhatsApp', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                        ),
                      ),
                    ],
                  ),
                  if (!isOwner) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF0F2254),
                        side: const BorderSide(color: Color(0xFF0F2254), width: 1.4),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: _openBuyerInquirySheet,
                      icon: const Icon(Icons.forum_outlined, size: 18),
                      label: const Text(
                        'Send In-App Inquiry to Seller',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FullScreenMediaGallery extends StatefulWidget {
  final List<String> photos;
  final VideoPlayerController? videoController;
  final String recordedAt;
  final int initialIndex;

  const _FullScreenMediaGallery({
    required this.photos,
    required this.videoController,
    required this.recordedAt,
    required this.initialIndex,
  });

  @override
  State<_FullScreenMediaGallery> createState() => _FullScreenMediaGalleryState();
}

class _FullScreenMediaGalleryState extends State<_FullScreenMediaGallery> {
  late PageController _pageController;
  late int _currentIndex;

  int get _totalItems =>
      widget.photos.length + (widget.videoController != null ? 1 : 0);

  bool get _isOnVideoSlide =>
      widget.videoController != null && _currentIndex == widget.photos.length;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, (_totalItems - 1).clamp(0, 999));
    _pageController = PageController(initialPage: _currentIndex);
    widget.videoController?.setVolume(0.0);
    widget.videoController?.addListener(_enforceMuteAndRefresh);
    if (_isOnVideoSlide) {
      widget.videoController?.play();
    }
  }

  void _enforceMuteAndRefresh() {
    final vc = widget.videoController;
    if (vc != null && vc.value.volume != 0.0) {
      vc.setVolume(0.0);
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.videoController?.removeListener(_enforceMuteAndRefresh);
    _pageController.dispose();
    super.dispose();
  }

  void _onPageChanged(int idx) {
    setState(() => _currentIndex = idx);
    final vc = widget.videoController;
    if (vc == null) return;
    vc.setVolume(0.0);
    if (idx == widget.photos.length) {
      vc.play();
    } else {
      vc.pause();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          _isOnVideoSlide
              ? 'Walkthrough Video (${_currentIndex + 1} of $_totalItems)'
              : 'Photo ${_currentIndex + 1} of $_totalItems',
          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
        ),
        actions: [
          if (_isOnVideoSlide)
            Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white12,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.volume_off, color: Color(0xFFD4AF37), size: 16),
                  SizedBox(width: 4),
                  Text(
                    'MUTED',
                    style: TextStyle(
                      color: Color(0xFFD4AF37),
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: _totalItems,
        onPageChanged: _onPageChanged,
        itemBuilder: (_, idx) {
          if (idx < widget.photos.length) {
            final path = widget.photos[idx];
            return InteractiveViewer(
              minScale: 1.0,
              maxScale: 4.0,
              child: Center(
                child: path.startsWith('http')
                    ? Image.network(path, fit: BoxFit.contain)
                    : Image.file(File(path), fit: BoxFit.contain),
              ),
            );
          }

          final vc = widget.videoController!;
          final isPlaying = vc.value.isPlaying;
          return GestureDetector(
            onTap: () {
              vc.setVolume(0.0);
              isPlaying ? vc.pause() : vc.play();
            },
            child: Stack(
              alignment: Alignment.center,
              children: [
                Center(
                  child: AspectRatio(
                    aspectRatio: vc.value.aspectRatio,
                    child: VideoPlayer(vc),
                  ),
                ),
                if (!isPlaying)
                  const CircleAvatar(
                    radius: 34,
                    backgroundColor: Colors.black54,
                    child: Icon(Icons.play_arrow, color: Colors.white, size: 42),
                  ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 24,
                  child: VideoProgressIndicator(
                    vc,
                    allowScrubbing: true,
                    colors: const VideoProgressColors(
                      playedColor: Color(0xFFD4AF37),
                      bufferedColor: Colors.white30,
                      backgroundColor: Colors.white12,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}