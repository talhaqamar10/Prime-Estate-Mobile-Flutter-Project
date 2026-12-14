import 'dart:async';
import 'dart:io';
import 'package:camera/camera.dart' hide ImageFormat;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get_thumbnail_video/index.dart';
import 'package:get_thumbnail_video/video_thumbnail.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:video_player/video_player.dart';
import '../models/property_model.dart';
import '../services/database_service.dart';
import 'payment_checkout_screen.dart';

class LivePropertyRecorderScreen extends StatefulWidget {
  final VoidCallback onAdPublished;
  final VoidCallback? onBack;

  const LivePropertyRecorderScreen({
    super.key,
    required this.onAdPublished,
    this.onBack,
  });

  @override
  State<LivePropertyRecorderScreen> createState() => _LivePropertyRecorderScreenState();
}

class _LivePropertyRecorderScreenState extends State<LivePropertyRecorderScreen> {
  CameraController? _cameraController;
  VideoPlayerController? _videoPreviewController;

  bool _isInitializing = true;
  bool _isRecording = false;
  bool _isExtractingFrames = false;
  bool _isPublishing = false;
  String? _errorMessage;

  int _recordSeconds = 0;
  Timer? _recordTimer;
  String? _recordedVideoPath;
  String? _recordedTimestamp;
  List<String> _extractedFrames = [];

  Position? _verifiedPosition;
  String _detectedStreetAddress = 'Acquiring nearest street & sector address...';

  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _areaMarlaCtrl = TextEditingController();
  String _selectedCategory = 'House';

  @override
  void initState() {
    super.initState();
    _initLiveHardware();
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _cameraController?.dispose();
    _videoPreviewController?.dispose();
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _priceCtrl.dispose();
    _areaMarlaCtrl.dispose();
    super.dispose();
  }

  Future<void> _initLiveHardware() async {
    setState(() {
      _isInitializing = true;
      _errorMessage = null;
    });

    final camStatus = await Permission.camera.request();
    final micStatus = await Permission.microphone.request();
    final locStatus = await Permission.locationWhenInUse.request();

    if (!camStatus.isGranted || !micStatus.isGranted || !locStatus.isGranted) {
      setState(() {
        _isInitializing = false;
        _errorMessage = 'Camera, Microphone, and GPS permissions are mandatory for live verification.';
      });
      return;
    }

    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.bestForNavigation),
      );

      if (pos.isMocked) {
        setState(() {
          _isInitializing = false;
          _errorMessage = 'Mock / Fake GPS detected! Disable fake GPS apps to record a verified ad.';
        });
        return;
      }

      _verifiedPosition = pos;
      await _resolveHumanReadableStreetAddress(pos);

      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() {
          _isInitializing = false;
          _errorMessage = 'No physical camera detected on this device.';
        });
        return;
      }

      final backCam = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      _cameraController = CameraController(
        backCam,
        ResolutionPreset.high,
        enableAudio: true,
      );
      await _cameraController!.initialize();

      if (mounted) {
        setState(() => _isInitializing = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _errorMessage = 'Hardware setup error: $e';
        });
      }
    }
  }

  bool _isPlusCode(String text) {
    final clean = text.trim();
    return RegExp(r'^[A-Z0-9]{2,8}\+[A-Z0-9]{2,5}$', caseSensitive: false).hasMatch(clean);
  }

  String _formatPlacemarkHumanReadable(Placemark p) {
    final rawCandidates = <String>[
      if ((p.thoroughfare ?? '').trim().isNotEmpty) p.thoroughfare!.trim(),
      if ((p.street ?? '').trim().isNotEmpty) p.street!.trim(),
      if ((p.name ?? '').trim().isNotEmpty) p.name!.trim(),
      if ((p.subLocality ?? '').trim().isNotEmpty) p.subLocality!.trim(),
      if ((p.locality ?? '').trim().isNotEmpty) p.locality!.trim(),
      if ((p.subAdministrativeArea ?? '').trim().isNotEmpty) p.subAdministrativeArea!.trim(),
      if ((p.administrativeArea ?? '').trim().isNotEmpty) p.administrativeArea!.trim(),
    ];

    final cleanParts = <String>[];
    for (final item in rawCandidates) {
      final stripped = item
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty && !_isPlusCode(s))
          .join(', ');
      if (stripped.isNotEmpty && !cleanParts.contains(stripped)) {
        cleanParts.add(stripped);
      }
    }

    return cleanParts.join(', ');
  }

  Future<void> _resolveHumanReadableStreetAddress(Position pos) async {
    final offsets = <List<double>>[
      [0.0, 0.0],
      [0.00028, 0.0],
      [-0.00028, 0.0],
      [0.0, 0.00028],
      [0.0, -0.00028],
    ];

    String bestAddress = '';
    for (final delta in offsets) {
      try {
        final placemarks = await placemarkFromCoordinates(
          pos.latitude + delta[0],
          pos.longitude + delta[1],
        );
        for (final p in placemarks) {
          final formatted = _formatPlacemarkHumanReadable(p);
          if (formatted.length > bestAddress.length) {
            bestAddress = formatted;
          }
          if ((p.street ?? '').isNotEmpty &&
              !_isPlusCode(p.street!) &&
              (p.locality ?? '').isNotEmpty) {
            break;
          }
        }
        if (bestAddress.contains(',')) break;
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _detectedStreetAddress = bestAddress.isNotEmpty
            ? bestAddress
            : 'Main Boulevard / Residential Sector (${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)})';
      });
    }
  }

  Future<List<String>> _extractTopFourFrames(String videoPath) async {
    final frames = <String>[];
    final durationMs = _videoPreviewController?.value.duration.inMilliseconds ??
        (_recordSeconds * 1000).clamp(2000, 45000);
    final fractions = [0.15, 0.40, 0.65, 0.85];

    for (final frac in fractions) {
      try {
        final timeMs = (durationMs * frac).round();
        final thumb = await VideoThumbnail.thumbnailFile(
          video: videoPath,
          imageFormat: ImageFormat.JPEG,
          timeMs: timeMs,
          quality: 80,
        );
        if (thumb.path.isNotEmpty && File(thumb.path).existsSync()) {
          frames.add(thumb.path);
        }
      } catch (_) {}
    }
    return frames;
  }

  Future<void> _toggleRecording() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized) return;

    if (!_isRecording) {
      await _cameraController!.startVideoRecording();
      _recordSeconds = 0;
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        setState(() => _recordSeconds++);
        if (_recordSeconds >= 45) {
          _toggleRecording();
        }
      });
      setState(() => _isRecording = true);
    } else {
      _recordTimer?.cancel();
      setState(() {
        _isRecording = false;
        _isExtractingFrames = true;
      });

      final XFile file = await _cameraController!.stopVideoRecording();
      final now = DateTime.now();
      _recordedTimestamp =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

      _videoPreviewController?.dispose();
      _videoPreviewController = VideoPlayerController.file(File(file.path));
      await _videoPreviewController!.initialize();
      await _videoPreviewController!.setLooping(true);
      await _videoPreviewController!.play();

      final snaps = await _extractTopFourFrames(file.path);

      if (mounted) {
        setState(() {
          _recordedVideoPath = file.path;
          _extractedFrames = snaps;
          _isExtractingFrames = false;
        });
      }
    }
  }

  void _retakeVideo() {
    _videoPreviewController?.pause();
    _videoPreviewController?.dispose();
    _videoPreviewController = null;
    setState(() {
      _recordedVideoPath = null;
      _extractedFrames = [];
      _recordSeconds = 0;
    });
  }

  String _formatPkr(int amount) {
    String clean(double val) =>
        val.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
    if (amount >= 10000000) {
      return 'PKR ${clean(amount / 10000000)} Crore';
    } else if (amount >= 100000) {
      return 'PKR ${clean(amount / 100000)} Lac';
    }
    return 'PKR $amount';
  }

  Future<bool> _showBuyPackageSheet(UserAccount user) async {
    final plans = PackagePlan.plansFor(user.accountType);
    final purchased = await showModalBottomSheet<bool>(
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
                  ? 'Dealer Packages (3 Free/mo Limit Reached)'
                  : 'Client Packages (2 Free/mo Limit Reached)',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: Color(0xFF0F2254),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Select a package to proceed to EasyPaisa, JazzCash, or Card Checkout.',
              style: TextStyle(fontSize: 12.5, color: Colors.black54),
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
                  subtitle: Text('Priority Rank #${4 - plan.priorityRank} • PKR ${plan.pricePkr}'),
                  trailing: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0F2254),
                      foregroundColor: const Color(0xFFD4AF37),
                    ),
                    onPressed: () async {
                      final ok = await Navigator.push<bool>(
                        ctx,
                        MaterialPageRoute(
                          builder: (_) => PaymentCheckoutScreen(user: user, plan: plan),
                        ),
                      );
                      if (ctx.mounted) Navigator.pop(ctx, ok == true);
                    },
                    child: const Text('Checkout'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return purchased == true;
  }

  Future<void> _publishAd() async {
    var user = await DatabaseService.getCurrentUser();
    if (user == null) return;

    final title = _titleCtrl.text.trim();
    final desc = _descCtrl.text.trim();
    final priceRaw = _priceCtrl.text.trim().replaceAll(',', '');
    final marlaRaw = _areaMarlaCtrl.text.trim();

    final priceNum = int.tryParse(priceRaw) ?? 0;
    final areaMarla = double.tryParse(marlaRaw) ?? 0;

    if (_recordedVideoPath == null ||
        title.isEmpty ||
        desc.isEmpty ||
        priceNum <= 0 ||
        areaMarla <= 0 ||
        _verifiedPosition == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFFB91C1C),
          content: Text('Incomplete Ad! Live video and ALL property fields are mandatory.'),
        ),
      );
      return;
    }

    bool usePackage = false;
    if (!user.isAdmin) {
      if (!mounted) return;
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Choose How to Post Ad', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          content: Text(
            'Free Posts Remaining: ${user!.freePostsRemaining}/${user.monthlyFreeLimit}\n'
            'Active Package: ${user.hasActivePackage ? "${user.activePackage.toUpperCase()} (${user.packagePostsRemaining} left)" : "None"}\n\n'
            'Do you want to post this ad on Free or using a Package (Top Priority Listing)?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'free'),
              child: Text('Post Free (${user.freePostsRemaining} left)'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0F2254),
                foregroundColor: const Color(0xFFD4AF37),
              ),
              onPressed: () => Navigator.pop(ctx, 'package'),
              child: Text(user.hasActivePackage ? 'Use Package' : 'Buy & Use Package'),
            ),
          ],
        ),
      );

      if (choice == null) return;

      if (choice == 'free') {
        if (user.freePostsRemaining <= 0) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              backgroundColor: Color(0xFFB91C1C),
              content: Text('Your monthly free posts are finished! Please select Package to continue.'),
            ),
          );
          return;
        }
        usePackage = false;
      } else {
        if (!user.hasActivePackage) {
          final bought = await _showBuyPackageSheet(user);
          if (!bought) return;
          user = await DatabaseService.getCurrentUser();
          if (user == null || !user.hasActivePackage) return;
        }
        usePackage = true;
      }
    }

    final assignedTier = user.isAdmin
        ? 'premium'
        : (usePackage ? user.activePackage.toLowerCase() : 'free');

    setState(() => _isPublishing = true);

    final cloudVideoUrl = await DatabaseService.uploadToCloudinary(
      localPath: _recordedVideoPath!,
      isVideo: true,
    );

    final cloudSnapshots = <String>[];
    for (final framePath in _extractedFrames) {
      final url = await DatabaseService.uploadToCloudinary(
        localPath: framePath,
        isVideo: false,
      );
      cloudSnapshots.add(url);
    }

    final listing = PropertyListing(
      ownerUid: user.uid,
      ownerUsername: user.username,
      ownerName: user.fullName,
      ownerPhone: user.phone,
      ownerAccountType: user.accountType,
      listingTier: assignedTier,
      isHotAd: assignedTier == 'premium',
      title: title,
      description: desc,
      category: _selectedCategory,
      priceNumeric: priceNum,
      priceDisplay: _formatPkr(priceNum),
      areaMarla: areaMarla,
      areaSize: '${areaMarla % 1 == 0 ? areaMarla.toInt() : areaMarla} Marla',
      streetAddress: _detectedStreetAddress,
      latitude: _verifiedPosition!.latitude,
      longitude: _verifiedPosition!.longitude,
      snapshotPaths: cloudSnapshots,
      videoPath: cloudVideoUrl,
      recordedAt: _recordedTimestamp ?? DateTime.now().toString(),
    );

    await DatabaseService.createProperty(listing);
    if (!user.isAdmin) {
      await DatabaseService.consumeUserQuota(uid: user.uid, usePackage: usePackage);
    }

    if (!mounted) return;
    setState(() => _isPublishing = false);

    _titleCtrl.clear();
    _descCtrl.clear();
    _priceCtrl.clear();
    _areaMarlaCtrl.clear();
    _retakeVideo();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF065F46),
        content: Text('Live Verified Ad published under ${assignedTier.toUpperCase()} tier!'),
      ),
    );

    widget.onAdPublished();
  }

  @override
  Widget build(BuildContext context) {
    if (_isInitializing || _isExtractingFrames) {
      return Scaffold(
        backgroundColor: const Color(0xFF0A193D),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
            onPressed: widget.onBack ?? () => Navigator.maybePop(context),
          ),
        ),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: Color(0xFFD4AF37)),
              const SizedBox(height: 16),
              Text(
                _isExtractingFrames
                    ? 'Extracting Top 4 HD Snapshots from Live Video...'
                    : 'Locking Nearest Street Address & Live Camera...',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      );
    }

    if (_errorMessage != null) {
      return Scaffold(
        backgroundColor: const Color(0xFF0A193D),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
            onPressed: widget.onBack ?? () => Navigator.maybePop(context),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.gpp_bad_rounded, color: Color(0xFFEF4444), size: 64),
                const SizedBox(height: 14),
                Text(
                  _errorMessage!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 15),
                ),
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFD4AF37),
                    foregroundColor: const Color(0xFF0F2254),
                  ),
                  onPressed: _initLiveHardware,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry Verification', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_recordedVideoPath == null) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (_cameraController != null && _cameraController!.value.isInitialized)
              FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: _cameraController!.value.previewSize!.height,
                  height: _cameraController!.value.previewSize!.width,
                  child: CameraPreview(_cameraController!),
                ),
              ),
            SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: Container(
                  margin: const EdgeInsets.all(14),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0A193D).withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFD4AF37), width: 1.2),
                  ),
                  child: Row(
                    children: [
                      if (widget.onBack != null)
                        IconButton(
                          onPressed: widget.onBack,
                          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                      if (widget.onBack != null) const SizedBox(width: 8),
                      const Icon(Icons.location_on, color: Color(0xFFD4AF37), size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'LIVE CAMERA ONLY • GPS STREET LOCKED',
                              style: TextStyle(
                                color: Color(0xFFD4AF37),
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.8,
                              ),
                            ),
                            Text(
                              _detectedStreetAddress,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_isRecording)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.red,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'REC 00:${_recordSeconds.toString().padLeft(2, '0')}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Colors.black.withValues(alpha: 0.85), Colors.transparent],
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _isRecording
                          ? 'Walk through the property & tap Stop when done'
                          : 'Tap shutter to record live walkthrough (auto-captures 4 photos)',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12.5),
                    ),
                    const SizedBox(height: 14),
                    GestureDetector(
                      onTap: _toggleRecording,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        width: 78,
                        height: 78,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 4),
                          color: _isRecording ? Colors.red.withValues(alpha: 0.3) : Colors.transparent,
                        ),
                        child: Center(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            width: _isRecording ? 30 : 58,
                            height: _isRecording ? 30 : 58,
                            decoration: BoxDecoration(
                              color: Colors.red,
                              borderRadius: BorderRadius.circular(_isRecording ? 8 : 30),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: widget.onBack ?? () => Navigator.maybePop(context),
        ),
        title: const Text(
          'Complete Property Ad Details',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
        ),
        actions: [
          TextButton.icon(
            onPressed: _retakeVideo,
            icon: const Icon(Icons.videocam_off, color: Color(0xFFD4AF37), size: 18),
            label: const Text('Retake', style: TextStyle(color: Color(0xFFD4AF37), fontSize: 12.5)),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_extractedFrames.isNotEmpty) ...[
              const Text(
                'Auto-Captured Snapshots from Live Video (4 Frames)',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: Color(0xFF0F2254)),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 82,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _extractedFrames.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) => ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.file(
                      File(_extractedFrames[idx]),
                      width: 110,
                      height: 82,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Container(
                height: 185,
                color: Colors.black,
                child: _videoPreviewController != null && _videoPreviewController!.value.isInitialized
                    ? Stack(
                        alignment: Alignment.center,
                        children: [
                          AspectRatio(
                            aspectRatio: _videoPreviewController!.value.aspectRatio,
                            child: VideoPlayer(_videoPreviewController!),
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
                                'LIVE VERIFIED • $_recordedTimestamp',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      )
                    : const Center(child: CircularProgressIndicator()),
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _selectedCategory,
              decoration: InputDecoration(
                labelText: 'Property Category *',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
              items: ['House', 'Flat', 'Plot', 'Rental']
                  .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _selectedCategory = v);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _titleCtrl,
              decoration: InputDecoration(
                labelText: 'Ad Title * (e.g. 10 Marla Brand New House)',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _priceCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: 'Price in PKR *',
                      hintText: 'e.g. 35000000',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _areaMarlaCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Area (Marla) *',
                      hintText: 'e.g. 10',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF0F2254).withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF0F2254).withValues(alpha: 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.lock_outline, size: 16, color: Color(0xFF065F46)),
                      SizedBox(width: 6),
                      Text(
                        'LOCKED NEAREST STREET LOCATION (READ-ONLY)',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF065F46),
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _detectedStreetAddress,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F2254),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'GPS Coordinates: ${_verifiedPosition!.latitude.toStringAsFixed(6)}, ${_verifiedPosition!.longitude.toStringAsFixed(6)}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.grey[700],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descCtrl,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: 'Full Property Description * (Rooms, floors, features)',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 52,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F2254),
                  foregroundColor: const Color(0xFFD4AF37),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _isPublishing ? null : _publishAd,
                icon: _isPublishing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(color: Color(0xFFD4AF37), strokeWidth: 2),
                      )
                    : const Icon(Icons.verified),
                label: const Text(
                  'PUBLISH LIVE VERIFIED AD',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}